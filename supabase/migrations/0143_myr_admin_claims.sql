-- ============================================================
-- 0143 · MYR 운영 콘솔 교환 · 환불(docs/myr-admin-plan.md §6 · screens §8 · 작업 순서 7b)
--
--   CS 관리 > 교환 · 환불 목록 · 상세 · 운영 대행 승인/반려 · [회수 완료(운영 확인)] · [회수 다시 신청](0142 서버) · [환불 다시]를 실데이터로.
--   정해 둔 것(2026-12-29):
--     - 환불 실패 = 연속 3번 실패(이벗 발주와 같은 3번). 3번째 실패부터 "환불 실패"로 보이고 샵 크론은 더 시도하지 않는다 — 운영 [환불 다시] · 성공하면 횟수가 풀린다.
--     - 운영 대행 승인이 회수 없는 환불이면 콘솔이 승인 직후 바로 환불한다(실패하면 1번으로 세고 크론이 이어서) · 크리에이터 승인은 그대로 샵 크론.
--     - 승인 · 반려 메시지 한도 300자(시안) — 크리에이터 · 운영이 같은 한도 하나(myr_claim_message_max).
--     - [회수 완료]는 회수 운송장이 나왔거나(tracking) 운영이 직접 회수하는 줄(manual)일 때만 — 회수 신청 실패는 PICKUP_FAILED · 운송장 전은 NO_TRACKING.
--
--   칸 decided_role(seller · admin)                    누가 승인 · 반려했나 — 크리에이터 콘솔 "운영팀이 처리" · 운영 콘솔 타임라인
--   칸 refund_fail_count · refund_failed_at · refund_fail_reason   환불 연속 실패 횟수 · 마지막 실패 시각 · 이유(오류 종류만)
--   myr_claim_message_max()                            승인 · 반려 메시지 한도(300)
--   myr_claim_refund_tries()                           환불 실패로 보는 연속 실패 횟수(3)
--   myr_claim_refund_failed(r)                         환불 실패 — 환불할 차례인데 연속 실패가 한도 이상(칩 · [환불 다시] · 홈 칩 · 크론 제외)
--   myr_claim_collect_ready(r, i)                      회수 확인 필요(운영 차례) — 회수 상태 tracking · manual(회수 확인 필요 탭 · 배지)
--   myr_claim_pickup_busy(r, now)                      이벗 회수 신청 중(10분 잠금) — 0142 myr_claim_pickup_startable 의 식을 옮김(startable 은 이 함수를 쓴다 · 결과 같음)
--   myr_claim_collect_mode(r, i, now)                  [회수 완료]를 어떻게 누를 수 있나(2026-12-29 결정) — ready(회수 운송장 나옴 · 직접 회수) ·
--                                                      no_tracking(회수 신청 실패 · 운송장 대기 — 이벗 회수가 끝내 안 되거나 고객이 직접 보낸 경우 운영이 실물을 확인하고 넘긴다 · 신청 중이면 null) · null
--   myr_claim_done(r)                                  완료된 요청
--   myr_claim_pickup_route(r, i)                       회수 방법 — ebut(이벗 회수) · manual(운영이 직접 회수) · 회수가 없으면 null · 단계와 관계없이(회수가 끝난 뒤에도 물류 칸 · 타임라인이 읽는다)
--                                                      응답 pickup.route · 회수 상태 myr_claim_pickup_state 의 manual 이 같은 함수
--   myr_claim_approve_next(r, i, resolution)           그 처리 방법으로 승인하면 다음에 일어나는 일 — refund(바로 환불) · pickup(이벗 회수 신청) · manual(운영이 직접 회수) · reship(교환 발송)
--                                                      승인 응답 refund_now · pickup_now · next 와 운영 콘솔 승인 창(option_next)이 같은 함수
--   myr_claim_decide_apply(id, …, by, role)            승인 · 반려 본문(0116 myr_app_claim_decide 에서 뺐다) — 크리에이터 · 운영이 같이 부른다
--   myr_app_claim_decide                               0116 정의 → 본문은 위 함수(값 · 거부 코드 그대로 · 메시지 한도만 300)
--   myr_app_admin_claim_decide(code, admin, …)         운영 대행 승인 · 반려 — 같은 본문 · decided_role admin · 운영 기록 · 응답 pickup_now(바로 회수 신청할 차례)
--   myr_app_admin_claim_collected(code, admin, no_tracking)  0120 정의 → myr_claim_collect_mode 검사(운송장 없이는 no_tracking 확인 · 신청 중 BUSY) · 운영 기록 — 옛 인자 하나 · 둘짜리는 지운다
--   myr_app_claim_refunded(code, amount, admin)        0078 정의 → 실패 횟수 풀기 · 운영이면 기록 — 인자 둘짜리는 지운다
--   myr_app_claim_refund_fail(code, reason, admin)     환불 실패 한 번 기록(횟수 + 1 · 시각 · 이유) · 운영이면 기록
--   myr_app_claim_pickup_record(codes, ok, …, admin)   0142 정의 → 운영 콘솔이 신청했으면(대행 승인 직후 · [회수 다시 신청]) 운영 기록 pickup · pickup_fail — 인자 넷짜리는 지운다
--   myr_app_claims_refund_due                          0120 정의 → 환불 실패(3번)는 빼고
--   myr_admin_claim_phase(r, i)                        운영 콘솔 상태 하나 — waiting · pickup · pickup_failed · collect · refund · refund_failed · reship · done · rejected
--   myr_admin_claim_tabs(phase, refunds)               그 상태가 들어가는 목록 탭 — exchanges · refunds · collect · done · all
--   myr_admin_claim_home_tab(phase, refunds)           요청이 속한 곳(상세 뒤로가기 · 주소에 탭이 없을 때)
--   myr_admin_claim_hit(r, q)                          검색 — 요청번호 · 주문번호 · 고객 · 상품 · 크리에이터(이름 · 핸들)
--   myr_admin_claim_row(r, i, now)                     목록 줄 = 0140 myr_admin_claim_brief + 상태 · 탭 · 회수 · 환불 실패 · 금액
--   myr_app_admin_claim_list(tab, q, now)              목록 · 탭 숫자 · 요약(회수 확인 필요 · 그중 환불) — 거부 BAD_TAB
--   myr_app_admin_claim(code, now)                     상세(줄 · 요청 응답 · 메시지 한도 · 운영 기록) — 거부 NOT_FOUND
--   myr_app_admin_cs_counts(now)                       0140 정의 + 회수 확인 필요 · 그중 환불 · 회수 신청 실패 · 환불 실패
--   myr_refund_request_json                            0142 정의 + decided_role · refund_fail
--   새 RPC 는 service_role 만(anon · authenticated EXECUTE 없음).
-- ============================================================

