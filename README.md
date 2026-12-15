# 초1 준비 코치 (검토용 사이트)

만 5~6세 아이를 둔 부모가 집에서 하루 10분 놀이로 한글·수 감각을 살펴보도록 돕는 서비스의 검토용 정적 사이트예요.

- 사이트: https://tommyhj217.github.io/elementary_school/
- 검토용 카드: `review.html` (관찰 항목 30개, 놀이 37개(몸 놀이 16개), 카드마다 의견 남기기)
- 검토 질문지: `questions.html`
- 의견과 답장: `feedback.html` (GitHub Issues의 `검토` 라벨을 읽어 보여 줌)
- 부모 질문지: `coach.html` (메일 방식: 답은 부모 기기와 부모가 고른 메일·메시지로만 감. 로그인 방식: `data/coach-config.json`을 채우면 메일 주소로 들어오고 가족별 비공개 저장소에 저장. 순서는 COACH_LOOP.md)

- 아이 놀이터: `games.html` (한글·수 화면 놀이 14개, 놀이마다 2~4단계. 아이 반응에 따라 단계가 오르내림. 점수·시간 재기 없음. 로그인해 있으면 어떤 놀이를 몇 단계까지 했는지만 가족 기록에 남음. 바로 열기: `games.html?g=cons&lv=2`)
- 계단: `data/ladder.json` (한글 6계단, 수 6계단, 계단마다 목표·다음 계단 신호·도움말과 맞는 화면 놀이. 계단 5·6은 초1 1학기 내용)
- 코치 칸: `coach.html?tab=coach` (부모가 출발 계단을 고르면 `assets/coach-engine.js` 규칙으로 오늘의 10분과 이번 주 놀이를 짜요. AI 코치는 Supabase 함수 `supabase/functions/coach`. 키가 없으면 규칙 코치가 답함)

내용은 `data/`의 JSON에 있고, 페이지는 그것을 읽어 그려요. 빌드 과정이 없어 GitHub Pages에 그대로 올라가요.

의견을 읽고 고치는 순서는 [REVIEW_LOOP.md](REVIEW_LOOP.md)에 있어요.
