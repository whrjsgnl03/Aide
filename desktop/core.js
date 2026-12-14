// aide-core(Swift 두뇌) 프로세스를 띄우고 JSON 한 줄씩 주고받는다. 메시지 모양은 Sources/AideCore/CoreServer.swift 참고.
const { spawn } = require('node:child_process');
const { EventEmitter } = require('node:events');

/** 받은 글 조각에서 완성된 줄을 꺼내 JSON 으로 넘기고, 덜 온 나머지를 돌려준다 (윈도우 \r\n 도) */
function parseLines(buf, onMessage) {
  let i;
  while ((i = buf.indexOf('\n')) >= 0) {
    const line = buf.slice(0, i).replace(/\r$/, '');
    buf = buf.slice(i + 1);
    if (!line.trim()) continue;
    try { onMessage(JSON.parse(line)); } catch { onMessage({ t: 'error', id: '', message: 'core: ' + line.slice(0, 200) }); }
  }
  return buf;
}

class CoreProcess extends EventEmitter {
  constructor({ command, args = [], env = {}, cwd }) {
    super();
    this.command = command; this.args = args; this.env = env; this.cwd = cwd;
    this.child = null;
  }

  start() {
    const child = spawn(this.command, this.args, {
      cwd: this.cwd, env: { ...process.env, ...this.env }, stdio: ['pipe', 'pipe', 'pipe'], windowsHide: true,
    });
    this.child = child;
    let buf = '';
    child.stdout.setEncoding('utf8');
    child.stdout.on('data', d => { buf = parseLines(buf + d, m => this.emit('message', m)); });
    child.stderr.setEncoding('utf8');
    child.stderr.on('data', d => this.emit('log', d));
    child.on('error', e => this.emit('message', { t: 'error', id: '', message: 'core: ' + e.message }));
    child.on('exit', code => { if (this.child === child) this.child = null; this.emit('exit', code); });
    this.emit('started');
  }

  send(msg) {
    if (!this.child) return false;
    this.child.stdin.write(JSON.stringify(msg) + '\n');
    return true;
  }

  /** 입력을 닫으면 aide-core 가 AI 프로그램을 정리하고 스스로 끝난다 (2초 안에 안 끝나면 강제로) */
  stop() {
    const child = this.child;
    if (!child) return Promise.resolve();
    this.child = null;
    return new Promise(res => {
      const t = setTimeout(() => { child.kill(); res(); }, 2000);
      child.once('exit', () => { clearTimeout(t); res(); });
      child.stdin.end();
    });
  }

  async restart(env) {
    if (this.child) await this.stop();
    if (env) this.env = { ...this.env, ...env };
    this.start();
  }
}

module.exports = { CoreProcess, parseLines };
