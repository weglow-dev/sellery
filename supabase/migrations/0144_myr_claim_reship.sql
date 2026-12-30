-- ============================================================
-- 0144 · MYR 교환 재발송(docs/myr-admin-plan.md §6 5 · 6번 · screens §8 · 작업 순서 7c)
--
--   교환(재발송 · 회수 후 재발송)의 새 제품을 이벗이 보낸다 — 바인허브 OrderStatusToPreparing 의 교환 주문(origin_id · ordGbn 2)과 같은 흐름.
--   정해 둔 것(2026-12-30):
--     - 교환 발송은 주문 줄을 새로 만들지 않고 요청에 칸을 단다 — 주문 줄의 판정(남은 수량 · 환불 · 정산 · 매출 · 판매 수량)이 그대로다.
--       이벗 줄 번호(orderNo)는 요청 id · 상품 · 옵션은 원 줄 · 수량은 요청 수량 · 받는 사람은 원 주문 배송지.
--     - 평일 11시 발주 크론이 교환할 차례인 요청을 결제 · 11시 마감과 관계없이 ordGbn 2 로 등록한다(실패하면 다음 평일 11시에 다시 — 일반 발주와 같음).
--     - 18시 송장 수집 크론이 재발송 운송장을 받아 고객에게 알리고, 택배사 배송 완료(91) 또는 발송 10일이면 교환 완료(예전: 송장이 붙으면 완료).
--     - [송장 직접 입력](운영 · 이벗이 아닌 곳에서 보냈을 때) — 이벗에 발주되기 전(발주 예정 · 발주 실패)이나 직접 입력한 송장을 고칠 때만.
--       저장하면 배송 중 · 발송 10일이면 18시 크론이 교환 완료(이벗 송장과 같은 10일).
--     - 재고 — 교환으로 나가는 수량을 판매 가능 재고에서 뺀다(이벗 재고 상품은 아직 안 나간 교환만 · 직접 재고 상품은 보낸 교환까지).
--     - 발주 시작 잠금 — 11시 크론이 대상을 고르는 순간 10분 잠근다(0142 회수 신청과 같은 방식). 크론이 이벗에 등록하는 사이 운영이 [송장 직접 입력]을 해서
--       이벗도 받고 직접 입력도 남아 새 제품이 두 번 나가는 일을 막는다 — 잠긴 동안 직접 입력은 RESHIP_BUSY · 기록(registered · fail)이 잠금을 푼다.
--
--   칸 reship_ebut_at · reship_failed_at · reship_fail_reason · reship_delivered_at   이벗 교환 발주 시각 · 마지막 발주 실패(시각 · 이유) · 새 제품 배송 완료 시각
--      reship_started_at                                                        이벗 교환 발주를 시작한 시각(10분 잠금 · 기록하면 null)
--   myr_auto_deliver_wait()                  발송 뒤 배송 완료로 보는 기간(10일) — 주문 줄(myr_line_auto_delivered)과 교환 발송이 같은 값
--   myr_line_auto_delivered                  0120 정의 → 10일을 위 함수로(결과 같음)
--   myr_refund_request_step                  0143 정의 → 재발송 단계가 끝나는 때를 송장(reshipped_at)에서 배송 완료(reship_delivered_at)로
--   myr_claim_reship_state(r)                교환 발송 상태 — due(발주 예정) · failed(발주 실패 · 다음 평일 11시에 다시) · registered(이벗 발주됨 · 송장 대기) · shipping(배송 중) · 재발송 단계가 아니면 null
--   myr_claim_reship_route(r)                교환 발송 방법 — ebut(이벗 발주) · manual(송장 직접 입력) · 아직 없으면 null(단계와 관계없이 — 완료 뒤에도 남는다)
--   myr_claim_reship_pending(r)              아직 이벗에 발주되지 않은 교환(발주 예정 · 발주 실패) — 발주 대상 · 결과 기록이 같은 판정
--                                            (교환 발송 상태는 재발송 단계 = 진행 중일 때만 값이 있어 pending · ebut_open · auto_delivered 앞에 진행 중을 따로 보지 않는다)
--   myr_claim_reship_ebut_open(r)            이벗이 보내는 중인 교환(발주됨 · 배송 중) — 송장 수집 대상 · 결과 기록
--   myr_claim_reship_typable(r)              [송장 직접 입력]을 할 수 있나 — 발주 전이거나 직접 입력한 송장을 고칠 때(버튼 · RPC 거절이 같은 함수)
--   myr_ebut_lock_wait()                     이벗 호출 잠금 시간(10분) — 회수 신청(myr_claim_pickup_busy)과 교환 발주(myr_claim_reship_busy)가 같은 값
--   myr_claim_pickup_busy                    0143 정의 → 10분을 위 함수로(결과 같음)
--   myr_claim_reship_busy(r, now)            이벗 교환 발주 중(잠금 시간 안에 시작한 발주 — 그동안 다시 고르지 않고 직접 입력도 받지 않는다)
--   myr_claim_reship_auto_delivered(r, now)  배송 중이고 발송 10일 지남(택배사 배송 완료가 안 와도 완료)
--   myr_claim_reship_unsent(r)               아직 나가지 않은 교환(승인됐고 재발송 운송장 전) — 이벗 재고에서 뺄 수량
--   myr_product_reship_qty(p)                재고에서 뺄 교환 수량 — 이벗 재고 상품은 아직 안 나간 교환(나가면 이벗 재고에서 빠진다) · 직접 재고 상품은 승인된 교환 전부
--   myr_product_left                         0139 정의 → 두 갈래 모두 교환 수량을 뺀다
--   myr_product_stock_for_left               0130 정의 → 재고 수정(남은 재고 → 처음 재고)도 교환 수량을 더한다(수정한 남은 재고가 그대로 보이게)
--   myr_prepare_next_run(now)                다음 발주 시각(평일 11시 KST — 크론 0 2 * * 1-5) — "12월 31일(수) 오전 11시 발주 예정"
--   myr_app_claim_reship_begin()             11시 교환 발주 시작 — 발주 예정 · 발주 실패 중 잠기지 않은 것을 잠그고 돌려준다(일반 발주 대상과 같은 모양 + code)
--   myr_app_claim_reship_registered(ids)     이벗이 받은 교환 — 발주 시각 · 실패 · 잠금 지움 · 응답 ids(기록한 요청 — 크론이 이벗이 받은 수와 맞춰 본다)
--   myr_app_claim_reship_fail(ids, reason)   3번 다 실패한 교환 — 실패 시각 · 이유(이벗 실패 이유와 같은 정리) · 잠금 지움
--   myr_app_claim_reship_sync_candidates()   18시 재발송 운송장을 받을 교환(이벗 발주됨 · 배송 중)
--   myr_app_claim_reship_ship(id, courier, tracking, delivered)  재발송 운송장 · 배송 완료(91 또는 10일) → 완료
--   myr_app_claim_reship_auto_deliver(now)   직접 입력한 송장 포함 배송 중 교환 중 발송 10일 지난 것 → 완료(18시 크론)
--   myr_app_admin_claim_reship(code, courier, tracking, admin)   [송장 직접 입력] — 0120 정의(스크립트)를 바꾼다 · 이벗 발주 뒤면 EBUT_REGISTERED · 발주 중이면 RESHIP_BUSY · 바로 완료하지 않는다 · 운영 기록 reship
--   myr_refund_request_json                  0143 정의 + reship(상태 · 방법 · 발주 · 실패 · 배송 완료 · 다음 발주 시각)
--   myr_admin_claim_phase / _tabs            0143 정의 + reship_failed(교환 발주 실패 — 빨강 · 교환 탭)
--   myr_admin_claim_row                      0143 정의 + reship
--   myr_app_admin_claim                      0143 정의 + reship_typable([송장 직접 입력] 버튼)
--   myr_app_admin_cs_counts                  0143 정의 + reship_failed(claims_todo · urgent 에 더한다)
--   myr_app_admin_claims(boolean)            지운다(운영 스크립트 목록 — 운영 콘솔 목록 myr_app_admin_claim_list 가 대신)
--   새 RPC 는 service_role 만(anon · authenticated EXECUTE 없음). 재실행 가능.
-- ============================================================