-- ── 1. 칸 ────────────────────────────────────────────────

alter table public.myr_refund_requests
  add column if not exists decided_role       text check (decided_role in ('seller', 'admin')),
  add column if not exists refund_fail_count  integer not null default 0 check (refund_fail_count >= 0),
  add column if not exists refund_failed_at   timestamptz,
  add column if not exists refund_fail_reason text;

-- 지금까지 승인 · 반려는 크리에이터 콘솔(또는 운영 스크립트)뿐이었다 — 크리에이터로 둔다
update public.myr_refund_requests set decided_role = 'seller' where decided_at is not null and decided_role is null;

-- 완료 탭 — 최근 완료부터(지난 요청 전체를 정렬하지 않게)
create index if not exists myr_refund_requests_done_idx on public.myr_refund_requests (done_at desc) where status = 'done';

-- ── 2. 판정 ──────────────────────────────────────────────

-- 회수 방법 — 회수가 필요한 요청(needs_collect)만 · 원 줄이 이벗 발송이면 ebut(이벗 회수 신청 · 회수 운송장) · 아니면 manual(운영이 직접 회수).
-- 회수 상태(myr_claim_pickup_state)는 회수 단계에만 값이 있다 — 회수가 끝난 요청(환불 · 완료)도 어떻게 회수했는지를 화면이 다시 판정하지 않게 따로 둔다
create or replace function public.myr_claim_pickup_route(r public.myr_refund_requests, i public.myr_order_items)
returns text
language sql
immutable
as $$
  select case when not r.needs_collect then null
              when public.myr_line_ebut(i) then 'ebut'
              else 'manual' end
$$;
revoke all on function public.myr_claim_pickup_route(public.myr_refund_requests, public.myr_order_items) from public, anon, authenticated;

-- 요청 단계(0120) · 회수 상태(0142) — 본문은 그대로 · set search_path 만 뺀다(모든 이름이 public. 으로 고정 · 부르는 RPC 가 search_path 를 정한다).
-- 회수 상태의 manual 은 회수 방법(myr_claim_pickup_route)으로 — 회수 단계면 needs_collect 라 0142 의 not myr_line_ebut(i) 과 결과가 같다
-- SET 이 붙은 SQL 함수는 인라인되지 않아 줄마다 함수 호출이 된다 — 운영 콘솔 목록 · 숫자가 진행 중 요청마다 두 함수를 여러 번 부른다
-- (요청 2만 건 · 진행 중 1.8천 건 측정: 숫자 318ms → 12ms · 전체 탭 382ms → 192ms). 판정 결과는 같다(pgTAP 그대로 통과)
create or replace function public.myr_refund_request_step(r public.myr_refund_requests)
returns text
language sql
immutable
as $$
  select case
    when public.myr_claim_waiting(r) then 'decide'
    when not public.myr_claim_in_progress(r) then null
    when r.needs_collect and r.collected_at is null then 'collect'
    when r.needs_refund and r.refunded_at is null then 'refund'
    when r.needs_reship and r.reshipped_at is null then 'reship'
    else null end
$$;

create or replace function public.myr_claim_pickup_state(r public.myr_refund_requests, i public.myr_order_items)
returns text
language sql
immutable
as $$
  select case
    when public.myr_refund_request_step(r) is distinct from 'collect' then null
    when public.myr_claim_pickup_route(r, i) = 'manual' then 'manual'
    when r.pickup_tracking_no is not null then 'tracking'
    when r.pickup_at is not null then 'requested'
    when r.pickup_failed_at is not null then 'failed'
    else 'due' end
$$;

create or replace function public.myr_claim_message_max()
returns integer
language sql
immutable
as $$
  select 300
$$;
revoke all on function public.myr_claim_message_max() from public, anon, authenticated;

create or replace function public.myr_claim_refund_tries()
returns integer
language sql
immutable
as $$
  select 3
$$;
revoke all on function public.myr_claim_refund_tries() from public, anon, authenticated;

create or replace function public.myr_claim_refund_failed(r public.myr_refund_requests)
returns boolean
language sql
immutable
as $$
  select coalesce(public.myr_refund_request_step(r) = 'refund' and r.refund_fail_count >= public.myr_claim_refund_tries(), false)
$$;
revoke all on function public.myr_claim_refund_failed(public.myr_refund_requests) from public, anon, authenticated;

create or replace function public.myr_claim_collect_ready(r public.myr_refund_requests, i public.myr_order_items)
returns boolean
language sql
immutable
as $$
  select coalesce(public.myr_claim_pickup_state(r, i) in ('tracking', 'manual'), false)
$$;
revoke all on function public.myr_claim_collect_ready(public.myr_refund_requests, public.myr_order_items) from public, anon, authenticated;

-- 이벗 회수 신청 중인가 — 10분 안에 시작한 신청(끝나지 않은 신청은 10분 뒤 다시 잡힌다 · 0142 startable 의 식)
create or replace function public.myr_claim_pickup_busy(r public.myr_refund_requests, p_now timestamptz)
returns boolean
language sql
immutable
as $$
  select coalesce(r.pickup_started_at >= p_now - interval '10 minutes', false)
$$;
revoke all on function public.myr_claim_pickup_busy(public.myr_refund_requests, timestamptz) from public, anon, authenticated;
grant execute on function public.myr_claim_pickup_busy(public.myr_refund_requests, timestamptz) to service_role;

-- 0142 정의 그대로 — 10분 잠금만 myr_claim_pickup_busy 로(결과 같음)
create or replace function public.myr_claim_pickup_startable(r public.myr_refund_requests, i public.myr_order_items, p_now timestamptz)
returns boolean
language sql
immutable
set search_path = public
as $$
  select coalesce(public.myr_claim_pickup_pending(r, i)
                  and i.tracking_no is not null
                  and not public.myr_claim_pickup_busy(r, p_now), false)
$$;

-- [회수 완료]를 어떻게 누를 수 있나 — 버튼(상세 응답 collect_mode) · 서버 거절이 같은 함수.
--   ready = 회수 확인 필요(운송장 나옴 · 직접 회수) · no_tracking = 회수 신청 실패 · 운송장 대기에서 운영이 실물을 확인하고 운송장 없이 넘김(신청 중이면 안 됨) · null = 못 누름
create or replace function public.myr_claim_collect_mode(r public.myr_refund_requests, i public.myr_order_items, p_now timestamptz)
returns text
language sql
immutable
as $$
  select case when public.myr_claim_collect_ready(r, i) then 'ready'
              when public.myr_claim_pickup_state(r, i) in ('requested', 'failed') and not public.myr_claim_pickup_busy(r, p_now) then 'no_tracking' end
