-- 초1 준비 코치: 가족별 비공개 저장소 (Supabase / Postgres)
-- 가족 기록은 여기에만 있고, 로그인한 그 가족(초대된 메일 주소)만 읽고 고칠 수 있어요.
-- 새 가족은 Claude(프로젝트 주인)가 초대해요: coach_families에 빈 문서, coach_members에 메일 주소.
-- 이 파일에는 구조만 있어요. 실제 가족 기록은 저장소에 넣지 않아요.

create table if not exists public.coach_families (
  fid        text primary key check (fid ~ '^[A-Z0-9]{6}$'),
  doc        jsonb not null,
  updated_at timestamptz not null default now()
);

create table if not exists public.coach_members (
  email text primary key check (email = lower(email)),
  fid   text not null references public.coach_families(fid) on delete cascade
);

alter table public.coach_families enable row level security;
alter table public.coach_members  enable row level security;

-- 들어온 사람의 메일 주소(로그인 때 확인된 주소)로 자기 가족만 보게 해요.
create or replace function public.coach_my_fids() returns setof text
language sql stable security definer set search_path = public as $$
  select fid from public.coach_members where email = lower(auth.jwt() ->> 'email')
$$;
revoke all on function public.coach_my_fids() from public, anon;
grant execute on function public.coach_my_fids() to authenticated;

drop policy if exists "가족 읽기" on public.coach_families;
create policy "가족 읽기" on public.coach_families for select to authenticated
  using (fid in (select public.coach_my_fids()));

drop policy if exists "가족 답 쓰기" on public.coach_families;
create policy "가족 답 쓰기" on public.coach_families for update to authenticated
  using (fid in (select public.coach_my_fids()))
  with check (fid in (select public.coach_my_fids()));

drop policy if exists "내 초대 보기" on public.coach_members;
create policy "내 초대 보기" on public.coach_members for select to authenticated
  using (email = lower(auth.jwt() ->> 'email'));

-- 부모는 doc만 고칠 수 있어요. 가족 만들기·초대·지우기는 Claude만 해요.
revoke all on public.coach_families from anon, authenticated;
revoke all on public.coach_members  from anon, authenticated;
grant select on public.coach_families to authenticated;
grant update (doc, updated_at) on public.coach_families to authenticated;
grant select on public.coach_members to authenticated;

-- 놀이 기록: 아이 놀이터(games.html)에서 끝낸 놀이(게임 id, 끝낸 단계가 있으면 'count-2'처럼)와, 부모가 누른 '오늘 했어요'만 남아요.
-- 맞았는지 틀렸는지, 걸린 시간은 남기지 않아요. 어떤 놀이를 언제 했는지만 남겨요.
-- 쓰기는 아래 함수로만 해요. 함수가 가족을 확인하고, 날짜는 서버가 한국 날짜로 적어요.
alter table public.coach_families add column if not exists log jsonb not null default '[]'::jsonb;

create or replace function public.coach_log_add(p_fid text, p_kind text, p_id text) returns integer
language plpgsql volatile security definer set search_path = public as $$
declare n integer;
begin
  if p_fid is null or not exists (select 1 from public.coach_my_fids() f where f = p_fid) then
    raise exception 'not your family' using errcode = '42501';
  end if;
  if not ((p_kind = 'game' and p_id ~ '^[a-z]{2,12}(-[1-9])?$') or (p_kind = 'play' and p_id ~ '^놀[0-9]{1,3}$')) then
    raise exception 'bad entry' using errcode = '22023';
  end if;
  update public.coach_families c
     set log = (select coalesce(jsonb_agg(x.e order by x.o), '[]'::jsonb)
                  from (select e, o from jsonb_array_elements(
                          c.log || jsonb_build_array(jsonb_build_object(
                            'k', p_kind, 'id', p_id,
                            'd', to_char(now() at time zone 'Asia/Seoul', 'YYYY-MM-DD'))))
                          with ordinality as t(e, o)
                        order by o desc limit 300) x)
   where c.fid = p_fid
   returning jsonb_array_length(c.log) into n;
  return n;
end $$;
revoke all on function public.coach_log_add(text, text, text) from public, anon;
grant execute on function public.coach_log_add(text, text, text) to authenticated;