-- ── 1. 칸 ────────────────────────────────────────────────

alter table public.myr_refund_requests
  add column if not exists reship_ebut_at      timestamptz,
  add column if not exists reship_failed_at    timestamptz,
  add column if not exists reship_fail_reason  text,
  add column if not exists reship_delivered_at timestamptz,
  add column if not exists reship_started_at   timestamptz;
comment on column public.myr_refund_requests.reship_ebut_at is '이벗 교환 발주(ordercreatem · ordGbn 2) 등록 시각 (0144)';
comment on column public.myr_refund_requests.reship_failed_at is '이벗 교환 발주가 마지막으로 3번 다 실패한 시각 — 발주되면 지운다 · 다음 평일 11시에 다시 (0144)';
comment on column public.myr_refund_requests.reship_fail_reason is '이벗 교환 발주 실패 이유(오류 종류만 · 300자) (0144)';
comment on column public.myr_refund_requests.reship_started_at is '이벗 교환 발주를 시작한 시각(10분 잠금 — 크론이 등록하는 사이 [송장 직접 입력]으로 두 번 나가지 않게) · 결과를 기록하면 null (0144)';
comment on column public.myr_refund_requests.reship_delivered_at is '교환 새 제품 배송 완료 시각(택배사 91 · 발송 10일) — 이때 교환 완료 (0144)';

