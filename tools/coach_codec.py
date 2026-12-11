#!/usr/bin/env python3
"""초1 준비 코치: 부모 답 코드 풀기와 다음 차례 링크 만들기 (API 없이 Claude가 직접 씀).

  python3 tools/coach_codec.py decode 메일.txt > fam.json   # 메일·메시지 글에서 답 코드를 찾아 풀기
  python3 tools/coach_codec.py link fam.json --to 받는주소   # 정리와 다음 질문지를 넣은 문서로 링크 만들기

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


def main():
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    d = sub.add_parser("decode"); d.add_argument("file", nargs="?", default="-")
    l = sub.add_parser("link"); l.add_argument("file"); l.add_argument("--to", required=True)
    a = ap.parse_args()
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