$$;
revoke all on function public.myr_claim_collect_mode(public.myr_refund_requests, public.myr_order_items, timestamptz) from public, anon, authenticated;
grant execute on function public.myr_claim_collect_mode(public.myr_refund_requests, public.myr_order_items, timestamptz) to service_role;

-- 승인하면 다음에 일어나는 일 — 승인 전 요청(r)과 원 줄(i) · 처리 방법으로. 회수가 필요하면(myr_claim_resolution_collects) 원 줄이 이벗 발송이면 이벗 회수 신청 ·
-- 아니면 운영이 직접 회수(승인 뒤 회수 상태 myr_claim_pickup_state 의 due · manual 과 같은 기준 myr_line_ebut) · 회수 없이 환불이 나가면 바로 환불 · 나머지는 교환 발송
create or replace function public.myr_claim_approve_next(r public.myr_refund_requests, i public.myr_order_items, p_resolution text)
returns text
language sql
immutable
as $$
  select case
    when p_resolution is null then null
    when public.myr_claim_resolution_collects(p_resolution, r.reason) then case when public.myr_line_ebut(i) then 'pickup' else 'manual' end
    when public.myr_claim_resolution_refunds(p_resolution) then 'refund'
    else 'reship' end
$$;
revoke all on function public.myr_claim_approve_next(public.myr_refund_requests, public.myr_order_items, text) from public, anon, authenticated;

create or replace function public.myr_claim_done(r public.myr_refund_requests)
returns boolean
language sql
immutable
as $$
  select r.status = 'done'
$$;
revoke all on function public.myr_claim_done(public.myr_refund_requests) from public, anon, authenticated;

-- ── 3. 승인 · 반려 본문 하나 ─────────────────────────────

-- 0116 myr_app_claim_decide 의 본문 — 부르는 쪽이 요청을 찾고 권한을 확인한 뒤 부른다(크리에이터 = 자기 상품 · 운영 = 운영자 세션).
--   p_by = 처리한 사람(auth user id · 스크립트면 null) · p_role = seller · admin
--   응답 next = 승인 뒤 일어나는 일(myr_claim_approve_next — 운영 콘솔 승인 창과 같은 함수) · refund_now = next refund · pickup_now = next pickup
--   (pickup = 승인 직후 회수 신청할 차례 — 운영 콘솔은 바로 신청하고, 크리에이터 승인은 샵 크론(5분)이 신청한다 · manual = 이벗을 부르지 않는다)
create or replace function public.myr_claim_decide_apply(p_id uuid, p_decision text, p_resolution text, p_message text, p_by uuid, p_role text)
returns jsonb
language plpgsql
volatile
security definer set search_path = public
as $$
declare
  r      public.myr_refund_requests%rowtype;
  i      public.myr_order_items%rowtype;
  v_msg  text := nullif(btrim(coalesce(p_message, '')), '');
  v_next text;
begin
  select * into r from public.myr_refund_requests where id = p_id for update;
  if not found then return jsonb_build_object('ok', false, 'code', 'NOT_FOUND'); end if;
  if p_role is null or p_role not in ('seller', 'admin') then return jsonb_build_object('ok', false, 'code', 'BAD_ROLE'); end if;
  if not public.myr_claim_waiting(r) then return jsonb_build_object('ok', false, 'code', 'NOT_PENDING', 'status', r.status); end if;
  -- 같은 묶음의 다른 요청을 동시에 승인해도 배송비가 두 번 빠지지 않게 묶음을 잠근다
  perform 1 from public.myr_refund_requests q where q.batch = r.batch for update;
  if p_decision is null or p_decision not in ('approve','reject') then return jsonb_build_object('ok', false, 'code', 'BAD_DECISION'); end if;
  -- 승인은 메시지 선택(비우면 null · 메일은 결과 · 다음 단계만) · 반려는 사유를 고객에게 알려야 하니 필수 · 둘 다 한도까지(0143 · 300자)
  if (p_decision = 'reject' and v_msg is null) or char_length(coalesce(v_msg, '')) > public.myr_claim_message_max() then
    return jsonb_build_object('ok', false, 'code', 'BAD_MESSAGE', 'max', public.myr_claim_message_max());
  end if;

  if p_decision = 'reject' then
    update public.myr_refund_requests set status = 'rejected', message = v_msg, decided_at = now(), decided_by = p_by, decided_role = p_role, done_at = now() where id = r.id
      returning * into r;
    return jsonb_build_object('ok', true, 'request', public.myr_refund_request_json(r), 'next', null, 'refund_now', false, 'pickup_now', false);
  end if;

  if p_resolution is null or not (p_resolution = any (public.myr_refund_request_options(r.kind, r.reason))) then
    return jsonb_build_object('ok', false, 'code', 'BAD_RESOLUTION');
  end if;
  -- 차감 뒤 0원 이하가 되면 부분 환불은 안 된다 — 콘솔 선택지(option_deductions null)와 같은 함수
  if public.myr_claim_option_blocked(r, p_resolution) then return jsonb_build_object('ok', false, 'code', 'BAD_RESOLUTION'); end if;
  select * into i from public.myr_order_items where id = r.order_item_id;
  v_next := public.myr_claim_approve_next(r, i, p_resolution);

  update public.myr_refund_requests
     set status = 'progress', resolution = p_resolution, message = v_msg, decided_at = now(), decided_by = p_by, decided_role = p_role,
         needs_refund  = public.myr_claim_resolution_refunds(p_resolution),
         needs_reship  = p_resolution in ('reship','reship_collect'),
         -- 파손 · 누액은 회수 없이(사진으로 확인) · 단순 변심 · 오배송 환불과 회수 후 재발송은 회수
         needs_collect = public.myr_claim_resolution_collects(p_resolution, r.reason),
         deduction     = public.myr_claim_option_deduction(r, p_resolution)
   where id = r.id
   returning * into r;
  return jsonb_build_object('ok', true, 'request', public.myr_refund_request_json(r),
                            'next', v_next, 'refund_now', v_next = 'refund', 'pickup_now', v_next = 'pickup');
end;
$$;
revoke all on function public.myr_claim_decide_apply(uuid, text, text, text, uuid, text) from public, anon, authenticated;

