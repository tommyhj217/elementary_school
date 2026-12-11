# Claude 작업 안내
- 이 저장소는 GitHub Pages로 배포되는 정적 사이트예요. 내용은 `data/*.json`만 고치면 돼요.
- 배포: `gh-pages` 가지가 사이트예요. 작업 가지에 푸시한 뒤 `git push origin HEAD:gh-pages`.
- 웹 검토 의견(GitHub Issues, 라벨 `검토`)을 읽고 반영하는 순서: REVIEW_LOOP.md
- 고친 뒤 `python3 tools/check_data.py`로 확인해요.
- 공개 저장소예요. 아이 기록이나 개인정보를 커밋하지 않아요.
- 부모 질문지 정리 순서: COACH_LOOP.md (`tools/coach_codec.py`). 실제 가족 답은 저장소에 넣지 않아요.
