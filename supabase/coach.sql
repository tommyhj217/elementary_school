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