-- 재고에서 뺄 교환 수량 — 상품별(교환 요청만)
create index if not exists myr_refund_requests_reship_product_idx on public.myr_refund_requests (product_id) where needs_reship;

-- ── 2. 판정 ──────────────────────────────────────────────

-- 발송 뒤 배송 완료로 보는 기간 — 주문 줄 · 교환 발송이 같은 값
create or replace function public.myr_auto_deliver_wait()
returns interval
language sql
immutable
as $$
  select interval '10 days'
$$;
revoke all on function public.myr_auto_deliver_wait() from public, anon, authenticated;

-- 0120 정의 그대로 — 10일만 위 함수로(결과 같음)
create or replace function public.myr_line_auto_delivered(i public.myr_order_items, p_now timestamptz)
returns boolean
language sql
immutable
as $$
  select coalesce(public.myr_ship_status_shipping(i.ship_status) and i.shipped_at <= p_now - public.myr_auto_deliver_wait(), false)
$$;

-- 0143 정의 → 재발송 단계는 새 제품이 배송 완료될 때 끝난다(2026-11-26 결정 · 예전엔 송장이 붙으면 끝)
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
    when r.needs_reship and r.reship_delivered_at is null then 'reship'
    else null end
$$;

create or replace function public.myr_claim_reship_state(r public.myr_refund_requests)
returns text
language sql
immutable
as $$
  select case
    when public.myr_refund_request_step(r) is distinct from 'reship' then null
    when r.reship_tracking_no is not null then 'shipping'
    when r.reship_ebut_at is not null then 'registered'
    when r.reship_failed_at is not null then 'failed'
    else 'due' end
$$;
revoke all on function public.myr_claim_reship_state(public.myr_refund_requests) from public, anon, authenticated;
grant execute on function public.myr_claim_reship_state(public.myr_refund_requests) to service_role;

create or replace function public.myr_claim_reship_route(r public.myr_refund_requests)
returns text
language sql
immutable
as $$
  select case when r.reship_ebut_at is not null then 'ebut'
              when r.reship_tracking_no is not null then 'manual' end
$$;
revoke all on function public.myr_claim_reship_route(public.myr_refund_requests) from public, anon, authenticated;

create or replace function public.myr_claim_reship_pending(r public.myr_refund_requests)
returns boolean
language sql
immutable
as $$
  select coalesce(public.myr_claim_reship_state(r) in ('due', 'failed'), false)
$$;
revoke all on function public.myr_claim_reship_pending(public.myr_refund_requests) from public, anon, authenticated;

create or replace function public.myr_claim_reship_ebut_open(r public.myr_refund_requests)
returns boolean
language sql
immutable
as $$
  select coalesce(public.myr_claim_reship_route(r) = 'ebut' and public.myr_claim_reship_state(r) in ('registered', 'shipping'), false)
$$;
revoke all on function public.myr_claim_reship_ebut_open(public.myr_refund_requests) from public, anon, authenticated;


-- 이벗 호출 잠금 시간 — 신청 · 발주를 시작한 뒤 이 시간 안에는 다시 시작하지 않는다(크론이 이벗에 보내고 결과를 기록하기까지)
create or replace function public.myr_ebut_lock_wait()
returns interval
language sql
immutable
as $$ select interval '10 minutes' $$;
revoke all on function public.myr_ebut_lock_wait() from public, anon, authenticated;

