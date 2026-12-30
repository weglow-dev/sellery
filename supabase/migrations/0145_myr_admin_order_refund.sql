-- ============================================================
-- 0145 · MYR 운영 콘솔 예외 환불(docs/myr-admin-plan.md §4 · screens §6-2 · 작업 순서 7d)
--
--   주문 상세 [예외 환불] — 교환 · 환불 요청 없이 운영이 그 주문의 남은 줄 전부를 바로 환불한다(인플루언서 미응답 · 정지 · 물류 사고 등 흐름이 막혔을 때만).
--   돈은 기존 환불 한 곳(refundItems → myr_app_refund_precheck · myr_app_refund_record · actor admin · 줄 비움 = 남은 줄 전부)이 움직인다 — 이 파일은 허용 · 기록만.
--   정해 둔 것(2026-12-30):
--     - 결제 완료 · 배송 중 · 배송 완료 주문(myr_order_status_open)에 남은 수량이 있을 때만. 줄 · 수량은 고르지 않는다(시안 창에는 사유만 있다).
--     - 진행 중인 교환 · 환불 요청(처리 대기 · 진행 중)이 있으면 막는다 — 운영은 교환 · 환불 화면에서 대행 승인 · 반려로 처리한다.
--       (그대로 환불하면 요청 흐름이 다시 환불하다 실패하고 이벗 회수 · 교환 재발송이 계속된다)
--     - 사유 필수 · 200자(myr_refund_reason_max — 환불 기록이 자르는 길이와 같은 함수 · refundItems 는 REASON_MAX) · 사유는 DB · 토스 · 고객 · 크리에이터 환불 메일에 그대로.
--     - 운영 처리 기록 exception_refund(금액 · 사유 · 운영자) — 처리 이력에서는 같은 토스 취소 줄을 빼고 이 줄 하나로.
--     - 이벗에 이미 발주된 줄(배송 준비 중)은 환불해도 이벗 주문이 취소되지 않는다 — 이벗에 주문 취소 API 가 없다(바인허브도 관리자 환불 때 이벗을 부르지 않는다 ·
--       쓰는 API 는 ordercreatem · orderstatus · exprtakeback · exprtbcancel · exprtbstatus · 재고뿐). 그래서 막지 않고 알린다:
--       그런 줄 수(myr_order_ebut_waiting)를 상세 · 확인 응답에 싣고(창 안내 · 성공 알림 "이벗 관리자에서 취소") 운영 처리 기록에도 남긴다. 이미 배송 중인 줄은 세지 않는다(송장이 화면에 보인다).
--
--   myr_refund_reason_max()                    환불 사유 한도(200) — 환불 기록(myr_app_refund_record)이 자르는 길이 · 예외 환불 사유 거절이 같은 값 · 화면 REASON_MAX(입력 형식 거울)
--   myr_app_refund_record                      0120 정의 → 사유를 자르는 200을 위 함수로(결과 같음 · 그 밖은 한 글자도 바꾸지 않았다)
--   myr_line_preparing(o, i)                   배송 준비 중인 줄(배송준비중 + 배송 일을 할 줄) — 0138 myr_ebut_fail_line_open 의 식을 이름 붙여 옮김(결과 같음)
--   myr_ebut_fail_line_open                    0138 정의 → 위 함수로
--   myr_order_ebut_waiting(o)                  이벗에 발주됐고 아직 안 나간 줄 수(myr_line_ebut + myr_line_preparing)
--   myr_admin_order_refund_state(o)            예외 환불 상태 — ok(할 수 있다) · claim(진행 중인 교환 · 환불 요청이 있어 잠김) · null(대상 아님: 입금 대기 · 취소 · 환불 끝)
--                                              버튼(상세 응답 refund.state)과 RPC 허용(refund_check)이 이 함수 하나. 목록 줄의 can 에는 넣지 않는다 —
--                                              목록은 쓰지 않는 값이고 줄마다(200줄) 조회가 늘어난다(주문 5만 건 시드: can 200줄 2.5ms → 35ms)
--   myr_admin_order_open_claim(o)              그 주문의 진행 중인 요청 코드(가장 먼저 들어온 것) — 잠긴 버튼의 [요청 보기] 링크 · 거절 응답
--   myr_app_admin_order(code, now)             0138 정의 + refund(state · claim · amount · ebut_waiting — 금액은 실제 환불과 같은 precheck 의 refund_amount)
--   myr_app_admin_order_refund_check(code, reason)   환불 전 확인 — 거부 NOT_FOUND · REASON_REQUIRED · BAD_REASON(+ max) · CLAIM_OPEN(+ claim) · WRONG_STATUS · 통과 응답에 ebut_waiting(환불 직전 값)
--   myr_app_admin_order_refund_log(code, reason, amount, admin, ebut_waiting)   환불 뒤 운영 처리 기록 exception_refund(이벗 발주 줄 수는 확인 응답의 값 — 환불 뒤에는 셀 수 없다) — 거부 NOT_FOUND
--   myr_admin_order_log(o)                     0138 정의 + 운영 예외 환불(exception_refund)과 같은 토스 취소 줄(금액 · 사유)은 뺀다
--   새 RPC 는 service_role 만(anon · authenticated EXECUTE 없음). 재실행 가능.
-- ============================================================

