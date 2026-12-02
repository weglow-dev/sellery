-- ============================================================
-- 0134 · MYR 운영 콘솔 주문 쓰기 — 송장 입력 · 정정 · 배송 완료(docs/myr-admin-plan.md §4 · screens §6-2 · 작업 순서 4-1b)
--
--   운영 콘솔 주문 상세의 [송장 입력] · [송장 정정] · [배송 완료]를 RPC 로 연결한다. 운영 스크립트 myr-ops.mjs orders · ship · ship-csv · deliver · undelivered 와
--   샵 운영 API /api/ops/ship · /api/ops/deliver 를 대신한다(이 PR 에서 지운다).
--   버튼 표시(0133 console.can)와 RPC 허용이 같은 함수 하나(myr_admin_order_can)를 쓴다 — 화면에 보이는 버튼만 서버가 받는다.
--
--   myr_line_in_transit(o, i)           배송 중인 대상 줄(대상 줄 myr_line_ship_work + 배송중) — 버튼(can.fix_ship · deliver) · 가장 이른/늦은 발송 · 배송 완료 RPC 가 같이 쓴다
--   myr_order_has_box(o, courier, tracking)  그 택배사 · 송장을 단 대상 줄이 있다(상자 하나) — 송장 RPC 의 방식 추정 · 같은 송장 다시(already)
--   myr_admin_order_can(o)               0133 정의 → fix_ship · deliver 는 myr_line_in_transit(반환 모양 · 값 그대로)
--   myr_app_admin_order(code, now)       0133 정의 + 줄마다 in_transit(myr_line_in_transit) — 정정 창은 배송 중 상자만 보여 준다
--   myr_deliver_date_ok(o, at, now)      배송 완료일 — 오늘 이전 · 발송일(배송 중 줄의 가장 이른 발송) 이후 · 둘 다 한국 날짜로 비교(2026-12-02 결정 · 그전에는 결제일 이후).
--                                        발송 시각이 없는 옛 줄만 있으면 결제일 이후. 기록 시각은 고른 날 정오와 마지막 발송 시각 중 늦은 것(같은 날 오후 발송) · 지금을 넘지 않는다(오늘을 오전에)
--   myr_order_first_shipped_at(o)        배송 중 줄의 가장 이른 발송 시각 — 배송 완료일 판정 · 거절 응답(shipped_at)이 같이 쓴다
--   myr_app_admin_ship(code, courier, tracking, admin, mode, from)   0120 정의 → 입력(ship · 안 보낸 줄만) · 정정(fix · 고른 상자 from 의 줄만)을 나눈다 · 허용 = myr_admin_order_can(ship · fix_ship)
--                                        · 운영 처리 기록(0132) ship · fix_ship(이전 송장) · 응답 송장 = 넣은 송장(배송 시작 메일)
--                                        이벗에 발주된 줄(배송 준비 중)에도 넣을 수 있다 — 18시 이벗 송장 수집이 이벗 송장으로 바꿀 수 있다(창 안내 · 2026-12-02 결정)
--                                        거부: BAD_MODE · BAD_COURIER · BAD_TRACKING · NOT_FOUND · WRONG_STATUS(그 버튼이 없는 주문 · 그전에는 배송 완료 주문도 정정됐다) · STALE_BOX(고른 송장을 단 줄이 없다) · BOX_DELIVERED(배송 완료된 상자)
--   myr_app_admin_deliver(code, at, admin)  0120 정의 + 허용 = myr_admin_order_can(deliver) · 날짜 = myr_deliver_date_ok · 운영 처리 기록 deliver(배송일 · 줄 수)
--                                        거부: NOT_FOUND · WRONG_STATUS · NOT_SHIPPED · BAD_DATE(+ shipped_at)
--   myr_admin_order_log(o)               0133 정의 + 운영이 직접 넣은 송장 · 기록한 배송 완료는 자동 기록 줄에서 뺀다(운영 처리 기록 한 줄로)
--   myr_app_admin_ship_pending · myr_app_admin_undelivered   지운다 — 운영 스크립트 orders · undelivered 와 함께(부르는 곳 없음 · 콘솔은 0133 목록 · 숫자)
--   모두 service_role 만(anon · authenticated EXECUTE 없음). p_admin 은 기본값 null — 병합 전 운영 코드(인자 셋)도 그대로 동작한다(운영자 script 로 기록).
-- ============================================================