-- 0143 정의 → 10분을 myr_ebut_lock_wait 로(결과 같음)
create or replace function public.myr_claim_pickup_busy(r public.myr_refund_requests, p_now timestamptz)
returns boolean
language sql
immutable
as $$
  select coalesce(r.pickup_started_at >= p_now - public.myr_ebut_lock_wait(), false)
$$;

-- 이벗 교환 발주 중 — 잠금 시간 안에 시작한 발주(회수 신청 잠금과 같은 시간)
create or replace function public.myr_claim_reship_busy(r public.myr_refund_requests, p_now timestamptz)
returns boolean
language sql
immutable
as $$
  select coalesce(r.reship_started_at >= p_now - public.myr_ebut_lock_wait(), false)
$$;
revoke all on function public.myr_claim_reship_busy(public.myr_refund_requests, timestamptz) from public, anon, authenticated;
grant execute on function public.myr_claim_reship_busy(public.myr_refund_requests, timestamptz) to service_role;

-- [송장 직접 입력] — 이벗에 발주되기 전(발주 예정 · 발주 실패 — 이벗 예약을 취소하고 직접 보낸다) · 직접 입력한 송장 고치기(배송 중 · manual)
create or replace function public.myr_claim_reship_typable(r public.myr_refund_requests)
returns boolean
language sql
immutable
as $$
  select public.myr_claim_reship_pending(r)
      or coalesce(public.myr_claim_reship_state(r) = 'shipping' and public.myr_claim_reship_route(r) = 'manual', false)
$$;
revoke all on function public.myr_claim_reship_typable(public.myr_refund_requests) from public, anon, authenticated;

create or replace function public.myr_claim_reship_auto_delivered(r public.myr_refund_requests, p_now timestamptz)
returns boolean
language sql
immutable
as $$
  select coalesce(public.myr_claim_reship_state(r) = 'shipping' and r.reshipped_at <= p_now - public.myr_auto_deliver_wait(), false)
$$;
revoke all on function public.myr_claim_reship_auto_delivered(public.myr_refund_requests, timestamptz) from public, anon, authenticated;

-- 아직 나가지 않은 교환 — 승인됐고(진행 중 · 재발송) 재발송 운송장 전(회수 단계 포함 — 회수가 끝나면 나간다)
create or replace function public.myr_claim_reship_unsent(r public.myr_refund_requests)
returns boolean
language sql
immutable
as $$
  select public.myr_claim_in_progress(r) and r.needs_reship and r.reship_tracking_no is null
$$;
revoke all on function public.myr_claim_reship_unsent(public.myr_refund_requests) from public, anon, authenticated;

-- 재고에서 뺄 교환 수량 — needs_reship 은 승인 때만 켜진다(반려 · 처리 대기는 false)
create or replace function public.myr_product_reship_qty(p public.myr_products)
returns integer
language sql
stable
set search_path = public
as $$
  select coalesce(sum(r.qty), 0)::integer
    from public.myr_refund_requests r
   where r.product_id = p.id and r.needs_reship
     and (public.myr_product_ebut_code(p) is null or public.myr_claim_reship_unsent(r))
$$;
revoke all on function public.myr_product_reship_qty(public.myr_products) from public, anon, authenticated;

-- 0139 정의 → 두 갈래 모두 교환 수량을 뺀다
create or replace function public.myr_product_left(p public.myr_products)
returns integer
language sql
stable
set search_path = public
as $$
  select case when public.myr_product_ebut_code(p) is null
              then greatest(coalesce(p.stock, 0) - coalesce(p.sold_qty, 0) - public.myr_product_reship_qty(p), 0)
              else greatest(coalesce(public.myr_product_ebut_qty(p), 0) - public.myr_product_unshipped_qty(p) - public.myr_product_reship_qty(p), 0)
         end
$$;

-- 0130 정의 → 운영이 넣은 남은 재고가 그대로 보이게 교환 수량도 더한다(myr_product_left 의 직접 재고 갈래와 짝)
create or replace function public.myr_product_stock_for_left(p public.myr_products, p_left integer)
returns integer
language sql
stable
set search_path = public
as $$
  select coalesce(p.sold_qty, 0) + public.myr_product_reship_qty(p) + p_left
