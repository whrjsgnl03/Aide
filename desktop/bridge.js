// 창이 aide-core 로 보낼 수 있는 명령 (그 밖의 것은 버린다). ask 는 main.js 가 대상 창을 붙여 따로 보낸다.
const FIELDS = {
  hello: [], stop: [], new: [], rooms: [], lists: [], config: [],
  room: ['id'], delete: ['id'], provider: ['provider'],
  run: ['id', 'routine', 'undo', 'prompt', 'shown'],
  tool: ['name', 'args'],
  set: ['key', 'value'],
  tts: ['id', 'text', 'voice', 'lang'],   // 내장 목소리로 한 문장 만들기 (aide-core → {t:'tts',id,file})
};
const TOOLS = ['aide_routine', 'aide_schedule'];

function coreCommand(m) {
  if (!m || typeof m !== 'object' || !Object.hasOwn(FIELDS, m.t)) return null;
  if (m.t === 'tool' && !TOOLS.includes(m.name)) return null;
  const out = { t: m.t };
  for (const k of FIELDS[m.t]) if (m[k] !== undefined) out[k] = m[k];
  return out;
}

module.exports = { coreCommand };
