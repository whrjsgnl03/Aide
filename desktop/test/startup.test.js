const test = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs'); const os = require('node:os'); const path = require('node:path');
const { opensHomeAtLaunch, LOGIN_ARG, StartLog } = require('../startup');

test('직접 켜면 설정을 마친 뒤에도 메인 창을 연다 (트레이에만 숨지 않게)', () => {
  assert.equal(opensHomeAtLaunch({ argv: ['Aide.exe'], setupDone: true }), true);
  assert.equal(opensHomeAtLaunch({ argv: ['Aide.exe'], setupDone: false }), true);
});

test('로그인할 때 저절로 켜지면 설정을 마쳤을 땐 트레이에만, 안 마쳤으면 시작하기를 연다', () => {
  assert.equal(opensHomeAtLaunch({ argv: ['Aide.exe', LOGIN_ARG], setupDone: true }), false);
  assert.equal(opensHomeAtLaunch({ argv: ['Aide.exe', LOGIN_ARG], setupDone: false }), true);
});

test('시작 기록: 줄마다 시각을 붙여 파일에 남기고, 너무 커지면 새로 시작한다', () => {
  const f = path.join(fs.mkdtempSync(path.join(os.tmpdir(), 'aide-log-')), 'aide.log');
  fs.writeFileSync(f, 'x'.repeat(300));
  const log = new StartLog(f, { maxBytes: 200 });
  log.write('start 1.4.0');
  log.write(new Error('boom'));
  const s = fs.readFileSync(f, 'utf8');
  assert.ok(!s.includes('xxx'), 'old big log is reset');
  assert.match(s, /^\d{4}-\d\d-\d\dT.* start 1\.4\.0$/m);
  assert.match(s, /Error: boom/);
});

test('시작 기록: 쓸 수 없는 경로여도 앱을 멈추지 않는다', () => {
  const log = new StartLog(path.join(os.tmpdir(), 'no-such-dir-aide', 'x', 'aide.log'.replace('aide', '\0')));
  assert.doesNotThrow(() => log.write('hi'));
});