-- 0116 정의 → 크리에이터 확인만 여기 · 본문은 myr_claim_decide_apply
create or replace function public.myr_app_claim_decide(p_code text, p_user uuid, p_decision text, p_resolution text, p_message text)
returns jsonb
language plpgsql
volatile
security definer set search_path = public
as $$
declare v_id uuid;
begin
  select r2.id into v_id from public.myr_refund_requests r2 join public.sellers s on s.id = r2.seller_id
   where s.user_id = p_user and r2.code = lower(btrim(coalesce(p_code, ''))) for update of r2;
  if not found or p_user is null then return jsonb_build_object('ok', false, 'code', 'NOT_FOUND'); end if;
  return public.myr_claim_decide_apply(v_id, p_decision, p_resolution, p_message, p_user, 'seller');
end;
$$;
revoke all on function public.myr_app_claim_decide(text, uuid, text, text, text) from public, anon, authenticated;
grant execute on function public.myr_app_claim_decide(text, uuid, text, text, text) to service_role;

-- 운영 대행 승인 · 반려(2026-11-13 결정 — 기한과 관계없이 언제든) · 운영자는 세션(p_admin)
create or replace function public.myr_app_admin_claim_decide(p_code text, p_admin uuid, p_decision text, p_resolution text, p_message text)
returns jsonb
language plpgsql
volatile
security definer set search_path = public
as $$
declare
  v_id  uuid;
  v_out jsonb;
begin
  select id into v_id from public.myr_refund_requests where code = lower(btrim(coalesce(p_code, ''))) for update;
  if not found then return jsonb_build_object('ok', false, 'code', 'NOT_FOUND'); end if;
  v_out := public.myr_claim_decide_apply(v_id, p_decision, p_resolution, p_message, p_admin, 'admin');
  if (v_out ->> 'ok')::boolean then
    perform public.myr_admin_log('claim', v_id, p_decision,
                                 jsonb_build_object('resolution', case when p_decision = 'approve' then p_resolution end), p_admin);
  end if;
  return v_out;
end;
$$;
revoke all on function public.myr_app_admin_claim_decide(text, uuid, text, text, text) from public, anon, authenticated;
grant execute on function public.myr_app_admin_claim_decide(text, uuid, text, text, text) to service_role;

-- ── 4. 회수 완료(운영 확인) ──────────────────────────────

-- p_no_tracking(2026-12-29) — 회수 신청 실패 · 운송장 대기에서 운송장 없이 넘긴다는 운영 확인(버튼 [운송장 없이 회수 완료]) · 운영 기록 detail no_tracking
drop function if exists public.myr_app_admin_claim_collected(text);
drop function if exists public.myr_app_admin_claim_collected(text, uuid);
create or replace function public.myr_app_admin_claim_collected(p_code text, p_admin uuid default null, p_no_tracking boolean default false)
returns jsonb
language plpgsql
volatile
security definer set search_path = public
as $$
declare
  r public.myr_refund_requests%rowtype;
  i public.myr_order_items%rowtype;
  v_mode text;
begin
  select * into r from public.myr_refund_requests where code = lower(btrim(coalesce(p_code, ''))) for update;
  if not found then return jsonb_build_object('ok', false, 'code', 'NOT_FOUND'); end if;
  if r.collected_at is not null then
    return jsonb_build_object('ok', true, 'already', true, 'refund_now', public.myr_refund_request_step(r) = 'refund', 'request', public.myr_refund_request_json(r));
  end if;
  if not public.myr_claim_in_progress(r) or not r.needs_collect then return jsonb_build_object('ok', false, 'code', 'NOT_READY', 'status', r.status); end if;
  select * into i from public.myr_order_items where id = r.order_item_id;
  -- 버튼과 같은 함수(myr_claim_collect_mode): 운송장 나옴 · 직접 회수는 그대로 · 회수 신청 실패 · 운송장 대기는 운송장 없이 넘긴다는 확인(p_no_tracking)이 있어야
  v_mode := public.myr_claim_collect_mode(r, i, now());
  if v_mode is null and public.myr_claim_pickup_busy(r, now()) then return jsonb_build_object('ok', false, 'code', 'BUSY'); end if;
  if v_mode is null or (v_mode = 'no_tracking' and not coalesce(p_no_tracking, false)) then
    return jsonb_build_object('ok', false, 'code', case when public.myr_claim_pickup_state(r, i) = 'failed' then 'PICKUP_FAILED' else 'NO_TRACKING' end);
  end if;
  update public.myr_refund_requests set collected_at = now() where id = r.id;
  perform public.myr_refund_request_finish(r.id);
  perform public.myr_admin_log('claim', r.id, 'collected', case when v_mode = 'no_tracking' then '{"no_tracking": true}'::jsonb else '{}'::jsonb end, p_admin);
  select * into r from public.myr_refund_requests where id = r.id;
  return jsonb_build_object('ok', true, 'already', false, 'refund_now', public.myr_refund_request_step(r) = 'refund', 'request', public.myr_refund_request_json(r));
end;
$$;
revoke all on function public.myr_app_admin_claim_collected(text, uuid, boolean) from public, anon, authenticated;
grant execute on function public.myr_app_admin_claim_collected(text, uuid, boolean) to service_role;

-- ── 4-1. 이벗 회수 신청 결과 ─────────────────────────────

-- 0142 정의 + 운영 처리 기록 — 운영 콘솔이 신청했으면(p_admin · 대행 승인 직후 · [회수 다시 신청]) 기록된 요청마다 pickup(접수 코드) · pickup_fail(이유).
-- 크론(샵 · p_admin 없음)은 기록하지 않는다(환불 실패와 같은 기준 — 운영 콘솔에서 한 것만). 칸 · 거부 코드는 0142 그대로
drop function if exists public.myr_app_claim_pickup_record(text[], boolean, text, text);
create or replace function public.myr_app_claim_pickup_record(p_codes text[], p_ok boolean, p_pickup_code text default null, p_reason text default null, p_admin uuid default null)
returns jsonb
language plpgsql
volatile
security definer set search_path = public
as $$
declare v_ids uuid[];
begin
  if p_ok is null then return jsonb_build_object('ok', false, 'code', 'BAD_RESULT'); end if;
  with u as (
    update public.myr_refund_requests r
       set pickup_started_at  = null,
           pickup_at          = case when p_ok then now() else r.pickup_at end,
           pickup_code        = case when p_ok then nullif(left(btrim(coalesce(p_pickup_code, '')), 60), '') else r.pickup_code end,
           pickup_failed_at   = case when p_ok then null else now() end,
           pickup_fail_reason = case when p_ok then null else public.myr_ebut_fail_reason(p_reason) end
     where r.id in (select r2.id
                      from public.myr_refund_requests r2
                      join public.myr_order_items i2 on i2.id = r2.order_item_id
                     where r2.code = any (select lower(btrim(c)) from unnest(coalesce(p_codes, '{}'::text[])) c)
                       and public.myr_claim_pickup_recordable(r2, i2))
    returning r.id, r.pickup_code, r.pickup_fail_reason)
  select array_agg(u.id) into v_ids from u;
  if v_ids is null then return jsonb_build_object('ok', false, 'code', 'NOT_STARTED'); end if;
  if p_admin is not null then
    perform public.myr_admin_log('claim', q.id, case when p_ok then 'pickup' else 'pickup_fail' end,
                                 case when p_ok then jsonb_build_object('code', q.pickup_code) else jsonb_build_object('reason', q.pickup_fail_reason) end, p_admin)
       from public.myr_refund_requests q where q.id = any (v_ids);
  end if;
  return jsonb_build_object('ok', true, 'count', cardinality(v_ids));