-- ── 1. 판정 ─────────────────────────────────────────────

create or replace function public.myr_refund_reason_max()
returns integer
language sql
immutable
as $$ select 200 $$;
revoke all on function public.myr_refund_reason_max() from public, anon, authenticated;

-- 배송 준비 중인 줄 — 0138 myr_ebut_fail_line_open('sync') 의 식을 이름 붙여 옮겼다(이벗 송장 수집 실패가 남은 줄 · 이벗에 발주되고 안 나간 줄이 같이 쓴다)
create or replace function public.myr_line_preparing(o public.myr_orders, i public.myr_order_items)
returns boolean
language sql
stable
as $$
  select coalesce(public.myr_ship_status_preparing(i.ship_status), false) and public.myr_line_ship_work(o, i)
$$;
revoke all on function public.myr_line_preparing(public.myr_orders, public.myr_order_items) from public, anon, authenticated;

-- 0138 정의 → 배송 준비 중 판정을 myr_line_preparing 으로(결과 같음)
create or replace function public.myr_ebut_fail_line_open(p_kind text, o public.myr_orders, i public.myr_order_items, p_at timestamptz)
returns boolean
language sql
stable
as $$
  select case p_kind
           when 'prepare' then public.myr_line_prepare_due(o, i)
           when 'sync'    then public.myr_line_preparing(o, i)
                               and not public.myr_line_ebut_checked_since(i, p_at)
           else false
         end
$$;
revoke all on function public.myr_ebut_fail_line_open(text, public.myr_orders, public.myr_order_items, timestamptz) from public, anon, authenticated;

-- 이벗에 발주됐고 아직 안 나간 줄 수 — 예외 환불해도 이벗 주문은 그대로라 운영이 이벗 관리자에서 따로 취소해야 한다(창 안내 · 성공 알림 · 운영 처리 기록)
create or replace function public.myr_order_ebut_waiting(o public.myr_orders)
returns integer
language sql
stable
set search_path = public
as $$
  select count(*)::integer from public.myr_order_items i
   where i.order_id = o.id and public.myr_line_ebut(i) and public.myr_line_preparing(o, i)
$$;
revoke all on function public.myr_order_ebut_waiting(public.myr_orders) from public, anon, authenticated;

create or replace function public.myr_admin_order_refund_state(o public.myr_orders)
returns text
language sql
stable
set search_path = public
as $$
  select case when not public.myr_order_status_open(o.status) or public.myr_order_left_qty(o) < 1 then null
              when public.myr_order_claim_status(o.id) is not null then 'claim'
              else 'ok' end
$$;
revoke all on function public.myr_admin_order_refund_state(public.myr_orders) from public, anon, authenticated;

create or replace function public.myr_admin_order_open_claim(o public.myr_orders)
returns text
language sql
stable
set search_path = public
as $$
  select r.code from public.myr_refund_requests r
   where r.order_id = o.id and public.myr_claim_status_open(r.status)
   order by r.created_at, r.id
   limit 1
$$;
revoke all on function public.myr_admin_order_open_claim(public.myr_orders) from public, anon, authenticated;

-- 0120 정의 → 사유를 자르는 길이 200을 myr_refund_reason_max 로(결과 같음 — 나머지는 0120 그대로)
create or replace function public.myr_app_refund_record(p_order_id uuid, p_items jsonb, p_actor text, p_actor_id uuid, p_reason text, p_amount integer, p_raw jsonb default null, p_deduction integer default 0)
returns jsonb
language plpgsql
volatile
security definer set search_path = public
as $$
declare
  o         public.myr_orders%rowtype;
  r         record;
  v_reason  text := left(coalesce(p_reason, ''), public.myr_refund_reason_max());
  v_n       integer := 0;
  v_status  text;
  v_expected integer;
  v_check   jsonb;