-- AI 코치 사용량 (2026-12-15): 코치에게 묻기·놀이 다시 짜기를 할 때마다 한 번씩 세요.
-- 가족마다 하루 몇 번, 모든 가족 합쳐 한 달 몇 번까지만 돼요. 넘으면 사이트가 규칙 코치로 답해요.
-- 숫자는 coach_ai_limits 한 줄에서 Claude(주인)가 바꿔요. 부모는 이 표들을 읽거나 고칠 수 없어요.
create table if not exists public.coach_ai_usage (
  fid text not null references public.coach_families(fid) on delete cascade,
  day date not null,
  n   integer not null default 0,
  primary key (fid, day)
);
create table if not exists public.coach_ai_limits (
  id integer primary key check (id = 1),
  per_family_day integer not null default 20,
  all_month integer not null default 300
);
insert into public.coach_ai_limits(id) values (1) on conflict (id) do nothing;
alter table public.coach_ai_usage  enable row level security;
alter table public.coach_ai_limits enable row level security;
revoke all on public.coach_ai_usage  from anon, authenticated;
revoke all on public.coach_ai_limits from anon, authenticated;

create or replace function public.coach_ai_take(p_fid text) returns integer
language plpgsql volatile security definer set search_path = public as $$
declare d date := (now() at time zone 'Asia/Seoul')::date; lim record; used integer; n integer;
begin
  if p_fid is null or not exists (select 1 from public.coach_my_fids() f where f = p_fid) then
    raise exception 'not your family' using errcode = '42501';
  end if;
  select per_family_day, all_month into lim from public.coach_ai_limits where id = 1;
  select coalesce(sum(u.n), 0) into used from public.coach_ai_usage u
   where u.day >= date_trunc('month', d)::date;
  if used >= lim.all_month then
    raise exception 'month_cap' using errcode = 'P0001';
  end if;
  insert into public.coach_ai_usage as u (fid, day, n) values (p_fid, d, 1)
  on conflict (fid, day) do update set n = u.n + 1 where u.n < lim.per_family_day
  returning u.n into n;
  if n is null then
    raise exception 'day_cap' using errcode = 'P0001';
  end if;
  return lim.per_family_day - n;
end $$;
revoke all on function public.coach_ai_take(text) from public, anon;
grant execute on function public.coach_ai_take(text) to authenticated;

-- Claude 코치 질문함 (2026-12-15): AI 코치 키를 넣기 전에는 '코치에게 묻기'와 '이번 주 놀이 짜기'가
-- 여기에 '기다림'으로 남아요. 주인이 Claude에게 "코치 질문 답해 줘"라고 하면 Claude가 읽고 답을 적어요.
-- 부모는 자기 가족 줄만 읽고, 새 질문은 아래 함수로만 남겨요. 답은 Claude(주인)만 적어요.
create table if not exists public.coach_asks (
  id bigint generated always as identity primary key,
  fid text not null references public.coach_families(fid) on delete cascade,
  kind text not null check (kind in ('ask', 'plan')),
  q text not null default '' check (char_length(q) <= 400),
  base jsonb,
  status text not null default 'pending' check (status in ('pending', 'answered')),
  answer jsonb,
  created_at timestamptz not null default now(),
  answered_at timestamptz
);
create index if not exists coach_asks_fid on public.coach_asks(fid, created_at desc);
alter table public.coach_asks enable row level security;
revoke all on public.coach_asks from anon, authenticated;
grant select on public.coach_asks to authenticated;
drop policy if exists "가족 질문 읽기" on public.coach_asks;
create policy "가족 질문 읽기" on public.coach_asks for select to authenticated
  using (fid in (select public.coach_my_fids()));

create or replace function public.coach_ask_add(p_fid text, p_kind text, p_q text, p_base jsonb) returns bigint
language plpgsql volatile security definer set search_path = public as $$
declare new_id bigint;
begin
  if p_fid is null or not exists (select 1 from public.coach_my_fids() f where f = p_fid) then
    raise exception 'not your family' using errcode = '42501';
  end if;
  if p_kind not in ('ask', 'plan') or char_length(coalesce(p_q, '')) > 400
     or (p_kind = 'ask' and char_length(btrim(coalesce(p_q, ''))) = 0) then
    raise exception 'bad entry' using errcode = '22023';
  end if;
  if (select count(*) from public.coach_asks a where a.fid = p_fid and a.status = 'pending') >= 10 then
    raise exception 'too_many' using errcode = 'P0001';
  end if;
  insert into public.coach_asks(fid, kind, q, base)
  values (p_fid, p_kind, btrim(coalesce(p_q, '')),
          case when jsonb_typeof(p_base) = 'object'
               then jsonb_build_object('han', p_base->'han', 'su', p_base->'su') end)
  returning id into new_id;
  return new_id;
end $$;
revoke all on function public.coach_ask_add(text, text, text, jsonb) from public, anon;
grant execute on function public.coach_ask_add(text, text, text, jsonb) to authenticated;