end;
$$;
revoke all on function public.myr_app_claim_pickup_record(text[], boolean, text, text, uuid) from public, anon, authenticated;
grant execute on function public.myr_app_claim_pickup_record(text[], boolean, text, text, uuid) to service_role;

-- ── 5. 환불 결과 ─────────────────────────────────────────

drop function if exists public.myr_app_claim_refunded(text, integer);
create or replace function public.myr_app_claim_refunded(p_code text, p_amount integer, p_admin uuid default null)
returns jsonb
language plpgsql
volatile
security definer set search_path = public
as $$
declare r public.myr_refund_requests%rowtype; v_status text;
begin
  select * into r from public.myr_refund_requests where code = lower(btrim(coalesce(p_code, ''))) for update;
  if not found then return jsonb_build_object('ok', false, 'code', 'NOT_FOUND'); end if;
  if r.refunded_at is not null then return jsonb_build_object('ok', true, 'already', true, 'status', r.status); end if;
  if public.myr_refund_request_step(r) is distinct from 'refund' then return jsonb_build_object('ok', false, 'code', 'NOT_READY', 'status', r.status); end if;
  -- 0143: 환불되면 실패 횟수 · 이유를 푼다
  update public.myr_refund_requests
     set refunded_at = now(), refund_amount = greatest(coalesce(p_amount, 0), 0),
         refund_fail_count = 0, refund_failed_at = null, refund_fail_reason = null
   where id = r.id;
  v_status := public.myr_refund_request_finish(r.id);
  if p_admin is not null then
    perform public.myr_admin_log('claim', r.id, 'refund', jsonb_build_object('amount', greatest(coalesce(p_amount, 0), 0)), p_admin);
  end if;
  return jsonb_build_object('ok', true, 'already', false, 'status', v_status);
end;
$$;
revoke all on function public.myr_app_claim_refunded(text, integer, uuid) from public, anon, authenticated;
grant execute on function public.myr_app_claim_refunded(text, integer, uuid) to service_role;

-- 환불 실패 한 번 — 이유는 오류 종류만(토스 코드 · 메시지 · 개인정보 없음 · 300자 — 이벗 실패 이유와 같은 정리 함수)
create or replace function public.myr_app_claim_refund_fail(p_code text, p_reason text, p_admin uuid default null)
returns jsonb
language plpgsql
volatile
security definer set search_path = public
as $$
declare r public.myr_refund_requests%rowtype;
begin
  select * into r from public.myr_refund_requests where code = lower(btrim(coalesce(p_code, ''))) for update;
  if not found then return jsonb_build_object('ok', false, 'code', 'NOT_FOUND'); end if;
  if public.myr_refund_request_step(r) is distinct from 'refund' then return jsonb_build_object('ok', false, 'code', 'NOT_READY', 'status', r.status); end if;
  update public.myr_refund_requests
     set refund_fail_count = refund_fail_count + 1, refund_failed_at = now(), refund_fail_reason = public.myr_ebut_fail_reason(p_reason)
   where id = r.id
   returning * into r;
  if p_admin is not null then
    perform public.myr_admin_log('claim', r.id, 'refund_fail', jsonb_build_object('reason', r.refund_fail_reason), p_admin);
  end if;
  return jsonb_build_object('ok', true, 'count', r.refund_fail_count, 'failed', public.myr_claim_refund_failed(r));
end;
$$;
revoke all on function public.myr_app_claim_refund_fail(text, text, uuid) from public, anon, authenticated;
grant execute on function public.myr_app_claim_refund_fail(text, text, uuid) to service_role;

-- 0120 정의 → 환불 실패(연속 3번)는 크론이 더 시도하지 않는다(운영 [환불 다시])
create or replace function public.myr_app_claims_refund_due(p_age interval default interval '5 minutes', p_limit integer default 20)
returns jsonb
language sql
stable
security definer set search_path = public
as $$
  select coalesce((
    select jsonb_agg(jsonb_build_object('code', r.code, 'order_id', r.order_id, 'item_id', r.order_item_id, 'seller_id', r.seller_id, 'qty', r.qty,
                                        'reason', r.reason, 'note', r.note, 'photos', to_jsonb(r.photos), 'deduction', r.deduction) order by r.updated_at)
      from (select * from public.myr_refund_requests r
             where public.myr_claim_in_progress(r) and public.myr_refund_request_step(r) = 'refund' and not public.myr_claim_refund_failed(r)
               and r.updated_at < now() - p_age
             order by r.updated_at limit greatest(coalesce(p_limit, 20), 1)) r
  ), '[]'::jsonb)
$$;
revoke all on function public.myr_app_claims_refund_due(interval, integer) from public, anon, authenticated;
grant execute on function public.myr_app_claims_refund_due(interval, integer) to service_role;

-- ── 6. 요청 응답 ─────────────────────────────────────────