begin
  if p_actor is null or p_actor not in ('customer','seller','admin','system') then return jsonb_build_object('ok', false, 'code', 'BAD_ACTOR'); end if;
  select * into o from public.myr_orders where id = p_order_id for update;
  if not found then return jsonb_build_object('ok', false, 'code', 'NOT_FOUND'); end if;
  if not public.myr_order_status_alive(o.status) then return jsonb_build_object('ok', true, 'already', true, 'order_code', o.code, 'status', o.status, 'amount', o.refund_amount); end if;
  -- 0105: 받은 금액을 precheck(같은 함수 · 같은 차감)로 다시 계산해 비교한다. 돈은 이미 나갔으니 다르면 거절하지 않고 기록한 뒤 mismatch 로 알린다
  --   (서버가 payment_events handled=false 로 운영 큐에 올린다 · 기록을 막으면 돈과 기록이 어긋난다)
  v_check := public.myr_app_refund_precheck(p_order_id, p_items, p_actor, p_actor_id, p_deduction);
  v_expected := case when (v_check ->> 'ok')::boolean then (v_check ->> 'refund_amount')::integer end;

  if public.myr_order_status_waiting_deposit(o.status) then
    update public.myr_order_items set status = 'CANCELED', refunded_at = now(), refund_reason = v_reason, refund_actor = p_actor where order_id = o.id;
    update public.myr_orders set status = 'CANCELED', refunded_at = now(), refund_reason = v_reason, refund_actor = p_actor, raw_cancel = p_raw where id = o.id;
    return jsonb_build_object('ok', true, 'already', false, 'order_code', o.code, 'status', 'CANCELED', 'amount', 0)
           || public.myr_refund_mismatch_json(p_amount, v_expected);
  end if;

  for r in select * from public.myr_refund_lines(o, p_items) loop
    if r.problem is not null then return jsonb_build_object('ok', false, 'code', 'BAD_ITEMS', 'items', jsonb_build_array(jsonb_build_object('item_id', r.item_id, 'reason', r.problem, 'left', r.remaining))); end if;
    -- 0068: 사진 경로는 이 주문·이 줄 아래(<order id>/<item id>/<uuid>.<ext>)만 — 아니면 거부(서버가 올린 경로가 아니다)
    if coalesce(array_length(r.photos, 1), 0) > 0
       and not (select bool_and(p ~ ('^' || o.id::text || '/' || r.item_id::text || '/[0-9a-f-]{36}\.(jpg|png|webp)$')) from unnest(r.photos) p) then
      return jsonb_build_object('ok', false, 'code', 'BAD_ITEMS', 'items', jsonb_build_array(jsonb_build_object('item_id', r.item_id, 'reason', 'BAD_PHOTOS', 'left', r.remaining)));
    end if;
    update public.myr_order_items x
       set refunded_qty = refunded_qty + r.qty,
           refund_amount = refund_amount + public.myr_line_amount(r.unit_price, r.qty),
           -- 0108: 줄 상태 = 이번 환불 뒤 남은 수량이 0이면 REFUNDED(myr_line_refund_status → myr_line_left)
           status = public.myr_line_refund_status(x, r.qty),
           refunded_at = now(),
           -- 0067: 줄에는 "사유 — 상세"(상세가 있을 때만) · 0068: 사진 경로
           refund_reason = case when r.note is not null then left(v_reason || ' — ' || r.note, 500) else v_reason end,
           refund_photos = coalesce(r.photos, '{}'::text[]),
           refund_actor = p_actor
     where x.id = r.item_id;
    v_n := v_n + 1;
  end loop;
  if v_n = 0 then return jsonb_build_object('ok', true, 'already', true, 'order_code', o.code, 'status', o.status, 'amount', o.refund_amount); end if;

  -- 0108: 주문 상태 = 남은 수량(myr_order_left_qty)이 0이면 REFUNDED — precheck 의 "주문이 끝나는지"(배송비 · 전액 취소)와 같은 기준
  v_status := public.myr_order_refund_status(o);
  update public.myr_orders
     set refund_amount = refund_amount + greatest(coalesce(p_amount, 0), 0), status = v_status,
         refunded_at = now(), refund_reason = v_reason, refund_actor = p_actor, raw_cancel = coalesce(p_raw, raw_cancel)
   where id = o.id;
  -- myr_order_items_sync_sold_qty(0058) 가 줄 update 마다 sold_qty 를 (qty − refunded_qty) 로 재계산했다.
  return jsonb_build_object('ok', true, 'already', false, 'order_code', o.code, 'status', v_status, 'amount', o.refund_amount + greatest(coalesce(p_amount, 0), 0))
         || public.myr_refund_mismatch_json(p_amount, v_expected);
