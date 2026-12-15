// 초1 준비 코치: 계단(data/ladder.json)과 놀이 기록으로 오늘 할 것을 고르는 규칙.
// coach.html(코치 칸)과 games.html(아이 놀이터)이 같이 써요. 점수를 매기지 않고,
// '어느 계단에서 같이 놀지'와 '게임을 몇 번째 단계부터 낼지'만 정해요.
// AI 코치가 연결돼 있지 않거나 쓸 수 없을 때도 이 규칙으로 계속 돌아가요.

export const AREAS = ['han', 'su'];
export const AREA_NAME = { han: '한글', su: '수' };

export async function loadAll(base = '') {
  const get = p => fetch(base + p, { cache: 'no-cache' }).then(r => r.json());
  const [lad, plays, items] = await Promise.all([get('data/ladder.json'), get('data/plays.json'), get('data/items.json')]);
  return { lad, plays: plays.plays, items: items.items };
}

export const area = (lad, a) => lad.areas.find(x => x.area === a);
export const step = (lad, a, n) => area(lad, a).steps.find(s => s.n === n) || area(lad, a).steps[0];
export const game = (lad, id) => lad.games.find(g => g.id === id);
export const maxStep = (lad, a) => area(lad, a).steps.length;

// 부모 답(1차 질문지에서 고른 모습, 기록의 '혼자/도와주면 해요')으로 출발 계단을 제안해요.
// 계단 항목의 절반 넘게 본 적이 있으면 그 계단은 지나온 것으로 보고, 처음 덜 본 계단을 제안해요.
export function seenItems(doc) {
  const seen = new Set();
  const r1 = doc && doc.rounds && doc.rounds[0] && doc.rounds[0].a;
  if (r1) for (const k of ['han', 'su']) for (const id of (r1[k] || [])) seen.add(id);
  const rec = (doc && doc.records) || {};
  for (const [id, v] of Object.entries(rec)) if (v && /혼자|도와주면/.test(v.r || '')) seen.add(id);
  return seen;
}
export function suggestBase(lad, doc) {
  const seen = seenItems(doc), out = {};
  for (const a of AREAS) {
    const steps = area(lad, a).steps;
    let n = 1;
    for (const s of steps) {
      const hit = s.it.filter(i => seen.has(i)).length;
      if (hit * 2 > s.it.length) n = Math.min(s.n + 1, steps.length); else break;
    }
    out[a] = n;
  }
  return out;
}
// 부모가 고른 출발 계단이 있으면 그것, 없으면 제안.
export function currentBase(lad, doc, local) {
  const b = (doc && doc.base) || local || null, sug = suggestBase(lad, doc), out = {};
  for (const a of AREAS) {
    const v = b && Number(b[a]);
    out[a] = v >= 1 && v <= maxStep(lad, a) ? v : sug[a];
  }
  out.chosen = !!(b && b.han && b.su);
  return out;
}

// 놀이 기록에서 게임별로 마지막에 끝낸 단계(1부터)를 찾아요. 'count-2' → count 2단계.
export function lastLevels(log) {
  const out = {};
  for (const e of log || []) {
    if (e.k !== 'game') continue;
    const m = /^([a-z]+)(?:-([1-9]))?$/.exec(e.id || '');
    if (m && m[2]) out[m[1]] = +m[2];
  }
  return out;
}
export function playedOn(log, d) {
  return new Set((log || []).filter(e => e.d === d).map(e => e.k === 'game' ? e.id.split('-')[0] : e.id));
}

// 게임을 몇 번째 단계(0부터)로 시작할지: 지난번 끝낸 단계가 있으면 거기서, 없으면 출발 계단으로.
export function startLevel(lad, base, log, gid, localLv) {
  const g = game(lad, gid); if (!g) return 0;
  const top = g.lv.length - 1;
  const last = lastLevels(log)[gid] || localLv;
  if (last) return Math.max(0, Math.min(top, last - 1));
  const b = base[g.area] || 1;
  if (b > g.step) return top;
  return 0;
}

// 이 계단 게임을 모두 마지막 단계까지 해 봤으면 다음 계단을 권해요(14일 안 기록).
export function readyToClimb(lad, base, log, a, today) {
  const s = step(lad, a, base[a]);
  if (s.n >= maxStep(lad, a)) return false;
  const since = addDays(today, -14);
  const reached = {};
  for (const e of log || []) {
    if (e.k !== 'game' || (e.d || '') < since) continue;
    const m = /^([a-z]+)-([1-9])$/.exec(e.id || ''); if (!m) continue;
    reached[m[1]] = Math.max(reached[m[1]] || 0, +m[2]);
  }
  const own = s.games.filter(id => game(lad, id).step === s.n);
  const list = own.length ? own : s.games.slice(0, 1);
  return list.every(id => reached[id] >= game(lad, id).lv.length);
}

export function kstToday() {
  return new Date(Date.now() + 9 * 3600e3).toISOString().slice(0, 10);
}
export function addDays(d, n) {
  const t = new Date(d + 'T00:00:00Z'); t.setUTCDate(t.getUTCDate() + n); return t.toISOString().slice(0, 10);
}
const dayNo = d => Math.floor(new Date(d + 'T00:00:00Z').getTime() / 864e5);