$$;

-- 다음 발주 시각 — 지금 뒤의 첫 평일 오전 11시(KST · 발주 크론 0 2 * * 1-5 · 공휴일도 돈다)
create or replace function public.myr_prepare_next_run(p_now timestamptz)
returns timestamptz
language sql
immutable
as $$
  select min(t.at)
    from generate_series(0, 7) k
   cross join lateral (select public.myr_prepare_cutoff(p_now + make_interval(days => k)) as at) t
   where extract(isodow from t.at at time zone 'Asia/Seoul') < 6 and t.at > p_now
$$;
revoke all on function public.myr_prepare_next_run(timestamptz) from public, anon, authenticated;
grant execute on function public.myr_prepare_next_run(timestamptz) to service_role;

-- ── 3. 11시 교환 발주 ────────────────────────────────────

-- 11시 교환 발주 시작 — 고르는 순간 잠근다(update … returning — 같은 줄을 잡은 [송장 직접 입력]과 차례로 돈다).
--   일반 발주 대상(myr_app_admin_prepare_candidates)과 같은 모양 — item_id 자리에 요청 id(이벗 orderNo) · ordered_at = 교환이 정해진 때(회수 완료 · 승인) · paid_at 없음(결제 없는 교환 — 바인허브와 같음)
drop function if exists public.myr_app_claim_reship_candidates();
create or replace function public.myr_app_claim_reship_begin()
returns jsonb
language sql
volatile
security definer set search_path = public
as $$
  with s as (
    update public.myr_refund_requests r set reship_started_at = now()
     where public.myr_claim_reship_pending(r) and not public.myr_claim_reship_busy(r, now())
    returning r.*)
  select coalesce(jsonb_agg(jsonb_build_object(
           'item_id', r.id, 'code', r.code, 'order_id', o.id, 'order_code', o.code,
           'ordered_at', coalesce(r.collected_at, r.decided_at), 'paid_at', null,
           'goods_code', p.code, 'goods_name', i.product_name, 'goods_option', coalesce(i.option_name, ''),
           'qty', r.qty, 'seller_id', r.seller_id, 'shipping', o.shipping
         ) order by coalesce(r.collected_at, r.decided_at), r.id), '[]'::jsonb)
    from s r
    join public.myr_order_items i on i.id = r.order_item_id
    join public.myr_orders o on o.id = r.order_id
    join public.myr_products p on p.id = r.product_id
$$;
revoke all on function public.myr_app_claim_reship_begin() from public, anon, authenticated;
grant execute on function public.myr_app_claim_reship_begin() to service_role;

create or replace function public.myr_app_claim_reship_registered(p_ids uuid[])
returns jsonb
language plpgsql
volatile
security definer set search_path = public
as $$
declare v_ids uuid[];
begin
  with u as (
    update public.myr_refund_requests r
       set reship_ebut_at = now(), reship_failed_at = null, reship_fail_reason = null, reship_started_at = null
     where r.id = any (coalesce(p_ids, '{}')) and public.myr_claim_reship_pending(r)
    returning r.id)
  select coalesce(array_agg(u.id order by u.id), '{}') into v_ids from u;
  return jsonb_build_object('ok', true, 'count', cardinality(v_ids), 'ids', to_jsonb(v_ids));
end;
$$;
revoke all on function public.myr_app_claim_reship_registered(uuid[]) from public, anon, authenticated;
grant execute on function public.myr_app_claim_reship_registered(uuid[]) to service_role;

create or replace function public.myr_app_claim_reship_fail(p_ids uuid[], p_reason text)
returns jsonb
language plpgsql
volatile
security definer set search_path = public
as $$
declare v_n integer;
begin
  update public.myr_refund_requests r
     set reship_failed_at = now(), reship_fail_reason = public.myr_ebut_fail_reason(p_reason), reship_started_at = null
   where r.id = any (coalesce(p_ids, '{}')) and public.myr_claim_reship_pending(r);
  get diagnostics v_n = row_count;
  return jsonb_build_object('ok', true, 'count', v_n);
end;
$$;
revoke all on function public.myr_app_claim_reship_fail(uuid[], text) from public, anon, authenticated;
grant execute on function public.myr_app_claim_reship_fail(uuid[], text) to service_role;