-- 0142 정의 + decided_role · refund_fail(나머지 그대로)
create or replace function public.myr_refund_request_json(r public.myr_refund_requests)
returns jsonb
language sql
stable
security definer set search_path = public
as $function$
  select jsonb_build_object(
    'id', r.id, 'code', r.code, 'status', r.status, 'open', public.myr_claim_status_open(r.status), 'step', public.myr_refund_request_step(r),
    -- 0116: 크리에이터 답변을 기다리는지 · 답변 기한(설정 myr_claim_answer · 기다릴 때만) — 콘솔 탭 · 대기 수 · 기한 문구가 상태 · 날짜로 다시 판정하지 않는다
    'waiting', public.myr_claim_waiting(r), 'due', public.myr_claim_due_json(r, now()),
    'kind', r.kind, 'reason', r.reason, 'qty', r.qty, 'note', r.note, 'photos', to_jsonb(r.photos),
    'options', to_jsonb(public.myr_refund_request_options(r.kind, r.reason)),
    -- 처리 방법마다 회수가 필요한가(승인과 같은 함수) — 콘솔 처리 방법 안내가 사유로 다시 판정하지 않는다
    'option_collects', coalesce((select jsonb_object_agg(x, public.myr_claim_resolution_collects(x, r.reason)) from unnest(public.myr_refund_request_options(r.kind, r.reason)) x), '{}'::jsonb),
    -- 0105: 환불이 나가는 처리마다 뺄 왕복 배송비(승인과 같은 함수) · 차감 뒤 0원 이하라 고를 수 없으면 null — 콘솔 예상 금액 · 선택지가 처리 방법으로 다시 판정하지 않는다
    'option_deductions', coalesce((select jsonb_object_agg(x, case when public.myr_claim_option_blocked(r, x) then null else public.myr_claim_option_deduction(r, x) end)
                                     from unnest(public.myr_refund_request_options(r.kind, r.reason)) x where public.myr_claim_resolution_refunds(x)), '{}'::jsonb),
    'resolution', r.resolution, 'message', r.message, 'decided_at', r.decided_at,
    -- 0143: 누가 처리했나(seller · admin) — 크리에이터 콘솔 "운영팀이 처리"
    'decided_role', r.decided_role,
    'needs_collect', r.needs_collect, 'collected_at', r.collected_at,
    -- 0142: 이벗 회수 — 상태(myr_claim_pickup_state · 회수 단계가 아니면 null) · 접수 · 실패 · 회수 운송장
    'pickup', jsonb_build_object('state', public.myr_claim_pickup_state(r, i), 'route', public.myr_claim_pickup_route(r, i), 'code', r.pickup_code, 'at', r.pickup_at,
                                 'failed_at', r.pickup_failed_at, 'fail_reason', r.pickup_fail_reason,
                                 'tracking_no', r.pickup_tracking_no, 'tracking_at', r.pickup_tracking_at),
    'needs_reship', r.needs_reship, 'reship_courier', r.reship_courier, 'reship_tracking_no', r.reship_tracking_no, 'reshipped_at', r.reshipped_at,
    'needs_refund', r.needs_refund, 'deduction', r.deduction, 'return_fee', public.myr_refund_request_fee_due(r),
    'refund_amount', r.refund_amount, 'refunded_at', r.refunded_at, 'done_at', r.done_at, 'created_at', r.created_at,
    -- 0143: 환불 실패(연속 3번 · myr_claim_refund_failed) · 횟수 · 마지막 실패
    'refund_fail', jsonb_build_object('failed', public.myr_claim_refund_failed(r), 'count', r.refund_fail_count, 'at', r.refund_failed_at, 'reason', r.refund_fail_reason),
    'amount', public.myr_line_amount(i.unit_price, r.qty),
    -- 환불이 끝난 요청을 결제 기준으로 — 결제 금액(상품 + 함께 돌려준 처음 배송비) = 환불액 + 차감 · 환불 전이면 refund_paid null · shipping_back 0
    'refund_paid', public.myr_claim_refund_paid(r),
    'shipping_back', greatest(public.myr_claim_refund_paid(r) - public.myr_line_amount(i.unit_price, r.qty), 0),
    'buyer_name', o.buyer_name,
    'buyer_phone', public.myr_mask_phone(coalesce(o.buyer_phone, o.shipping ->> 'phone')),
    'order', jsonb_build_object('id', o.id, 'code', o.code, 'status', o.status, 'paid_at', o.paid_at, 'is_member', o.user_id is not null,
                                'shipping_fee', o.shipping_fee,
                                'item', jsonb_build_object('id', i.id, 'name', i.product_name, 'option', i.option_name, 'qty', i.qty, 'unit_price', i.unit_price, 'amount', i.amount,
                                                           'refunded_qty', i.refunded_qty, 'status', i.status, 'ship_status', i.ship_status,
                                                           'courier', i.courier, 'tracking_no', i.tracking_no,
                                                           'shipped_at', i.shipped_at, 'delivered_at', i.delivered_at),
                                -- 같은 주문에서 같은 크리에이터의 다른 줄(요청이 걸리지 않은 상품 포함) — 콘솔 "주문 · 배송" 칸의 "함께 주문한 상품".
                                --   다른 크리에이터 줄은 싣지 않는다(콘솔 주문 탭과 같은 범위) · 남은 수량 · 살아 있는 줄 · 열린 요청은 기존 판정 함수 값
                                'others', coalesce((select jsonb_agg(jsonb_build_object(
                                                     'id', x.id, 'name', x.product_name, 'option', x.option_name, 'qty', x.qty, 'amount', x.amount,
                                                     'refunded_qty', x.refunded_qty, 'has_refund', public.myr_line_has_refund(x), 'status', x.status, 'ship_status', x.ship_status,
                                                     'left_qty', public.myr_line_left(x), 'live', public.myr_line_live(x), 'delivered_at', x.delivered_at,
                                                     'claim', public.myr_line_open_claim(x))
                                                   order by x.created_at, x.id)
                                                     from public.myr_order_items x
                                                    where x.order_id = o.id and x.seller_id = r.seller_id and x.id <> r.order_item_id), '[]'::jsonb)),
    'product', (select jsonb_build_object('id', p.id, 'code', p.code, 'name', p.name, 'tile', p.tile, 'icon', p.icon, 'thumb_url', p.thumb_url) from public.myr_products p where p.id = r.product_id),
    'seller', (select jsonb_build_object('id', s.id, 'name', s.name, 'handle', s.handle) from public.sellers s where s.id = r.seller_id))
    from public.myr_orders o
    join public.myr_order_items i on i.id = r.order_item_id
   where o.id = r.order_id
$function$;

-- ── 7. 운영 콘솔 상태 · 탭 ───────────────────────────────

-- 상태 하나 — 칩 · 운영 할 일 · 탭이 이 값만 읽는다
--   waiting 크리에이터 답변 대기(승인 전) · pickup 회수 접수 전/접수됨(운송장 대기) · pickup_failed 회수 신청 실패 · collect 회수 확인 필요(운송장 나옴 · 직접 회수)
--   refund 환불할 차례(크론 · 실패 3번 전) · refund_failed 환불 실패 · reship 재발송(교환 발주 · 7c) · done 완료 · rejected 반려
create or replace function public.myr_admin_claim_phase(r public.myr_refund_requests, i public.myr_order_items)
returns text
language sql
immutable
as $$
  select case
    when public.myr_claim_waiting(r) then 'waiting'
    when not public.myr_claim_in_progress(r) then r.status
    else case public.myr_refund_request_step(r)
           when 'collect' then case when public.myr_claim_collect_ready(r, i) then 'collect'
                                    when public.myr_claim_pickup_state(r, i) = 'failed' then 'pickup_failed'
                                    else 'pickup' end
           when 'refund' then case when public.myr_claim_refund_failed(r) then 'refund_failed' else 'refund' end
           when 'reship' then 'reship'
           else 'progress' end
  end