end;
$$;
revoke all on function public.myr_app_refund_record(uuid, jsonb, text, uuid, text, integer, jsonb, integer) from public, anon, authenticated;
grant execute on function public.myr_app_refund_record(uuid, jsonb, text, uuid, text, integer, jsonb, integer) to service_role;

-- ── 2. 운영 콘솔 응답 ────────────────────────────────────

-- 0138 정의 + 운영 예외 환불(exception_refund)과 같은 토스 취소 줄은 뺀다(같은 일을 두 줄로 보이지 않게 · 금액 · 사유가 같은 취소)
create or replace function public.myr_admin_order_log(o public.myr_orders)
returns jsonb
language sql
stable
set search_path = public
as $$
  select coalesce(jsonb_agg(jsonb_build_object('at', e.at, 'by', e.by, 'action', e.action, 'detail', e.detail) order by e.at, e.ord, e.seq), '[]'::jsonb)
    from (
      -- 가상계좌 발급(입금 기한이 있는 주문)
      select o.created_at as at, 1 as ord, 0::bigint as seq, 'auto' as by, 'deposit_wait' as action, jsonb_build_object('due', o.deposit_due_at) as detail
       where o.deposit_due_at is not null
      union all
      select o.paid_at, 1, 0, 'auto', 'paid', jsonb_strip_nulls(jsonb_build_object('method', o.payment_method, 'amount', o.amount))
      union all
      select i.ebut_registered_at, 1, 0, 'auto', 'ebut_registered', jsonb_build_object('lines', count(*))
        from public.myr_order_items i where i.order_id = o.id and public.myr_line_ebut(i)
       group by i.ebut_registered_at
      union all
      -- 0138: 이벗 발주 · 송장 수집 실패(크론이 3번 다 실패한 기록마다 한 줄)
      select f.created_at, 1, f.id, 'auto', 'ebut_fail', jsonb_strip_nulls(jsonb_build_object('kind', f.kind, 'tries', f.tries, 'reason', f.reason))
        from public.myr_ebut_fails f where f.order_id = o.id
      union all
      -- 송장 — 운영이 직접 넣은 송장(운영 처리 기록 ship · fix_ship)은 그 기록이 보여 주므로 뺀다(같은 일을 두 줄로 보이지 않게)
      select min(i.shipped_at), 1, 0, 'auto', 'shipped', jsonb_build_object('courier', i.courier, 'tracking_no', i.tracking_no, 'ebut', bool_or(public.myr_line_ebut(i)))
        from public.myr_order_items i where i.order_id = o.id and i.shipped_at is not null and i.tracking_no is not null
         and not exists (select 1 from public.myr_admin_actions a where a.target_kind = 'order' and a.target_id = o.id and a.action in ('ship', 'fix_ship') and a.detail ->> 'tracking_no' = i.tracking_no)
       group by i.courier, i.tracking_no
      union all
      -- 배송 완료 — 운영이 [배송 완료]로 기록한 날(운영 처리 기록 deliver)은 그 기록이 보여 주므로 뺀다
      select i.delivered_at, 1, 0, 'auto', 'delivered', jsonb_build_object('lines', count(*))
        from public.myr_order_items i where i.order_id = o.id and i.delivered_at is not null
         and not exists (select 1 from public.myr_admin_actions a where a.target_kind = 'order' and a.target_id = o.id and a.action = 'deliver' and (a.detail ->> 'delivered_at')::timestamptz = i.delivered_at)
       group by i.delivered_at
      union all
      select r.created_at, 1, 0, 'auto', 'claim', jsonb_build_object('code', r.code, 'kind', r.kind)
        from (select distinct on (coalesce(r.batch::text, r.id::text)) r.* from public.myr_refund_requests r where r.order_id = o.id
              order by coalesce(r.batch::text, r.id::text), r.created_at) r
      union all
      -- 환불 — 토스 취소 기록(취소 한 번 = 한 줄 · 완료된 것만). 결제된 주문만(입금 기한 지나 취소된 가상계좌는 환불이 아니다)
      --   0145: 운영 예외 환불(운영 처리 기록 exception_refund)과 금액 · 사유가 같은 취소는 그 기록이 보여 주므로 뺀다
      select (c ->> 'canceledAt')::timestamptz, 1, 0, 'auto', 'refund',
             jsonb_strip_nulls(jsonb_build_object('amount', (c ->> 'cancelAmount')::numeric::integer, 'reason', nullif(btrim(coalesce(c ->> 'cancelReason', '')), '')))
        from jsonb_array_elements(case when public.myr_order_status_paid(o.status) then coalesce(public.myr_order_toss_cancels(o), '[]'::jsonb) else '[]'::jsonb end) c
       where not exists (select 1 from public.myr_admin_actions a where a.target_kind = 'order' and a.target_id = o.id and a.action = 'exception_refund'
                            and (a.detail ->> 'amount')::integer = (c ->> 'cancelAmount')::numeric::integer
                            and a.detail ->> 'reason' = btrim(coalesce(c ->> 'cancelReason', '')))
      union all
      -- 토스 취소 기록이 없는 주문(옛 주문) — 줄 칸으로 대신(나눠 한 환불은 마지막 시각 한 줄로 합쳐진다)
      select i.refunded_at, 1, 0, 'auto', 'refund', jsonb_build_object('qty', sum(i.refunded_qty), 'amount', sum(i.refund_amount))
        from public.myr_order_items i
       where i.order_id = o.id and i.refunded_at is not null and public.myr_line_has_refund(i)
         and public.myr_order_toss_cancels(o) is null
       group by i.refunded_at
      union all
      select a.created_at, 2, a.id, 'operator', a.action, a.detail
        from public.myr_admin_actions a where a.target_kind = 'order' and a.target_id = o.id
    ) e
   where e.at is not null