-- ── 1. 판정 ─────────────────────────────────────────────

create or replace function public.myr_line_in_transit(o public.myr_orders, i public.myr_order_items)
returns boolean
language sql
stable
as $$
  select public.myr_line_ship_work(o, i) and public.myr_ship_status_shipping(i.ship_status)
$$;
revoke all on function public.myr_line_in_transit(public.myr_orders, public.myr_order_items) from public, anon, authenticated;

create or replace function public.myr_order_has_box(o public.myr_orders, p_courier text, p_tracking text)
returns boolean
language sql
stable
set search_path = public
as $$
  select exists (select 1 from public.myr_order_items i
                  where i.order_id = o.id and public.myr_line_ship_work(o, i) and i.tracking_no = p_tracking and i.courier = p_courier)
$$;
revoke all on function public.myr_order_has_box(public.myr_orders, text, text) from public, anon, authenticated;

-- 0133 정의 → 배송 중인 대상 줄 = myr_line_in_transit(값 그대로)
create or replace function public.myr_admin_order_can(o public.myr_orders)
returns jsonb
language sql
stable
set search_path = public
as $$
  select jsonb_build_object(
    'ship',     public.myr_order_status_open(o.status) and (bool_or(public.myr_ship_status_unshipped(i.ship_status)) filter (where public.myr_line_ship_work(o, i))) is true,
    'fix_ship', public.myr_order_status_open(o.status) and bool_or(public.myr_line_in_transit(o, i)) is true,
    'deliver',  public.myr_order_status_open(o.status) and bool_or(public.myr_line_in_transit(o, i)) is true)
    from public.myr_order_items i
   where i.order_id = o.id
$$;
revoke all on function public.myr_admin_order_can(public.myr_orders) from public, anon, authenticated;

create or replace function public.myr_order_first_shipped_at(o public.myr_orders)
returns timestamptz
language sql
stable
set search_path = public
as $$
  select min(i.shipped_at) from public.myr_order_items i
   where i.order_id = o.id and public.myr_line_in_transit(o, i)
$$;
revoke all on function public.myr_order_first_shipped_at(public.myr_orders) from public, anon, authenticated;

create or replace function public.myr_deliver_date_ok(o public.myr_orders, p_at timestamptz, p_now timestamptz default now())
returns boolean
language sql
stable
set search_path = public
as $$
  -- 오늘 이전도 한국 날짜로 — 날짜만 고르면 그날 정오라, 시각으로 비교하면 오전에는 "오늘"이 거절됐다
  select coalesce(public.myr_kst_date(p_at) <= public.myr_kst_date(p_now)
                  and public.myr_kst_date(p_at) >= public.myr_kst_date(coalesce(public.myr_order_first_shipped_at(o), o.paid_at)), false)
$$;
revoke all on function public.myr_deliver_date_ok(public.myr_orders, timestamptz, timestamptz) from public, anon, authenticated;

-- ── 2. 쓰기 RPC ─────────────────────────────────────────