-- ── 4. 18시 재발송 운송장 · 배송 완료 ─────────────────────

-- 일반 송장 수집 대상과 같은 모양 — item_id 자리에 요청 id(이벗 orderCodeNo)
create or replace function public.myr_app_claim_reship_sync_candidates()
returns jsonb
language sql
stable
security definer set search_path = public
as $$
  select coalesce(jsonb_agg(jsonb_build_object('item_id', r.id, 'code', r.code, 'order_id', r.order_id, 'tracking_no', r.reship_tracking_no, 'shipped_at', r.reshipped_at)
                            order by r.order_id, r.id), '[]'::jsonb)
    from public.myr_refund_requests r
   where public.myr_claim_reship_ebut_open(r)
$$;
revoke all on function public.myr_app_claim_reship_sync_candidates() from public, anon, authenticated;
grant execute on function public.myr_app_claim_reship_sync_candidates() to service_role;

-- 재발송 운송장 기록 · 배송 완료(택배사 91 = p_delivered 또는 발송 10일 — 주문 줄 myr_app_admin_ship_line 과 같은 기준) → 완료
--   응답 newly_shipped = 새 송장(고객 메일) · delivered · request
create or replace function public.myr_app_claim_reship_ship(p_id uuid, p_courier text, p_tracking_no text, p_delivered boolean default false)
returns jsonb
language plpgsql
volatile
security definer set search_path = public
as $$
declare
  r           public.myr_refund_requests%rowtype;
  v_courier   text := nullif(btrim(coalesce(p_courier, '')), '');
  v_tracking  text := public.myr_tracking_no(p_tracking_no);
  v_new       boolean;
  v_delivered boolean;
begin
  if v_courier is not null and not public.myr_courier_ok(v_courier) then return jsonb_build_object('ok', false, 'code', 'BAD_COURIER'); end if;
  if not public.myr_tracking_ok(v_tracking) then return jsonb_build_object('ok', false, 'code', 'BAD_TRACKING'); end if;
  select * into r from public.myr_refund_requests where id = p_id for update;
  if not found then return jsonb_build_object('ok', false, 'code', 'NOT_FOUND'); end if;
  if not public.myr_claim_reship_ebut_open(r) then return jsonb_build_object('ok', false, 'code', 'WRONG_STATUS', 'status', r.status); end if;
  v_new := r.reship_tracking_no is distinct from v_tracking;
  update public.myr_refund_requests
     set reship_courier = coalesce(v_courier, reship_courier), reship_tracking_no = v_tracking, reshipped_at = coalesce(reshipped_at, now())
   where id = r.id
   returning * into r;
  v_delivered := coalesce(p_delivered, false) or public.myr_claim_reship_auto_delivered(r, now());
  if v_delivered then
    update public.myr_refund_requests set reship_delivered_at = coalesce(reship_delivered_at, now()) where id = r.id;
    perform public.myr_refund_request_finish(r.id);
  end if;
  select * into r from public.myr_refund_requests where id = r.id;
  return jsonb_build_object('ok', true, 'newly_shipped', v_new, 'delivered', v_delivered, 'code', r.code, 'request', public.myr_refund_request_json(r));
end;
$$;
revoke all on function public.myr_app_claim_reship_ship(uuid, text, text, boolean) from public, anon, authenticated;
grant execute on function public.myr_app_claim_reship_ship(uuid, text, text, boolean) to service_role;

-- 발송 10일 지난 교환 → 완료 — 직접 입력한 송장(이벗이 배송 완료를 알려 주지 않는다) · 이벗 송장 조회가 실패한 날도
create or replace function public.myr_app_claim_reship_auto_deliver(p_now timestamptz default now())
returns jsonb
language plpgsql
volatile
security definer set search_path = public
as $$
declare v_ids uuid[]; v_id uuid;
begin
  with u as (
    update public.myr_refund_requests r set reship_delivered_at = p_now
     where public.myr_claim_reship_auto_delivered(r, p_now)
    returning r.id)
  select coalesce(array_agg(u.id), '{}') into v_ids from u;
  foreach v_id in array v_ids loop
    perform public.myr_refund_request_finish(v_id);
  end loop;
  return jsonb_build_object('ok', true, 'count', cardinality(v_ids));