$$;
revoke all on function public.myr_admin_order_log(public.myr_orders) from public, anon, authenticated;

-- 0138 정의 + refund(예외 환불 — 상태 · 잠근 요청 · 바로 환불될 금액)
create or replace function public.myr_app_admin_order(p_code text, p_now timestamptz default now())
returns jsonb
language plpgsql
stable
security definer set search_path = public
as $$
declare
  o       public.myr_orders%rowtype;
  v_state text;
begin
  select * into o from public.myr_orders where code = lower(btrim(coalesce(p_code, '')));
  if not found then return jsonb_build_object('ok', false, 'code', 'NOT_FOUND'); end if;
  v_state := public.myr_admin_order_refund_state(o);
  return jsonb_build_object(
    'ok', true,
    'row', public.myr_admin_order_row(o, p_now),
    'order', jsonb_build_object('payment_method', o.payment_method, 'items_amount', o.items_amount, 'shipping_fee', o.shipping_fee,
                                'net', public.myr_order_net(o), 'refund_reason', o.refund_reason, 'memo', nullif(btrim(coalesce(o.shipping ->> 'memo', '')), '')),
    'recipient', jsonb_build_object('name', public.myr_mask_name(o.shipping ->> 'recipient'), 'phone', public.myr_mask_phone(o.shipping ->> 'phone'),
                                    'address', public.myr_mask_address(o.shipping ->> 'address1')),
    -- 줄 — 고객 화면과 같은 줄 JSON(공용 shipBoxes 가 송장 상자로 묶는다) + 운영 칸
    'lines', coalesce((select jsonb_agg(public.myr_order_item_json(i) || jsonb_build_object(
                                 'left_qty', public.myr_line_left(i), 'left_amount', public.myr_line_amount(i.unit_price, public.myr_line_left(i)),
                                 'live', public.myr_line_live(i), 'refund_amount', i.refund_amount, 'has_refund', public.myr_line_has_refund(i),
                                 'seller_id', i.seller_id, 'ebut', public.myr_line_ebut(i), 'overdue', public.myr_line_deliver_overdue(i, p_now),
                                 'in_transit', public.myr_line_in_transit(o, i))
                               order by i.created_at, i.id)
                         from public.myr_order_items i where i.order_id = o.id), '[]'::jsonb),
    'claims', coalesce((select jsonb_agg(jsonb_build_object('code', r.code, 'kind', r.kind, 'status', r.status, 'created_at', r.created_at) order by r.created_at)
                          from public.myr_refund_requests r where r.order_id = o.id), '[]'::jsonb),
    'log', public.myr_admin_order_log(o),
    -- 0138: 이벗 실패(종류 · 시각 · 이유 · 시도 수 · 아직 실패한 줄 — 없으면 null)
    'ebut_fail', public.myr_order_ebut_fail(o),
    -- 0145: 예외 환불 — 대상이 아니면 null · 잠겼으면 요청 코드 · 할 수 있으면 바로 환불될 금액(실제 환불과 같은 precheck · 줄 비움 = 남은 줄 전부) · 이벗 발주 줄 수
    'refund', case when v_state is not null then jsonb_build_object(
                'state', v_state,
                'claim', case when v_state = 'claim' then public.myr_admin_order_open_claim(o) end,
                'amount', case when v_state = 'ok' then (public.myr_app_refund_precheck(o.id, '[]'::jsonb, 'admin', null) ->> 'refund_amount')::integer end,
                -- 이벗에 발주됐고 아직 안 나간 줄 수 — 0보다 크면 창이 "이벗 관리자에서 따로 취소" 를 알린다
                'ebut_waiting', case when v_state = 'ok' then public.myr_order_ebut_waiting(o) else 0 end,
                'reason_max', public.myr_refund_reason_max()) end);
