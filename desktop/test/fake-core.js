// 시험용 가짜 aide-core: 받은 줄마다 대답. 윈도우처럼 \r\n 으로 쓰고, 한 메시지를 둘로 쪼개 보내기도 한다.
process.stdin.setEncoding('utf8');
let buf = '';
process.stdin.on('data', d => {
  buf += d;
  let i;
  while ((i = buf.indexOf('\n')) >= 0) {
    const line = buf.slice(0, i); buf = buf.slice(i + 1);
    const m = JSON.parse(line);
    if (m.t === 'hello') process.stdout.write(JSON.stringify({ t: 'history', messages: [] }) + '\r\n');
    if (m.t === 'ask') {
      const s = JSON.stringify({ t: 'done', id: m.id, text: 'echo:' + m.text + ':' + (process.env.AIDE_PROVIDER || '') });
      process.stdout.write(s.slice(0, 10));
      setTimeout(() => process.stdout.write(s.slice(10) + '\n'), 20);
    }
    if (m.t === 'crash') process.exit(3);
  }
});
process.stdin.on('end', () => process.exit(0));