// 오늘의 10분: 영역마다 화면 놀이 하나(맞는 단계로), 그리고 몸 놀이 하나, 부모와 하는 놀이 하나.
// 날마다 돌아가며 고르고, 오늘 이미 한 것은 뒤로 미뤄요. 싫어한 놀이(dislike)는 빼요.
export function todayPlan({ lad, plays, base, log, doc, today, localLv }) {
  today = today || kstToday();
  const done = playedOn(log, today);
  const disliked = new Set();
  for (const r of (doc && doc.rounds) || []) for (const v of ((r.a && r.a.dislike) || [])) disliked.add(v);
  const dn = dayNo(today);
  const out = { today, areas: [] };
  for (const a of AREAS) {
    const s = step(lad, a, base[a]);
    const gs = s.games.map(id => game(lad, id));
    const g = [...gs.slice(dn % gs.length), ...gs.slice(0, dn % gs.length)].sort((x, y) => done.has(x.id) - done.has(y.id))[0];
    const lv = startLevel(lad, base, log, g.id, localLv && localLv[g.id]);
    const fits = p => p.it.some(i => s.it.includes(i)) && !disliked.has(p.id);
    const nb = new Set([...step(lad, a, Math.max(1, s.n - 1)).it, ...step(lad, a, Math.min(maxStep(lad, a), s.n + 1)).it]);
    const near = p => p.it.some(i => nb.has(i)) && !disliked.has(p.id);
    const rot = (arr) => arr.length ? [...arr.slice(dn % arr.length), ...arr.slice(0, dn % arr.length)].sort((x, y) => done.has(x.id) - done.has(y.id)) : [];
    out.areas.push({
      area: a, step: s, game: g, lv,
      body: rot(plays.filter(p => p.body && fits(p)))[0] || rot(plays.filter(p => p.body && near(p)))[0] || rot(plays.filter(p => p.body && !disliked.has(p.id)))[0] || null,
      play: rot(plays.filter(p => !p.body && fits(p)))[0] || null,
    });
  }
  return out;
}

// AI 코치가 없을 때 답하는 규칙 코치. 부모 질문의 낱말을 보고 정해진 답과 놀이를 골라요.
// 늘 '규칙으로 답했어요'라고 화면에 밝혀요.
export function ruleCoach(q, { lad, plays, base }) {
  const t = String(q || '');
  const P = id => plays.find(p => p.id === id);
  const stepPlays = a => plays.filter(p => p.it.some(i => step(lad, a, base[a]).it.includes(i))).map(p => p.id);
  const pickIds = (ids, n = 2) => ids.filter(P).slice(0, n);
  const rules = [
    [/싫|안 ?하려|도망|짜증|집중|산만|지루|울/, () => ({
      text: '하루 3~5분만, 아이가 고른 놀이로 짧게 해 보세요. 화면보다 몸 놀이로 먼저 시작하면 좋아요. 그래도 싫어하면 그날은 멈추고 그림책만 읽어 줘도 충분해요.',
      ids: pickIds(plays.filter(p => p.body).map(p => p.id).filter(id => stepPlays('han').includes(id) || stepPlays('su').includes(id)))
    })],
    [/늦|느린|느려|걱정|또래|비교|뒤/, () => ({
      text: '이 코치는 다른 아이와 견주지 않아요. 계단은 순서일 뿐이고, 계단 5·6은 초1 1학기에 배우는 내용이에요. 지금 계단에서 즐겁게 놀면 충분해요. 마음 쓰이는 점이 계속되면 유치원 선생님과 이야기해 보세요.',
      ids: []
    })],
    [/곱|씩|일치|묶어/, () => ({
      text: "'2개씩 3번'처럼 같은 수씩 묶어 세는 것은 2학년 곱셈에서 배워요. 지금은 나누고 모으기, 10개 묶음 만들기를 놀이로 해 보면 좋아요.",
      ids: ['놀18', '놀24', '놀26']
    })],
    [/받침/, () => ({
      text: base.han < 6 ? '받침은 초1 1학기에 배워요. 지금은 받침 없는 글자를 자음과 모음으로 합쳐 읽는 놀이가 먼저예요.' : '쉬운 받침(ㄱ ㄴ ㄹ ㅁ ㅇ)부터 글자 합체로 놀아요. 곰, 문, 별처럼 그림이 있는 낱말이 좋아요.',
      ids: ['놀13', '놀14']
    })],
    [/쓰기|글씨|써|쓰는/, () => ({
      text: '쓰기는 아이가 쓰고 싶은 만큼만 맡기고, 부모는 옆에 바르게 적어 주세요. 아이 글씨를 고치지 않는 게 중요해요.',
      ids: ['놀7', '놀14']
    })],
    [/더하기|빼기|덧셈|뺄셈|계산|남/, () => ({
      text: '더하기와 빼기는 이야기로 시작해요. "사탕 3개에 하나 더 받으면?"처럼 물건을 직접 옮기며 하면 좋아요.',
      ids: ['놀16', '놀25', '놀18']
    })],
    [/읽|책|글자/, () => ({
      text: '그림책을 읽을 때 손가락으로 글자를 짚어 주세요. 아이가 아는 글자가 나오면 잠깐 멈춰 기다려 주는 것만으로도 좋아요.',
      ids: pickIds(stepPlays('han'))
    })],
    [/숫자|세기|세어|수 /, () => ({
      text: '생활 속에서 세는 기회를 만들어요. 계단, 엘리베이터, 간식처럼 아이가 좋아하는 것으로 해요.',
      ids: pickIds(stepPlays('su'))
    })],
  ];
  for (const [re, f] of rules) if (re.test(t)) { const r = f(); return { text: r.text, plays: r.ids.filter(P) }; }
  const sh = step(lad, 'han', base.han), ss = step(lad, 'su', base.su);
  return {
    text: `지금은 한글 '${sh.t}', 수 '${ss.t}' 계단에서 놀고 있어요. ${sh.tip} ${ss.tip}`,
    plays: [...pickIds(stepPlays('han'), 1), ...pickIds(stepPlays('su'), 1)]
  };
}