$$;
revoke all on function public.myr_admin_claim_phase(public.myr_refund_requests, public.myr_order_items) from public, anon, authenticated;

-- 탭(시안 2026-11-27): 교환 = 재발송 처리(회수 단계 + 재발송) · 환불 = 환불 처리(회수 단계 + 환불) · 회수 확인 필요 · 완료 · 전체(승인 전 · 반려 제외 — 고객 문의에서 본다)
--   한 요청이 두 탭에 보일 수 있다(회수 확인 필요 + 교환/환불)
create or replace function public.myr_admin_claim_tabs(p_phase text, p_refunds boolean)
returns text[]
language sql
immutable
as $$
  select array_remove(array[
    case when not p_refunds and p_phase in ('pickup', 'pickup_failed', 'collect', 'reship', 'progress') then 'exchanges' end,
    case when p_refunds and p_phase in ('pickup', 'pickup_failed', 'collect', 'refund', 'refund_failed', 'progress') then 'refunds' end,
    case when p_phase = 'collect' then 'collect' end,
    case when p_phase = 'done' then 'done' end,
    case when p_phase not in ('waiting', 'rejected') then 'all' end], null)
$$;
revoke all on function public.myr_admin_claim_tabs(text, boolean) from public, anon, authenticated;

-- 요청이 속한 곳 — 승인 전 · 반려는 고객 문의 탭(inq_claims · inq_answered) · 완료 · 환불 · 교환
create or replace function public.myr_admin_claim_home_tab(p_phase text, p_refunds boolean)
returns text
language sql
immutable
as $$
  select case p_phase when 'waiting' then 'inq_claims' when 'rejected' then 'inq_answered' when 'done' then 'done'
                      else case when p_refunds then 'refunds' else 'exchanges' end end
$$;
revoke all on function public.myr_admin_claim_home_tab(text, boolean) from public, anon, authenticated;

create or replace function public.myr_admin_claim_hit(r public.myr_refund_requests, p_q text)
returns boolean
language sql
stable
as $$
  select p_q is null
      or r.code ilike '%' || p_q || '%'
      or exists (select 1 from public.myr_orders o where o.id = r.order_id and (o.code ilike '%' || p_q || '%' or o.buyer_name ilike '%' || p_q || '%'))
      or exists (select 1 from public.myr_products p where p.id = r.product_id and p.name ilike '%' || p_q || '%')
      or exists (select 1 from public.sellers s where s.id = r.seller_id and (s.name ilike '%' || p_q || '%' or s.handle ilike '%' || p_q || '%'))
$$;
revoke all on function public.myr_admin_claim_hit(public.myr_refund_requests, text) from public, anon, authenticated;

-- 목록 줄 — 0140 줄(고객 이름 가림 · 기한) + 운영 콘솔 상태 · 탭 · 회수 · 환불 실패 · 금액
create or replace function public.myr_admin_claim_row(r public.myr_refund_requests, i public.myr_order_items, p_now timestamptz)
returns jsonb
language sql
stable
set search_path = public
as $$
  select public.myr_admin_claim_brief(r, p_now) || jsonb_build_object(
    'phase', x.phase, 'home_tab', public.myr_admin_claim_home_tab(x.phase, r.needs_refund),
    'resolution', r.resolution, 'needs_refund', r.needs_refund, 'needs_collect', r.needs_collect, 'needs_reship', r.needs_reship,
    'decided_role', r.decided_role, 'done_at', r.done_at,
    'amount', public.myr_line_amount(i.unit_price, r.qty), 'refund_amount', r.refund_amount,
    'courier', i.courier,
    'pickup', jsonb_build_object('state', public.myr_claim_pickup_state(r, i), 'route', public.myr_claim_pickup_route(r, i), 'code', r.pickup_code, 'at', r.pickup_at,
                                 'failed_at', r.pickup_failed_at, 'tracking_no', r.pickup_tracking_no, 'tracking_at', r.pickup_tracking_at),
    'refund_fail', jsonb_build_object('failed', public.myr_claim_refund_failed(r), 'count', r.refund_fail_count, 'at', r.refund_failed_at, 'reason', r.refund_fail_reason))
    from (select public.myr_admin_claim_phase(r, i) as phase) x
$$;
revoke all on function public.myr_admin_claim_row(public.myr_refund_requests, public.myr_order_items, timestamptz) from public, anon, authenticated;

-- ── 8. 목록 · 상세 · 숫자 ────────────────────────────────

-- 목록 — 진행 중 요청만 상태를 따지고(열린 요청 인덱스) · 완료는 최근 완료부터 200건(완료 인덱스) · 승인 전 · 반려는 고객 문의(0140)
--   정렬: 진행 중은 오래 기다린 것(승인 시각)부터 · 완료는 최근 것부터 · 전체는 진행 중 먼저
create or replace function public.myr_app_admin_claim_list(p_tab text default 'exchanges', p_q text default null, p_now timestamptz default now())
returns jsonb
language plpgsql
stable
security definer set search_path = public
as $$
declare
  v_tab  text := lower(btrim(coalesce(p_tab, 'exchanges')));
  v_q    text := nullif(btrim(coalesce(p_q, '')), '');
  v_out  jsonb;