end;
$$;
revoke all on function public.myr_app_claim_reship_auto_deliver(timestamptz) from public, anon, authenticated;
grant execute on function public.myr_app_claim_reship_auto_deliver(timestamptz) to service_role;

-- ── 5. [송장 직접 입력] ──────────────────────────────────

-- 0120 정의(운영 스크립트 · 송장이 붙으면 바로 완료)를 바꾼다 — 버튼과 같은 함수(myr_claim_reship_typable) · 바로 완료하지 않는다(발송 10일 · 18시 크론) · 운영 기록 reship
--   거부: BAD_COURIER · BAD_TRACKING · NOT_FOUND · RESHIP_BUSY(11시 크론이 이벗에 발주하는 중 — 두 번 나가지 않게) · EBUT_REGISTERED(이벗이 이미 받아 보내는 중) · NOT_READY(재발송할 차례가 아님)
drop function if exists public.myr_app_admin_claim_reship(text, text, text);
create or replace function public.myr_app_admin_claim_reship(p_code text, p_courier text, p_tracking_no text, p_admin uuid default null)
returns jsonb
language plpgsql
volatile
security definer set search_path = public
as $$
declare
  r          public.myr_refund_requests%rowtype;
  v_courier  text := btrim(coalesce(p_courier, ''));
  v_tracking text := public.myr_tracking_no(p_tracking_no);
begin
  if not public.myr_courier_ok(v_courier) then return jsonb_build_object('ok', false, 'code', 'BAD_COURIER'); end if;
  if not public.myr_tracking_ok(v_tracking) then return jsonb_build_object('ok', false, 'code', 'BAD_TRACKING'); end if;
  select * into r from public.myr_refund_requests where code = lower(btrim(coalesce(p_code, ''))) for update;
  if not found then return jsonb_build_object('ok', false, 'code', 'NOT_FOUND'); end if;
  if r.reship_tracking_no = v_tracking and r.reship_courier = v_courier then
    return jsonb_build_object('ok', true, 'already', true, 'request', public.myr_refund_request_json(r));
  end if;
  if public.myr_claim_reship_busy(r, now()) then return jsonb_build_object('ok', false, 'code', 'RESHIP_BUSY'); end if;
  if not public.myr_claim_reship_typable(r) then
    return jsonb_build_object('ok', false, 'code', case when public.myr_claim_reship_route(r) = 'ebut' then 'EBUT_REGISTERED' else 'NOT_READY' end, 'status', r.status);
  end if;
  update public.myr_refund_requests
     set reship_courier = v_courier, reship_tracking_no = v_tracking, reshipped_at = coalesce(reshipped_at, now())
   where id = r.id
   returning * into r;
  perform public.myr_admin_log('claim', r.id, 'reship', jsonb_build_object('courier', v_courier, 'tracking_no', v_tracking), p_admin);
  return jsonb_build_object('ok', true, 'already', false, 'request', public.myr_refund_request_json(r));
end;
$$;
revoke all on function public.myr_app_admin_claim_reship(text, text, text, uuid) from public, anon, authenticated;
grant execute on function public.myr_app_admin_claim_reship(text, text, text, uuid) to service_role;

-- 운영 스크립트 목록(0078 · 0099) — 운영 콘솔 목록(myr_app_admin_claim_list)이 대신한다
drop function if exists public.myr_app_admin_claims(boolean);

-- ── 6. 요청 응답 ─────────────────────────────────────────

-- 0143 정의 + reship(나머지 그대로)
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
    -- 0144: 교환 발송 — 상태(myr_claim_reship_state · 재발송 단계가 아니면 null) · 방법(ebut · manual) · 이벗 발주 · 실패 · 배송 완료 · 다음 발주 시각(발주 전일 때만)
    'reship', jsonb_build_object('state', public.myr_claim_reship_state(r), 'route', public.myr_claim_reship_route(r), 'ebut_at', r.reship_ebut_at,
                                 'failed_at', r.reship_failed_at, 'fail_reason', r.reship_fail_reason, 'delivered_at', r.reship_delivered_at,
                                 'next_run', case when public.myr_claim_reship_pending(r) then public.myr_prepare_next_run(now()) end),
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

-- ── 7. 운영 콘솔 상태 · 탭 · 목록 · 상세 · 숫자 ───────────