-- 0120 정의 → 입력 · 정정을 나눈다(p_mode) · 허용 can · 운영 처리 기록. 인자가 늘어 다시 만든다.
--   0120 은 주문 칸 송장(o.tracking_no)이 있으면 남은 줄과 함께 그 송장을 단 줄까지 새 송장으로 바꿨다 — 크리에이터가 나눠 보내는 주문에서
--   [송장 입력]이 이미 발송된 다른 상자의 송장을 덮어썼고, 응답 · 배송 시작 메일도 주문 칸(다른 상자) 송장이었다.
--   ship = 아직 안 보낸 줄(결제완료 · 배송준비중)만 · 주문 칸은 비었을 때만 채운다 · 응답은 넣은 송장(메일도)
--   fix  = 고른 상자(p_from — 정정 창의 배송 중 상자)의 배송 중 줄(myr_line_in_transit)만 새 송장으로. 배송 완료된 상자면 BOX_DELIVERED(받은 상품에 메일이 다시 가지 않게). 그 송장을 단 줄이 없으면(그사이 18시 이벗 수집이 바꿨다) STALE_BOX — 아무것도 바꾸지 않는다(메일 · 기록 없음).
--          주문 칸(대표 송장)은 그 상자를 가리켰거나 이제 어느 줄에도 없으면 새 송장으로 — 정정 판단에는 쓰지 않는다
--          (주문 칸 기준이면 이벗 수집 뒤 줄과 어긋나 0줄을 고치고도 성공 · 없는 송장으로 메일이 갔다 — 리뷰 재현)
--   null = 아직 안 보낸 줄이 있거나 같은 송장을 단 줄이 있으면 ship · 아니면 fix(병합 전 운영 코드 · 인자 셋 · p_from 이 없으면 주문 칸 송장)
drop function if exists public.myr_app_admin_ship(text, text, text);
drop function if exists public.myr_app_admin_ship(text, text, text, uuid);
drop function if exists public.myr_app_admin_ship(text, text, text, uuid, text);
create or replace function public.myr_app_admin_ship(p_order_code text, p_courier text, p_tracking_no text, p_admin uuid default null, p_mode text default null, p_from text default null)
returns jsonb
language plpgsql
volatile
security definer set search_path = public
as $$
declare
  o          public.myr_orders%rowtype;
  v_courier  text := btrim(coalesce(p_courier, ''));
  v_tracking text := public.myr_tracking_no(p_tracking_no);
  v_can      jsonb;
  v_mode     text := lower(btrim(coalesce(p_mode, '')));
  v_old      text;
  v_old_c    text;
