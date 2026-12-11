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

-- 놀이 기록: 아이 놀이터(games.html)에서 끝낸 놀이와, 부모가 누른 '오늘 했어요'만 남아요.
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
  if not ((p_kind = 'game' and p_id ~ '^[a-z]{2,12}$') or (p_kind = 'play' and p_id ~ '^놀[0-9]{1,3}$')) then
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
