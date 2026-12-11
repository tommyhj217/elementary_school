#!/usr/bin/env python3
"""초1 준비 코치: 부모 답 코드 풀기와 다음 차례 링크 만들기 (API 없이 Claude가 직접 씀).

  python3 tools/coach_codec.py decode 메일.txt > fam.json   # 메일·메시지 글에서 답 코드를 찾아 풀기
  python3 tools/coach_codec.py link fam.json --to 받는주소   # 정리와 다음 질문지를 넣은 문서로 링크 만들기

로그인 방식(Supabase)일 때는 링크 대신 SQL을 만들어 Supabase 연결로 실행해요:
  python3 tools/coach_codec.py invite --email 부모주소 [--doc fam.json]  # 새 가족 초대 (기존 기록이 있으면 함께)
  python3 tools/coach_codec.py save fam.json                           # 정리와 다음 질문지를 저장

링크의 # 뒤(가족 기록)는 웹 서버로 보내지지 않아요. 저장소에는 실제 가족 기록을 넣지 않아요.
"""
import argparse, base64, json, re, sys, zlib
from urllib.parse import quote

SITE = "https://tommyhj217.github.io/elementary_school/coach.html"
MARK = re.compile(r"===초1코치 답 시작===(.*?)===초1코치 답 끝===", re.S)
BANNED = ["점수", "등수", "레벨", "영재", "테스트", "또래보다", "뒤처", "진단"]


def b64u_dec(t):
    t = re.sub(r"\s+", "", t)
    return base64.urlsafe_b64decode(t + "=" * (-len(t) % 4))


def unpack(code):
    code = re.sub(r"\s+", "", code)
    kind, body = code[:4], code[4:]
    raw = b64u_dec(body)
    if kind == "C1z.":
        raw = zlib.decompress(raw, -15)
    elif kind != "C1j.":
        raise ValueError("답 코드 모양이 아니에요")
    return json.loads(raw.decode("utf-8"))


def pack(doc):
    raw = json.dumps(doc, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    c = zlib.compressobj(9, zlib.DEFLATED, -15)
    z = c.compress(raw) + c.flush()
    return "C1z." + base64.urlsafe_b64encode(z).decode().rstrip("=")


def slim(doc):
    d = json.loads(json.dumps(doc))
    last = len(d["rounds"]) - 1
    d["rounds"] = [r if i == last else {k: r.get(k) for k in ("n", "a", "sentAt", "result", "resultAt")}
                   for i, r in enumerate(d["rounds"])]
    return d


def check(doc):
    probs = []
    if doc.get("v") != 1 or not isinstance(doc.get("rounds"), list) or not doc["rounds"]:
        return ["문서 모양이 맞지 않아요"]
    last = doc["rounds"][-1]
    if last.get("a") is not None or not last.get("q"):
        probs.append("마지막 차례가 새 질문지(a 없음, q 있음)가 아니에요")
    txt = json.dumps([r.get("result") for r in doc["rounds"]] + [last.get("q")], ensure_ascii=False)
    probs += [f"쓰지 않기로 한 말: {w}" for w in BANNED if w in txt]
    return probs


def jsql(doc):
    t = json.dumps(doc, ensure_ascii=False, separators=(",", ":"))
    if "$coach$" in t:
        sys.exit("문서에 $coach$ 글자가 있어서 SQL로 만들 수 없어요")
    return f"$coach${t}$coach$::jsonb"


def new_fid():
    import secrets
    a = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
    return "".join(secrets.choice(a) for _ in range(6))


def main():
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    d = sub.add_parser("decode"); d.add_argument("file", nargs="?", default="-")
    l = sub.add_parser("link"); l.add_argument("file"); l.add_argument("--to", required=True)
    i = sub.add_parser("invite"); i.add_argument("--email", required=True); i.add_argument("--doc"); i.add_argument("--fid")
    s_ = sub.add_parser("save"); s_.add_argument("file")
    a = ap.parse_args()
    if a.cmd == "invite":
        email = a.email.strip().lower()
        if not re.fullmatch(r"[^\s@<>\"']+@[^\s@<>\"']+\.[A-Za-z]{2,}", email):
            sys.exit("메일 주소 모양이 아니에요")
        doc = json.load(open(a.doc, encoding="utf-8")) if a.doc else None
        fid = (a.fid or (doc or {}).get("fid") or new_fid()).upper()
        if not re.fullmatch(r"[A-Z0-9]{6}", fid):
            sys.exit("가족 코드는 영문 대문자·숫자 6자리예요")
        if doc is None:
            from datetime import datetime, timezone
            doc = {"v": 1, "fid": fid, "createdAt": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"), "records": {}, "rounds": []}
        else:
            if doc.get("rounds"):
                probs = check(doc)
                if probs:
                    sys.exit("고칠 점: " + "; ".join(probs))
            doc["fid"] = fid
        print(f"insert into public.coach_families (fid, doc) values ('{fid}', {jsql(doc)}) on conflict (fid) do nothing;")
        print(f"insert into public.coach_members (email, fid) values ('{email}', '{fid}') on conflict (email) do update set fid = excluded.fid;")
        return
    if a.cmd == "save":
        doc = json.load(open(a.file, encoding="utf-8"))
        probs = check(doc)
        if probs:
            sys.exit("고칠 점: " + "; ".join(probs))
        fid = doc.get("fid", "")
        if not re.fullmatch(r"[A-Z0-9]{6}", fid):
            sys.exit("가족 코드가 없어요")
        print(f"update public.coach_families set doc = {jsql(doc)}, updated_at = now() where fid = '{fid}';")
        return
    if a.cmd == "decode":
        text = sys.stdin.read() if a.file == "-" else open(a.file, encoding="utf-8").read()
        m = MARK.search(text)
        code = m.group(1) if m else (re.search(r"C1[zj]\.[A-Za-z0-9_\-\s]+", text) or [None])[0]
        if not code:
            sys.exit("답 코드를 찾지 못했어요")
        print(json.dumps(unpack(code), ensure_ascii=False, indent=1))
    else:
        doc = json.load(open(a.file, encoding="utf-8"))
        probs = check(doc)
        if probs:
            sys.exit("고칠 점: " + "; ".join(probs))
        url = f"{SITE}#to={quote(a.to, safe='@')}&d={pack(slim(doc))}"
        print(url)
        print(f"(링크 길이 {len(url)}자)", file=sys.stderr)


if __name__ == "__main__":
    main()