end;
$$;
revoke all on function public.myr_app_admin_order(text, timestamptz) from public, anon, authenticated;
grant execute on function public.myr_app_admin_order(text, timestamptz) to service_role;

-- ── 3. 예외 환불 RPC ─────────────────────────────────────

-- 환불 전 확인 — 허용(버튼과 같은 상태 함수) · 사유. 돈은 이 뒤 refundItems 가 움직인다(precheck 가 금액 · 줄을 다시 본다)
create or replace function public.myr_app_admin_order_refund_check(p_code text, p_reason text)
returns jsonb
language plpgsql
stable
security definer set search_path = public
as $$
declare
  o        public.myr_orders%rowtype;
  v_reason text := btrim(coalesce(p_reason, ''));
  v_state  text;
begin
  select * into o from public.myr_orders where code = lower(btrim(coalesce(p_code, '')));
  if not found then return jsonb_build_object('ok', false, 'code', 'NOT_FOUND'); end if;
  if v_reason = '' then return jsonb_build_object('ok', false, 'code', 'REASON_REQUIRED'); end if;
  if char_length(v_reason) > public.myr_refund_reason_max() then return jsonb_build_object('ok', false, 'code', 'BAD_REASON', 'max', public.myr_refund_reason_max()); end if;
  v_state := public.myr_admin_order_refund_state(o);
  if v_state = 'claim' then return jsonb_build_object('ok', false, 'code', 'CLAIM_OPEN', 'claim', public.myr_admin_order_open_claim(o)); end if;
  if v_state is distinct from 'ok' then return jsonb_build_object('ok', false, 'code', 'WRONG_STATUS', 'status', o.status); end if;
  -- ebut_waiting = 환불 직전의 이벗 발주 줄 수(환불하면 줄이 끝나 다시 셀 수 없다 — 성공 알림 · 운영 처리 기록이 이 값을 쓴다)
  return jsonb_build_object('ok', true, 'order_id', o.id, 'order_code', o.code, 'ebut_waiting', public.myr_order_ebut_waiting(o));
end;
$$;
revoke all on function public.myr_app_admin_order_refund_check(text, text) from public, anon, authenticated;
grant execute on function public.myr_app_admin_order_refund_check(text, text) to service_role;

-- 환불 뒤 운영 처리 기록 — 실제로 돌려준 금액 · 사유 · 운영자(처리 이력 "예외 환불") · 이벗 발주 줄 수(확인 응답의 값 · 있을 때만)
create or replace function public.myr_app_admin_order_refund_log(p_code text, p_reason text, p_amount integer, p_admin uuid default null, p_ebut_waiting integer default 0)
returns jsonb
language plpgsql
volatile
security definer set search_path = public
as $$
declare
  o public.myr_orders%rowtype;
begin
  select * into o from public.myr_orders where code = lower(btrim(coalesce(p_code, '')));
  if not found then return jsonb_build_object('ok', false, 'code', 'NOT_FOUND'); end if;
  perform public.myr_admin_log('order', o.id, 'exception_refund',
                               jsonb_build_object('amount', coalesce(p_amount, 0), 'reason', btrim(coalesce(p_reason, '')))
                               || case when coalesce(p_ebut_waiting, 0) > 0 then jsonb_build_object('ebut_waiting', p_ebut_waiting) else '{}'::jsonb end, p_admin);
  return jsonb_build_object('ok', true);
end;
$$;
revoke all on function public.myr_app_admin_order_refund_log(text, text, integer, uuid, integer) from public, anon, authenticated;
grant execute on function public.myr_app_admin_order_refund_log(text, text, integer, uuid, integer) to service_role;