-- 0143 정의 + reship_failed(교환 발주 3번 실패 — 다음 평일 11시에 다시 · 운영은 [송장 직접 입력]도 할 수 있다)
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
           when 'reship' then case when public.myr_claim_reship_state(r) = 'failed' then 'reship_failed' else 'reship' end
           else 'progress' end
  end
$$;

create or replace function public.myr_admin_claim_tabs(p_phase text, p_refunds boolean)
returns text[]
language sql
immutable
as $$
  select array_remove(array[
    case when not p_refunds and p_phase in ('pickup', 'pickup_failed', 'collect', 'reship', 'reship_failed', 'progress') then 'exchanges' end,
    case when p_refunds and p_phase in ('pickup', 'pickup_failed', 'collect', 'refund', 'refund_failed', 'progress') then 'refunds' end,
    case when p_phase = 'collect' then 'collect' end,
    case when p_phase = 'done' then 'done' end,
    case when p_phase not in ('waiting', 'rejected') then 'all' end], null)
$$;

-- 0143 정의 + reship(목록 오른쪽 "발주 예정 · 이벗 발주됨 · 배송 중")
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
    'refund_fail', jsonb_build_object('failed', public.myr_claim_refund_failed(r), 'count', r.refund_fail_count, 'at', r.refund_failed_at, 'reason', r.refund_fail_reason),
    'reship', jsonb_build_object('state', public.myr_claim_reship_state(r), 'route', public.myr_claim_reship_route(r), 'courier', r.reship_courier, 'tracking_no', r.reship_tracking_no,
                                 'next_run', case when public.myr_claim_reship_pending(r) then public.myr_prepare_next_run(p_now) end))
    from (select public.myr_admin_claim_phase(r, i) as phase) x
$$;

-- 0143 정의 + reship_typable([송장 직접 입력] 버튼 — RPC 거절과 같은 함수)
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
    -- [송장 직접 입력] 버튼(0144)
    'reship_typable', public.myr_claim_reship_typable(r),
    -- 승인 창 — 처리 방법마다 승인하면 일어나는 일(승인 응답 next 와 같은 함수) · 승인 전 요청만
    'option_next', case when public.myr_claim_waiting(r)
                        then coalesce((select jsonb_object_agg(o, public.myr_claim_approve_next(r, i, o)) from unnest(public.myr_refund_request_options(r.kind, r.reason)) o), '{}'::jsonb)
                        else '{}'::jsonb end,
    'log', coalesce((select jsonb_agg(jsonb_build_object('at', a.created_at, 'action', a.action, 'detail', a.detail) order by a.created_at, a.id)
                       from public.myr_admin_actions a where a.target_kind = 'claim' and a.target_id = r.id), '[]'::jsonb));
end;
$$;

-- 0143 정의 + 교환 발주 실패(reship_failed) — claims_todo · urgent 에 더한다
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
    'reship_failed', c.reship_failed,
    'claims_todo', t.claims, 'inquiries_todo', t.inquiries, 'todo', t.claims + t.inquiries,
    'urgent', (q.late + r.late + c.pickup_failed + c.refund_failed + c.reship_failed) > 0)
    from (select count(*) as n, count(*) filter (where public.myr_cs_overdue(x, p_now)) as late
            from public.myr_cs_conversations x where public.myr_cs_waiting(x)) q
   cross join (select count(*) as n, count(*) filter (where public.myr_claim_overdue(r, p_now)) as late
                 from public.myr_refund_requests r where public.myr_claim_waiting(r)) r
   cross join (select count(*) filter (where z.phase = 'collect') as collect,
                      count(*) filter (where z.phase = 'collect' and z.refunds) as collect_refund,
                      count(*) filter (where z.phase = 'collect' and not z.refunds) as collect_reship,
                      count(*) filter (where z.phase = 'pickup_failed') as pickup_failed,
                      count(*) filter (where z.phase = 'refund_failed') as refund_failed,
                      count(*) filter (where z.phase = 'reship_failed') as reship_failed
                 from (select public.myr_admin_claim_phase(r2, i) as phase, r2.needs_refund as refunds
                         from public.myr_refund_requests r2 join public.myr_order_items i on i.id = r2.order_item_id
                        where public.myr_claim_in_progress(r2)) z) c
   cross join lateral (select c.collect + c.pickup_failed + c.refund_failed + c.reship_failed as claims, q.n + r.n as inquiries) t
$$;
