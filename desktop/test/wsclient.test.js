const test = require('node:test');
const assert = require('node:assert');
const http = require('node:http');
const crypto = require('node:crypto');
const { WsClient } = require('../wsclient');

// 시험용 서버: 머리를 확인하고, 받은 것을 그대로 돌려보낸다 (글자는 글자로, 이진은 이진으로)
function server() {
  return new Promise(res => {
    const s = http.createServer();
    s.seen = [];
    s.on('upgrade', (req, sock) => {
      s.seen.push(req.headers.authorization);
      if (req.headers.authorization !== 'Bearer ok') { sock.end('HTTP/1.1 401 Unauthorized\r\n\r\n'); return; }
      const acc = crypto.createHash('sha1').update(req.headers['sec-websocket-key'] + '258EAFA5-E914-47DA-95CA-C5AB0DC85B11').digest('base64');
      sock.write(`HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: ${acc}\r\n\r\n`);
      let buf = Buffer.alloc(0);
      sock.on('data', d => {
        buf = Buffer.concat([buf, d]);
        while (buf.length >= 2) {
          const op = buf[0] & 15; let n = buf[1] & 127, o = 2;
          assert.ok(buf[1] & 128, '클라이언트 프레임은 가려야(mask) 함');
          if (n === 126) { if (buf.length < 4) return; n = buf.readUInt16BE(2); o = 4; } else if (n === 127) { if (buf.length < 10) return; n = Number(buf.readBigUInt64BE(2)); o = 10; }
          if (buf.length < o + 4 + n) return;
          const m = buf.subarray(o, o + 4), p = Buffer.from(buf.subarray(o + 4, o + 4 + n));
          for (let i = 0; i < p.length; i++) p[i] ^= m[i & 3];
          buf = buf.subarray(o + 4 + n);
          if (op === 8) { sock.end(); return; }
          const len = p.length, head = len < 126 ? Buffer.from([0x80 | op, len]) : len < 65536 ? Buffer.from([0x80 | op, 126, len >> 8, len & 255]) : (() => { const h = Buffer.alloc(10); h[0] = 0x80 | op; h[1] = 127; h.writeBigUInt64BE(BigInt(len), 2); return h; })();
          sock.write(Buffer.concat([head, p]));
        }
      });
    });
    s.listen(0, '127.0.0.1', () => res(s));
  });
}

test('connects with Authorization, echoes text and big binary', async () => {
  const s = await server();
  const got = [];
  const c = new WsClient(`ws://127.0.0.1:${s.address().port}/v1/room/x?role=mac`, { Authorization: 'Bearer ok' });
  await new Promise((res, rej) => { c.onopen = res; c.onclose = () => rej(new Error('closed')); c.connect(); });
  c.onmessage = (data, binary) => got.push([binary, binary ? data.length : data]);
  c.sendText('ping');
  const big = crypto.randomBytes(240 * 1024);
  c.sendBinary(big);
  const end = Date.now() + 3000;
  while (got.length < 2 && Date.now() < end) await new Promise(r => setTimeout(r, 10));
  assert.deepStrictEqual(got, [[false, 'ping'], [true, big.length]]);
  c.close(); s.close();
});

test('wrong token → closed, not open', async () => {
  const s = await server();
  const c = new WsClient(`ws://127.0.0.1:${s.address().port}/`, { Authorization: 'Bearer no' });
  let opened = false;
  await new Promise(res => { c.onopen = () => { opened = true; }; c.onclose = res; c.connect(); });
  assert.strictEqual(opened, false);
  s.close();
});