begin
  if v_mode not in ('', 'ship', 'fix') then return jsonb_build_object('ok', false, 'code', 'BAD_MODE'); end if;
  if not public.myr_courier_ok(v_courier) then return jsonb_build_object('ok', false, 'code', 'BAD_COURIER'); end if;
  if not public.myr_tracking_ok(v_tracking) then return jsonb_build_object('ok', false, 'code', 'BAD_TRACKING'); end if;
  select * into o from public.myr_orders where code = lower(btrim(coalesce(p_order_code, ''))) for update;
  if not found then return jsonb_build_object('ok', false, 'code', 'NOT_FOUND'); end if;
  perform 1 from public.myr_order_items where order_id = o.id for update;
  v_can := public.myr_admin_order_can(o);
  -- 방식이 없으면(병합 전 운영 코드) — 보낼 줄이 있거나 같은 송장을 단 줄이 있으면(다시 부름) 입력, 아니면 정정
  if v_mode = '' then
    v_mode := case when coalesce((v_can ->> 'ship')::boolean, false)
                     or public.myr_order_has_box(o, v_courier, v_tracking)
                   then 'ship' else 'fix' end;
  end if;

  if v_mode = 'ship' then
    -- 같은 송장으로 다시(보낼 줄이 이제 없고 그 송장을 단 줄이 있다) — already
    if not coalesce((v_can ->> 'ship')::boolean, false) then
      if public.myr_order_has_box(o, v_courier, v_tracking) then
        return jsonb_build_object('ok', true, 'already', true, 'order_id', o.id, 'order_code', o.code, 'status', o.status, 'courier', v_courier, 'tracking_no', v_tracking, 'shipped_at', o.shipped_at);
      end if;
      return jsonb_build_object('ok', false, 'code', 'WRONG_STATUS', 'status', o.status);
    end if;
    -- 아직 안 보낸 줄만 — 이미 발송된 다른 상자는 그대로
    update public.myr_order_items i
       set ship_status = 'SHIPPING', courier = v_courier, tracking_no = v_tracking, shipped_at = coalesce(i.shipped_at, now()), is_delayed = false
     where i.order_id = o.id and public.myr_line_ship_work(o, i) and public.myr_ship_status_unshipped(i.ship_status);
    -- 주문 칸(첫 상자)은 비었을 때만
    update public.myr_orders
       set courier = coalesce(courier, v_courier), tracking_no = coalesce(tracking_no, v_tracking), shipped_at = coalesce(shipped_at, now()), updated_at = now()
     where id = o.id
     returning * into o;
    perform public.myr_admin_log('order', o.id, 'ship', jsonb_build_object('courier', v_courier, 'tracking_no', v_tracking), p_admin);
    return jsonb_build_object('ok', true, 'already', false, 'order_id', o.id, 'order_code', o.code, 'status', o.status, 'courier', v_courier, 'tracking_no', v_tracking, 'shipped_at', o.shipped_at);
  end if;

  -- fix — 고른 상자(p_from)를 단 줄만 새 송장으로 · 없으면 주문 칸 송장(병합 전 운영 코드)
  if not coalesce((v_can ->> 'fix_ship')::boolean, false) then
    return jsonb_build_object('ok', false, 'code', 'WRONG_STATUS', 'status', o.status);
  end if;
  v_old := coalesce(nullif(public.myr_tracking_no(p_from), ''), o.tracking_no);
  -- 배송 중인 상자만 — 이미 배송 완료된 상자를 고치면 받은 상품에 "배송 시작" 메일이 다시 간다
  select i.courier into v_old_c from public.myr_order_items i
   where i.order_id = o.id and public.myr_line_in_transit(o, i) and i.tracking_no = v_old limit 1;
  if v_old is null or not found then
    if v_old is not null and exists (select 1 from public.myr_order_items i where i.order_id = o.id and public.myr_line_ship_work(o, i) and i.tracking_no = v_old) then
      return jsonb_build_object('ok', false, 'code', 'BOX_DELIVERED');
    end if;
    return jsonb_build_object('ok', false, 'code', 'STALE_BOX');
  end if;
  if v_old = v_tracking and v_old_c = v_courier then
    return jsonb_build_object('ok', true, 'already', true, 'order_id', o.id, 'order_code', o.code, 'status', o.status, 'courier', v_courier, 'tracking_no', v_tracking, 'shipped_at', o.shipped_at);
  end if;
  update public.myr_order_items i
     set courier = v_courier, tracking_no = v_tracking, is_delayed = false
   where i.order_id = o.id and public.myr_line_in_transit(o, i) and i.tracking_no = v_old;
  -- 주문 칸(대표 송장) — 그 상자를 가리켰거나 이제 어느 줄에도 없으면 새 송장으로
  update public.myr_orders x
     set courier = v_courier, tracking_no = v_tracking, updated_at = now()
   where x.id = o.id
     and (x.tracking_no is null or x.tracking_no = v_old
          or not exists (select 1 from public.myr_order_items i where i.order_id = x.id and i.tracking_no = x.tracking_no));
  perform public.myr_admin_log('order', o.id, 'fix_ship',
    jsonb_build_object('courier', v_courier, 'tracking_no', v_tracking, 'before_courier', v_old_c, 'before', v_old), p_admin);
  return jsonb_build_object('ok', true, 'already', false, 'order_id', o.id, 'order_code', o.code, 'status', o.status, 'courier', v_courier, 'tracking_no', v_tracking, 'shipped_at', o.shipped_at);
end;
$$;
revoke all on function public.myr_app_admin_ship(text, text, text, uuid, text, text) from public, anon, authenticated;
grant execute on function public.myr_app_admin_ship(text, text, text, uuid, text, text) to service_role;

-- 0120 정의 + 허용 can(deliver) · 날짜 myr_deliver_date_ok · 운영 처리 기록. 인자가 늘어 다시 만든다
drop function if exists public.myr_app_admin_deliver(text, timestamptz);
create or replace function public.myr_app_admin_deliver(p_order_code text, p_delivered_at timestamptz default null, p_admin uuid default null)
returns jsonb
language plpgsql
volatile
security definer set search_path = public
as $$
declare
  o     public.myr_orders%rowtype;
  v_at  timestamptz := coalesce(p_delivered_at, now());
  v_n   integer;
