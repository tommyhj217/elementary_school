"""data/ 안의 내용이 사이트가 읽을 수 있는 모양인지 확인해요."""
import json,sys,pathlib
root=pathlib.Path(__file__).resolve().parent.parent/'data'
err=[]
items=json.loads((root/'items.json').read_text(encoding='utf-8'))['items']
plays=json.loads((root/'plays.json').read_text(encoding='utf-8'))['plays']
guide=json.loads((root/'guide.json').read_text(encoding='utf-8'))
ids=[i['id'] for i in items]
if len(ids)!=len(set(ids)): err.append('항목 id가 겹쳐요')
for i in items:
    for k in ['id','area','s','m','basis','st','checks','next']:
        if k not in i: err.append(f"{i.get('id')}: {k} 없음")
    if i.get('st') not in ('초기','중간','학교'): err.append(f"{i['id']}: st는 초기/중간/학교")
    if not i.get('checks'): err.append(f"{i['id']}: 확인 질문 없음")
for p in plays:
    for k in ['id','n','it','sp','pr','sf','ds','pl']:
        if k not in p: err.append(f"{p.get('id')}: {k} 없음")
    for it in p.get('it',[]):
        if it not in ids: err.append(f"{p['id']}: 없는 항목 {it}")
    if 'body' in p and p['body'] is not True: err.append(f"{p['id']}: body는 true만 써요")
    if 'tm' in p and not (isinstance(p['tm'],str) and p['tm'].strip()): err.append(f"{p['id']}: tm은 글로 적어요")
pids=[p['id'] for p in plays]
if len(pids)!=len(set(pids)): err.append('놀이 id가 겹쳐요')
for part in ('intro','kit','outro'):
    for g in guide[part]:
        if 'id' not in g or 'type' not in g: err.append(f'{part}: id/type 없음')
lad=json.loads((root/'ladder.json').read_text(encoding='utf-8'))
gids=[g['id'] for g in lad['games']]
if len(gids)!=len(set(gids)): err.append('놀이터 게임 id가 겹쳐요')
import re as _re
for g in lad['games']:
    for k in ['id','t','e','area','step','it','lv']:
        if k not in g: err.append(f"게임 {g.get('id')}: {k} 없음")
    if not _re.fullmatch(r'[a-z]{2,12}',g.get('id','')): err.append(f"게임 id '{g.get('id')}'는 영어 소문자 2~12자")
    if not 1<=len(g.get('lv',[]))<=9: err.append(f"게임 {g.get('id')}: 단계 설명은 1~9개")
    for it in g.get('it',[]):
        if it not in ids: err.append(f"게임 {g['id']}: 없는 항목 {it}")
for a in lad['areas']:
    ns=[s['n'] for s in a['steps']]
    if ns!=list(range(1,len(ns)+1)): err.append(f"{a['area']}: 계단 번호는 1부터 차례로")
    for st in a['steps']:
        for k in ['n','t','it','see','goal','sign','tip','games']:
            if k not in st: err.append(f"{a['area']} 계단 {st.get('n')}: {k} 없음")
        for it in st.get('it',[]):
            if it not in ids: err.append(f"{a['area']} 계단 {st['n']}: 없는 항목 {it}")
        for gid in st.get('games',[]):
            if gid not in gids: err.append(f"{a['area']} 계단 {st['n']}: 없는 게임 {gid}")
            elif next(g for g in lad['games'] if g['id']==gid)['area']!=a['area']: err.append(f"{a['area']} 계단 {st['n']}: 다른 영역 게임 {gid}")
banned=['점수','등수','레벨','영재','테스트']
text=json.dumps({'items':items,'plays':plays,'ladder':lad},ensure_ascii=False)
for b in banned:
    if b in text: err.append(f"항목·놀이·계단에 쓰지 않기로 한 말 '{b}'이 있어요")
print('\n'.join(err) if err else f'좋아요: 항목 {len(items)}개, 놀이 {len(plays)}개 (몸 놀이 {sum(1 for p in plays if p.get("body"))}개), 계단 {sum(len(a["steps"]) for a in lad["areas"])}개, 게임 {len(gids)}개')
sys.exit(1 if err else 0)