begin
  if v_tab not in ('exchanges', 'refunds', 'collect', 'done', 'all') then return jsonb_build_object('ok', false, 'code', 'BAD_TAB'); end if;
  with p as materialized (
         select r as k, i as l, x.phase, public.myr_admin_claim_tabs(x.phase, r.needs_refund) as tabs, r.needs_refund as refunds, r.decided_at as at
           from public.myr_refund_requests r join public.myr_order_items i on i.id = r.order_item_id
           cross join lateral (select public.myr_admin_claim_phase(r, i) as phase) x
          where public.myr_claim_in_progress(r)),
       d as (select count(*) as n from public.myr_refund_requests r where public.myr_claim_done(r)),
       dn as (
         select r as k, i as l, r.done_at as at
           from public.myr_refund_requests r join public.myr_order_items i on i.id = r.order_item_id
          where v_tab in ('done', 'all') and public.myr_claim_done(r) and public.myr_admin_claim_hit(r, v_q)
          order by r.done_at desc nulls last limit 200),
       -- 보여 줄 200줄을 먼저 고르고(진행 중은 승인 오래된 순 → 완료는 최근 순) 그 줄만 응답 모양으로 만든다
       pick as (
         select z.k, z.l, z.grp, z.at
           from (select p.k, p.l, 0 as grp, p.at from p where v_tab = any (p.tabs) and public.myr_admin_claim_hit(p.k, v_q)
                 union all
                 select dn.k, dn.l, 1, dn.at from dn) z
          order by z.grp, case when z.grp = 0 then z.at end asc nulls last, case when z.grp = 1 then z.at end desc nulls last
          limit 200)
  select jsonb_build_object(
           'ok', true,
           'tabs', jsonb_build_object(
             'exchanges', (select count(*) from p where 'exchanges' = any (p.tabs)),
             'refunds', (select count(*) from p where 'refunds' = any (p.tabs)),
             'collect', (select count(*) from p where 'collect' = any (p.tabs)),
             'done', (select n from d),
             'all', (select count(*) from p where 'all' = any (p.tabs)) + (select n from d)),
           'collect', (select count(*) from p where p.phase = 'collect'),
           'collect_refund', (select count(*) from p where p.phase = 'collect' and p.refunds),
           -- 그중 재발송(환불이 나가지 않는 회수) — 화면이 뺄셈으로 만들지 않게 서버가 같이 센다
           'collect_reship', (select count(*) from p where p.phase = 'collect' and not p.refunds),
           'rows', coalesce((select jsonb_agg(public.myr_admin_claim_row(pick.k, pick.l, p_now)
                                              order by pick.grp, case when pick.grp = 0 then pick.at end asc nulls last, case when pick.grp = 1 then pick.at end desc nulls last)
                               from pick), '[]'::jsonb))
    into v_out;
  return v_out;
end;
$$;
revoke all on function public.myr_app_admin_claim_list(text, text, timestamptz) from public, anon, authenticated;
grant execute on function public.myr_app_admin_claim_list(text, text, timestamptz) to service_role;

-- 상세 — 줄(상태 · 탭) · 요청 응답(주문 · 배송 · 선택지 · 회수 · 환불) · 메시지 한도 · 운영 기록(오래된 것부터)
create or replace function public.myr_app_admin_claim(p_code text, p_now timestamptz default now())
returns jsonb
language plpgsql
stable
security definer set search_path = public
as $$
declare
  r public.myr_refund_requests%rowtype;
  i public.myr_order_items%rowtype;
begin
  select * into r from public.myr_refund_requests where code = lower(btrim(coalesce(p_code, '')));
  if not found then return jsonb_build_object('ok', false, 'code', 'NOT_FOUND'); end if;
  select * into i from public.myr_order_items where id = r.order_item_id;
  return jsonb_build_object(
    'ok', true,
    'row', public.myr_admin_claim_row(r, i, p_now),
    'request', public.myr_refund_request_json(r),
    'message_max', public.myr_claim_message_max(),
    -- [회수 완료] 버튼 — ready · no_tracking([운송장 없이 회수 완료]) · null(회수 완료 RPC 거절과 같은 함수)
    'collect_mode', public.myr_claim_collect_mode(r, i, p_now),
    -- 승인 창 — 처리 방법마다 승인하면 일어나는 일(승인 응답 next 와 같은 함수) · 승인 전 요청만
    'option_next', case when public.myr_claim_waiting(r)
                        then coalesce((select jsonb_object_agg(o, public.myr_claim_approve_next(r, i, o)) from unnest(public.myr_refund_request_options(r.kind, r.reason)) o), '{}'::jsonb)
                        else '{}'::jsonb end,
    'log', coalesce((select jsonb_agg(jsonb_build_object('at', a.created_at, 'action', a.action, 'detail', a.detail) order by a.created_at, a.id)
                       from public.myr_admin_actions a where a.target_kind = 'claim' and a.target_id = r.id), '[]'::jsonb));
end;
$$;
revoke all on function public.myr_app_admin_claim(text, timestamptz) from public, anon, authenticated;
grant execute on function public.myr_app_admin_claim(text, timestamptz) to service_role;

-- 0140 정의 + 교환 · 환불 운영 할 일(진행 중 요청만 · 열린 요청 인덱스): 회수 확인 필요 · 그중 환불 · 회수 신청 실패 · 환불 실패
-- 배지(2026-12-29) — 화면 두 곳(메뉴 · CS 하위 화면)이 따로 더하지 않게 서버가 합계 · 빨강을 같이 준다:
--   claims_todo = 회수 확인 필요 + 회수 신청 실패 + 환불 실패(교환 · 환불 하위 화면) · inquiries_todo = 답변 대기 문의 + 승인 전 요청(고객 문의 하위 화면)
--   todo = 둘의 합(메뉴 CS 배지) · urgent = 기한 지남 · 회수 신청 실패 · 환불 실패가 하나라도 있으면(메뉴 배지 빨강)
create or replace function public.myr_app_admin_cs_counts(p_now timestamptz default now())
returns jsonb
language sql
stable
security definer set search_path = public
as $$
  select jsonb_build_object(
    'answer_hours', public.myr_answer_hours(),
    'inquiry_waiting', q.n, 'claim_waiting', r.n, 'late', q.late + r.late,
    'claim_collect', c.collect, 'claim_collect_refund', c.collect_refund, 'claim_collect_reship', c.collect_reship, 'pickup_failed', c.pickup_failed, 'refund_failed', c.refund_failed,
    'claims_todo', t.claims, 'inquiries_todo', t.inquiries, 'todo', t.claims + t.inquiries,
    'urgent', (q.late + r.late + c.pickup_failed + c.refund_failed) > 0)
    from (select count(*) as n, count(*) filter (where public.myr_cs_overdue(x, p_now)) as late
            from public.myr_cs_conversations x where public.myr_cs_waiting(x)) q
   cross join (select count(*) as n, count(*) filter (where public.myr_claim_overdue(r, p_now)) as late
                 from public.myr_refund_requests r where public.myr_claim_waiting(r)) r
   cross join (select count(*) filter (where z.phase = 'collect') as collect,
                      count(*) filter (where z.phase = 'collect' and z.refunds) as collect_refund,
                      count(*) filter (where z.phase = 'collect' and not z.refunds) as collect_reship,
                      count(*) filter (where z.phase = 'pickup_failed') as pickup_failed,
                      count(*) filter (where z.phase = 'refund_failed') as refund_failed
                 from (select public.myr_admin_claim_phase(r2, i) as phase, r2.needs_refund as refunds
                         from public.myr_refund_requests r2 join public.myr_order_items i on i.id = r2.order_item_id
                        where public.myr_claim_in_progress(r2)) z) c
   cross join lateral (select c.collect + c.pickup_failed + c.refund_failed as claims, q.n + r.n as inquiries) t
$$;
revoke all on function public.myr_app_admin_cs_counts(timestamptz) from public, anon, authenticated;
grant execute on function public.myr_app_admin_cs_counts(timestamptz) to service_role;