begin
  select * into o from public.myr_orders where code = lower(btrim(coalesce(p_order_code, ''))) for update;
  if not found then return jsonb_build_object('ok', false, 'code', 'NOT_FOUND'); end if;
  if not public.myr_order_status_open(o.status) then return jsonb_build_object('ok', false, 'code', 'WRONG_STATUS', 'status', o.status); end if;
  perform 1 from public.myr_order_items where order_id = o.id for update;
  -- 버튼과 같은 판정 — 배송 중 줄이 없으면 이미 완료(멱등) 또는 아직 발송 전
  if not coalesce((public.myr_admin_order_can(o) ->> 'deliver')::boolean, false) then
    if exists (select 1 from public.myr_order_items i where i.order_id = o.id and public.myr_ship_status_delivered(i.ship_status) and public.myr_line_ship_work(o, i)) then
      return jsonb_build_object('ok', true, 'already', true, 'order_code', o.code, 'delivered', 0);
    end if;
    return jsonb_build_object('ok', false, 'code', 'NOT_SHIPPED');
  end if;
  if not public.myr_deliver_date_ok(o, v_at) then
    return jsonb_build_object('ok', false, 'code', 'BAD_DATE', 'shipped_at', public.myr_order_first_shipped_at(o));
  end if;
  -- 날짜만 고르면 그날 정오 — 같은 날 정오 뒤에 보낸 줄이 있으면 배송 완료가 발송보다 앞서지 않게 마지막 발송 시각으로 ·
  --   오늘을 오전에 고르면 정오가 아직 안 왔으니 지금으로(미래 시각으로 기록하지 않는다)
  v_at := least(greatest(v_at, (select max(i.shipped_at) from public.myr_order_items i
                                 where i.order_id = o.id and public.myr_line_in_transit(o, i))), now());
  with u as (
    update public.myr_order_items
       set ship_status = 'DELIVERED', delivered_at = v_at, is_delayed = false
     where order_id = o.id and public.myr_line_in_transit(o, myr_order_items)
    returning 1)
  select count(*) into v_n from u;
  update public.myr_orders
     set delivered_at = case when public.myr_order_ship_status(o.id) = 'DELIVERED' then coalesce(delivered_at, v_at) else delivered_at end,
         updated_at = now()
   where id = o.id;
  perform public.myr_admin_log('order', o.id, 'deliver', jsonb_build_object('delivered_at', v_at, 'lines', v_n), p_admin);
  return jsonb_build_object('ok', true, 'already', false, 'order_code', o.code, 'delivered', v_n, 'delivered_at', v_at);
end;
$$;
revoke all on function public.myr_app_admin_deliver(text, timestamptz, uuid) from public, anon, authenticated;
grant execute on function public.myr_app_admin_deliver(text, timestamptz, uuid) to service_role;

-- 0133 정의 + 줄마다 in_transit — 정정 창의 고칠 상자(배송 중 상자만)
create or replace function public.myr_app_admin_order(p_code text, p_now timestamptz default now())
returns jsonb
language plpgsql
stable
security definer set search_path = public
as $$
declare
  o public.myr_orders%rowtype;
begin
  select * into o from public.myr_orders where code = lower(btrim(coalesce(p_code, '')));
  if not found then return jsonb_build_object('ok', false, 'code', 'NOT_FOUND'); end if;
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
    'log', public.myr_admin_order_log(o));
end;
$$;
revoke all on function public.myr_app_admin_order(text, timestamptz) from public, anon, authenticated;
grant execute on function public.myr_app_admin_order(text, timestamptz) to service_role;


-- ── 3. 처리 이력 · 지우는 함수 ────────────────────────────

-- 0133 정의 + 운영이 직접 넣은 송장 · 기록한 배송 완료는 자동 기록 줄에서 뺀다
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
      select (c ->> 'canceledAt')::timestamptz, 1, 0, 'auto', 'refund',
             jsonb_strip_nulls(jsonb_build_object('amount', (c ->> 'cancelAmount')::numeric::integer, 'reason', nullif(btrim(coalesce(c ->> 'cancelReason', '')), '')))
        from jsonb_array_elements(case when public.myr_order_status_paid(o.status) then coalesce(public.myr_order_toss_cancels(o), '[]'::jsonb) else '[]'::jsonb end) c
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

-- 운영 스크립트 orders · undelivered 전용이었다 — 콘솔은 0133 myr_app_admin_orders · myr_app_admin_order_counts
drop function if exists public.myr_app_admin_ship_pending(integer, boolean);
drop function if exists public.myr_app_admin_undelivered(timestamptz);
