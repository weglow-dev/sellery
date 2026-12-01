-- ============================================================
-- 0131 · MYR 운영 콘솔 파트너팀 톡 — 목록 · 대화 · 답장을 실데이터로(docs/myr-admin-plan.md "파트너팀 톡" · 화면 docs/myr-admin-screens.md §7-2)
--
--   0125 의 운영 RPC(목록 · 대화 · 답장)를 운영 콘솔이 쓰도록 화면에 필요한 값을 더한다. 판정은 0125 그대로(답할 차례 myr_partner_waiting ·
--   운영 안 읽음 myr_partner_admin_unread · 본문 myr_partner_body_ok). 화면은 응답 값을 글자로만 바꾼다.
--   운영자 이름은 싣지 않는다 — 운영 콘솔은 계정 하나로 쓰고 말풍선은 "MYR 운영팀"(2026-12-01 결정 · 계획 문서의 "운영용 메시지 JSON" 은 필요 없어졌다).
--
--   myr_minutes_since(at, now)                지난 분 수(0 이상 · 시각이 없으면 null)
--   myr_partner_wait_mins(t, now)             답할 차례인 방이 기다린 분(마지막 메시지부터) — 답할 차례가 아니면 null. 목록 · 대화가 같이 쓴다
--   myr_partner_seller_json(s)                대화 머리의 크리에이터(id · 이름 · 핸들 · 사진 · 채널) — 목록 · 대화가 같이 쓴다
--   myr_app_admin_partner_threads(waiting_only, now)   0125 + seller(사진 · 채널) · wait_mins(반환은 배열 그대로 · 인자 p_now 추가로 다시 만든다)
--   myr_app_admin_partner_talk(seller, mark_read, now) 0125 + seller · waiting · wait_mins · last_sender — 메시지가 없는 크리에이터도 연다(먼저 말 걸기). 거부: NOT_FOUND
--   myr_app_admin_partner_counts(now)         홈 · 메뉴 배지 · 탭 숫자 — { waiting, total, oldest_wait_mins } · 목록 RPC 결과를 센다(같은 판정 하나)
--   답장 myr_app_admin_partner_reply 는 0125 그대로(p_admin 에 세션 운영자 id).
--   모두 service_role 만(운영 콘솔 서버가 운영자 세션을 확인한 뒤 부른다 · anon · authenticated EXECUTE 없음).
-- ============================================================

create or replace function public.myr_minutes_since(p_at timestamptz, p_now timestamptz default now())
returns integer
language sql
immutable
as $$
  select case when p_at is null then null else greatest(floor(extract(epoch from (p_now - p_at)) / 60)::integer, 0) end
$$;
revoke all on function public.myr_minutes_since(timestamptz, timestamptz) from public, anon, authenticated;

create or replace function public.myr_partner_wait_mins(t public.myr_partner_threads, p_now timestamptz default now())
returns integer
language sql
immutable
as $$
  select case when public.myr_partner_waiting(t) then public.myr_minutes_since(t.last_message_at, p_now) end
$$;
revoke all on function public.myr_partner_wait_mins(public.myr_partner_threads, timestamptz) from public, anon, authenticated;

create or replace function public.myr_partner_seller_json(s public.sellers)
returns jsonb
language sql
stable
as $$
  select jsonb_build_object('id', s.id, 'name', s.name, 'handle', s.handle, 'avatar_url', s.avatar_url, 'platform', s.platform)
$$;
revoke all on function public.myr_partner_seller_json(public.sellers) from public, anon, authenticated;

-- 0125 정의 + seller · wait_mins · p_now(인자가 늘어 다시 만든다 · 반환 모양은 배열 그대로 · 기존 칸 그대로)
drop function if exists public.myr_app_admin_partner_threads(boolean);
create or replace function public.myr_app_admin_partner_threads(p_waiting_only boolean default false, p_now timestamptz default now())
returns jsonb
language sql
stable
security definer
set search_path to 'public'
as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'seller_id', t.seller_id, 'handle', s.handle, 'name', s.name, 'seller', public.myr_partner_seller_json(s),
           'last_sender', t.last_sender, 'last_preview', t.last_preview, 'last_message_at', t.last_message_at,
           'waiting', public.myr_partner_waiting(t), 'wait_mins', public.myr_partner_wait_mins(t, p_now),
           'unread', public.myr_partner_admin_unread(t.seller_id))
         order by public.myr_partner_waiting(t) desc, t.last_message_at desc nulls last), '[]'::jsonb)
    from public.myr_partner_threads t
    join public.sellers s on s.id = t.seller_id
   where t.last_message_at is not null
     and (not coalesce(p_waiting_only, false) or public.myr_partner_waiting(t))
$$;
revoke all on function public.myr_app_admin_partner_threads(boolean, timestamptz) from public, anon, authenticated;
grant execute on function public.myr_app_admin_partner_threads(boolean, timestamptz) to service_role;

-- 0125 정의 + seller · waiting · wait_mins · last_sender(대화 머리 한 줄) · p_now. 방이 없으면 waiting false · last_sender null
drop function if exists public.myr_app_admin_partner_talk(uuid, boolean);
create or replace function public.myr_app_admin_partner_talk(p_seller uuid, p_mark_read boolean default true, p_now timestamptz default now())
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  s public.sellers%rowtype;
  t public.myr_partner_threads%rowtype;
begin
  select * into s from public.sellers where id = p_seller;
  if not found then return jsonb_build_object('ok', false, 'code', 'NOT_FOUND'); end if;
  if coalesce(p_mark_read, false) then
    insert into public.myr_partner_threads (seller_id, admin_read_at) values (p_seller, now())
    on conflict (seller_id) do update set admin_read_at = now();
  end if;
  select * into t from public.myr_partner_threads where seller_id = p_seller;
  return jsonb_build_object('ok', true, 'seller', public.myr_partner_seller_json(s),
    'messages', public.myr_partner_messages_json(p_seller), 'unread', public.myr_partner_admin_unread(p_seller),
    'waiting', coalesce(public.myr_partner_waiting(t), false), 'wait_mins', public.myr_partner_wait_mins(t, p_now),
    'last_sender', t.last_sender);
end;
$$;
revoke all on function public.myr_app_admin_partner_talk(uuid, boolean, timestamptz) from public, anon, authenticated;
grant execute on function public.myr_app_admin_partner_talk(uuid, boolean, timestamptz) to service_role;

-- 홈 · 메뉴 배지 · 탭 숫자 — 목록 RPC 결과를 센다(답할 차례 · 대화가 있는 방 판정을 다시 쓰지 않는다)
create or replace function public.myr_app_admin_partner_counts(p_now timestamptz default now())
returns jsonb
language sql
stable
security definer
set search_path to 'public'
as $$
  select jsonb_build_object(
    'waiting', count(*) filter (where (e ->> 'waiting')::boolean),
    'total', count(*),
    'oldest_wait_mins', max((e ->> 'wait_mins')::integer))
    from jsonb_array_elements(public.myr_app_admin_partner_threads(false, p_now)) e
$$;
revoke all on function public.myr_app_admin_partner_counts(timestamptz) from public, anon, authenticated;
grant execute on function public.myr_app_admin_partner_counts(timestamptz) to service_role;
