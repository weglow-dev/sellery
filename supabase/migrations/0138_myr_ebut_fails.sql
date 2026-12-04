-- ============================================================
-- 0138 · MYR 이벗 발주 · 송장 수집 실패 기록 · 운영 콘솔 표시(docs/myr-admin-plan.md §4 · 열린 결정 16 · screens §3 · §6-1 · §6-2 · 작업 순서 14)
--
--   지금까지 11시 발주(runEbutPrepare) · 18시 송장 수집(runEbutShipSync)은 주문마다 3번 다시 시도한 뒤 실패를 서버 로그에만 남겼다(DB 기록 · 화면 없음).
--   크론이 3번 다 실패한 주문을 기록하고, 운영 콘솔(홈 처리할 일 · 주문 메뉴 배지 · 목록 줄 칩 · 상세 머리 칩 · 빨간 상자 · 처리 이력)이 같은 판정 하나로 보여 준다.
--   알림(메일 · 슬랙)은 없다(2026-12-02 결정). 따로 "해결" 처리가 없다 — 다음 시도가 성공하거나 · 운영이 [송장 입력]을 하거나 · 환불되면 판정이 저절로 풀린다.
--
--   myr_line_prepare_due(o, i)           발주할 줄(결제 완료 줄 + 배송 일을 할 줄) — 발주 대상(prepare_candidates) · 배송준비중 전환(mark_prepared)에
--                                        같은 식이 두 번 있던 것을 이름 붙인 함수로(값 그대로) · 발주 실패가 풀렸나도 이것으로
--   myr_app_admin_prepare_candidates · myr_app_admin_mark_prepared   0130 · 0120 정의 → myr_line_prepare_due(값 그대로)
--   myr_ebut_fail_kind_ok · myr_ebut_fail_reason · myr_ebut_fail_tries   기록 칸 규칙(종류 prepare · sync · 이유 300자 · 시도 수 1~10) — 표 제약과 기록 RPC 가 같은 함수
--   myr_ebut_fails                       실패 기록 — 주문 · 종류(prepare 발주 · sync 송장 수집) · 실패한 줄 · 이유(300자 · 개인정보 없음) · 시도 수 · 시각
--   myr_order_items.ebut_checked_at      이벗 송장 수집이 그 줄을 마지막으로 성공해 조회한 시각(송장이 아직 없어도) — 18시 크론이 주문마다 조회에 성공하면 적는다
--   myr_app_admin_ebut_checked(items)    위 시각 적기(크론 · 이벗에 발주된 줄만) · myr_line_ebut_checked_since(i, at) 그 시각 뒤에 조회에 성공했나
--   myr_ebut_fail_line_open(kind, o, i, at)  그 줄이 아직 실패 상태인가 — 발주: 아직 발주할 줄(다음 발주가 성공하면 줄 상태가 바뀐다) ·
--                                        송장 수집: 아직 배송준비중(송장 전)이고 배송 일을 할 줄이며, 실패 기록(at) 뒤에 조회에 성공하지 않았다
--                                        (리뷰 2026-12-04 — 다음 수집이 성공해도 이벗이 출고 전이면 송장이 없어 줄이 그대로라 실패가 풀리지 않던 것)
--                                        (배송 중 줄의 수집 실패는 배송 완료만 늦어진다 — 이미 있는 배송 완료 예외(0133)가 잡는다)
--   myr_order_ebut_fail(o)               주문의 이벗 실패 — 가장 최근 기록부터 아직 실패한 줄이 남은 첫 기록 { kind, at, reason, tries, items[] } · 없으면 null
--   myr_app_ebut_fail_record(order, kind, items, reason, tries)   크론이 남긴다 — 거부 BAD_KIND · NOT_FOUND · NO_ITEMS(이 주문의 줄이 아님)
--   myr_admin_order_console(o)           0133 정의 + ebut_fail(종류 · 없으면 null) — 목록 줄 칩
--   myr_app_admin_order(code)            0134 정의 + ebut_fail(상세 빨간 상자)
--   myr_app_admin_order_counts()         0133 정의 + ebut_fail(홈 처리할 일 "이벗 발주 실패" · 주문 메뉴 배지 — 발주 · 송장 수집 실패를 같이 센다)
--   myr_admin_order_log(o)               0134 정의 + 자동 줄 ebut_fail(종류 · 시도 수 · 이유)
--   새 RPC 는 service_role 만(anon · authenticated EXECUTE 없음).
-- ============================================================

-- ── 1. 발주할 줄 ─────────────────────────────────────────

create or replace function public.myr_line_prepare_due(o public.myr_orders, i public.myr_order_items)
returns boolean
language sql
stable
as $$
  select public.myr_ship_status_awaiting_prepare(i.ship_status) and public.myr_line_ship_work(o, i)
$$;
revoke all on function public.myr_line_prepare_due(public.myr_orders, public.myr_order_items) from public, anon, authenticated;

-- 0130 정의 → 발주할 줄은 myr_line_prepare_due(값 그대로)
create or replace function public.myr_app_admin_prepare_candidates(p_cutoff timestamptz default null)
returns jsonb
language sql
stable
security definer set search_path = public
as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'item_id', i.id, 'order_id', o.id, 'order_code', o.code, 'ordered_at', o.created_at, 'paid_at', o.paid_at,
           'goods_code', p.code, 'goods_name', i.product_name, 'goods_option', coalesce(i.option_name, ''),
           'qty', public.myr_line_left(i), 'seller_id', i.seller_id, 'shipping', o.shipping
         ) order by o.paid_at, o.id, i.created_at, i.id), '[]'::jsonb)
    from public.myr_order_items i
    join public.myr_orders o on o.id = i.order_id
    join public.myr_products p on p.id = i.product_id
   where public.myr_line_prepare_due(o, i) and o.paid_at < coalesce(p_cutoff, public.myr_prepare_cutoff(now()))
$$;
revoke all on function public.myr_app_admin_prepare_candidates(timestamptz) from public, anon, authenticated;
grant execute on function public.myr_app_admin_prepare_candidates(timestamptz) to service_role;

-- 0120 정의 → 배송준비중으로 바꿀 줄은 myr_line_prepare_due(값 그대로)
create or replace function public.myr_app_admin_mark_prepared(p_item_ids uuid[], p_ebut boolean default false)
returns jsonb
language plpgsql
volatile
security definer set search_path = public
as $$
declare
  v_ids uuid[];
begin
  with u as (
    update public.myr_order_items i
       set ship_status = 'PREPARING', ebut_registered_at = case when p_ebut then now() else i.ebut_registered_at end
      from public.myr_orders o
     where o.id = i.order_id and i.id = any (coalesce(p_item_ids, '{}'))
       and public.myr_line_prepare_due(o, i)
    returning i.id
  )
  select coalesce(array_agg(id), '{}') into v_ids from u;
  return jsonb_build_object('ok', true, 'count', cardinality(v_ids),
    'orders', coalesce((select jsonb_agg(distinct o.code) from public.myr_order_items i join public.myr_orders o on o.id = i.order_id where i.id = any (v_ids)), '[]'::jsonb));
end;
$$;
revoke all on function public.myr_app_admin_mark_prepared(uuid[], boolean) from public, anon, authenticated;
grant execute on function public.myr_app_admin_mark_prepared(uuid[], boolean) to service_role;

-- ── 2. 실패 기록 ─────────────────────────────────────────

-- 기록 칸 규칙 — 표 제약과 기록 RPC 가 같은 함수를 쓴다(숫자 · 목록이 두 곳에 생기지 않게)
create or replace function public.myr_ebut_fail_kind_ok(p_kind text)
returns boolean
language sql
immutable
as $$
  select coalesce(p_kind in ('prepare', 'sync'), false)
$$;
revoke all on function public.myr_ebut_fail_kind_ok(text) from public, anon, authenticated;

-- 이유 — 앞뒤 공백을 걷고 300자까지(빈 값은 null) · 개인정보는 넣지 않는다(호출부가 오류 종류만 넘긴다)
create or replace function public.myr_ebut_fail_reason(p_reason text)
returns text
language sql
immutable
as $$
  select left(nullif(btrim(coalesce(p_reason, '')), ''), 300)
$$;
revoke all on function public.myr_ebut_fail_reason(text) from public, anon, authenticated;

-- 시도 수 — 1~10(없으면 3 · 크론이 3번 시도)
create or replace function public.myr_ebut_fail_tries(p_tries integer)
returns integer
language sql
immutable
as $$
  select least(greatest(coalesce(p_tries, 3), 1), 10)
$$;
revoke all on function public.myr_ebut_fail_tries(integer) from public, anon, authenticated;

create table if not exists public.myr_ebut_fails (
  id         bigint generated always as identity primary key,
  order_id   uuid        not null references public.myr_orders(id) on delete cascade,
  kind       text        not null check (public.myr_ebut_fail_kind_ok(kind)),
  item_ids   uuid[]      not null check (cardinality(item_ids) > 0),
  reason     text        check (reason is not distinct from public.myr_ebut_fail_reason(reason)),
  tries      integer     not null default 3 check (tries = public.myr_ebut_fail_tries(tries)),
  created_at timestamptz not null default now()
);
comment on table public.myr_ebut_fails is 'MYR 이벗 발주(prepare) · 송장 수집(sync) 실패 기록(0138) — 크론이 주문마다 3번 다 실패하면 한 줄. 이유에는 개인정보를 넣지 않는다. 지우거나 고치지 않는다(풀림은 myr_order_ebut_fail 판정)';
create index if not exists myr_ebut_fails_order_idx on public.myr_ebut_fails (order_id, id desc);
alter table public.myr_ebut_fails enable row level security;
revoke all on table public.myr_ebut_fails from public, anon, authenticated;
grant select, insert on table public.myr_ebut_fails to service_role;

-- ── 3. 판정 ──────────────────────────────────────────────

-- 송장 수집이 줄을 마지막으로 성공해 조회한 시각(송장이 아직 없어도 · 18시 크론)
alter table public.myr_order_items add column if not exists ebut_checked_at timestamptz;
comment on column public.myr_order_items.ebut_checked_at is '0138 — 이벗 송장 수집(orderstatus)이 이 줄을 마지막으로 성공해 조회한 시각. 송장 수집 실패가 풀렸나(myr_line_ebut_checked_since)';

-- 그 시각 뒤에 조회에 성공했나
create or replace function public.myr_line_ebut_checked_since(i public.myr_order_items, p_at timestamptz)
returns boolean
language sql
immutable
as $$
  select coalesce(i.ebut_checked_at > p_at, false)
$$;
revoke all on function public.myr_line_ebut_checked_since(public.myr_order_items, timestamptz) from public, anon, authenticated;

-- 크론 — 조회에 성공한 주문의 줄(이벗에 발주된 줄만)
create or replace function public.myr_app_admin_ebut_checked(p_item_ids uuid[])
returns integer
language sql
volatile
security definer set search_path = public
as $$
  with u as (update public.myr_order_items i set ebut_checked_at = now()
              where i.id = any (coalesce(p_item_ids, '{}')) and public.myr_line_ebut(i) returning 1)
  select count(*)::integer from u
$$;
revoke all on function public.myr_app_admin_ebut_checked(uuid[]) from public, anon, authenticated;
grant execute on function public.myr_app_admin_ebut_checked(uuid[]) to service_role;

-- 그 줄이 아직 실패 상태인가(종류별 · p_at = 실패 기록 시각)
drop function if exists public.myr_ebut_fail_line_open(text, public.myr_orders, public.myr_order_items);
create or replace function public.myr_ebut_fail_line_open(p_kind text, o public.myr_orders, i public.myr_order_items, p_at timestamptz)
returns boolean
language sql
stable
as $$
  select case p_kind
           when 'prepare' then public.myr_line_prepare_due(o, i)
           when 'sync'    then coalesce(public.myr_ship_status_preparing(i.ship_status), false) and public.myr_line_ship_work(o, i)
                               and not public.myr_line_ebut_checked_since(i, p_at)
           else false
         end
$$;
revoke all on function public.myr_ebut_fail_line_open(text, public.myr_orders, public.myr_order_items, timestamptz) from public, anon, authenticated;

-- 주문의 이벗 실패 — 가장 최근 기록부터 아직 실패한 줄이 남은 첫 기록(줄마다 상품명 · 옵션 · 우리 상품코드 — 이벗 주문 등록 코드 · 열린 결정 16)
create or replace function public.myr_order_ebut_fail(o public.myr_orders)
returns jsonb
language sql
stable
set search_path = public
as $$
  select jsonb_build_object('kind', f.kind, 'at', f.created_at, 'reason', f.reason, 'tries', f.tries, 'items', l.items)
    from public.myr_ebut_fails f
    cross join lateral (
      select jsonb_agg(jsonb_build_object('id', i.id, 'name', i.product_name, 'option', i.option_name, 'code', p.code) order by i.created_at, i.id) as items
        from public.myr_order_items i left join public.myr_products p on p.id = i.product_id
       where i.order_id = o.id and i.id = any (f.item_ids) and public.myr_ebut_fail_line_open(f.kind, o, i, f.created_at)) l
   where f.order_id = o.id and l.items is not null
   order by f.id desc
   limit 1
$$;
revoke all on function public.myr_order_ebut_fail(public.myr_orders) from public, anon, authenticated;

-- ── 4. 기록 RPC(크론) ────────────────────────────────────

create or replace function public.myr_app_ebut_fail_record(p_order uuid, p_kind text, p_items uuid[], p_reason text default null, p_tries integer default 3)
returns jsonb
language plpgsql
volatile
security definer set search_path = public
as $$
declare
  v_kind  text := lower(btrim(coalesce(p_kind, '')));
  v_items uuid[];
  v_id    bigint;
begin
  if not public.myr_ebut_fail_kind_ok(v_kind) then return jsonb_build_object('ok', false, 'code', 'BAD_KIND'); end if;
  if not exists (select 1 from public.myr_orders where id = p_order) then return jsonb_build_object('ok', false, 'code', 'NOT_FOUND'); end if;
  -- 이 주문의 줄만(다른 주문 줄 id 는 버린다)
  select array_agg(i.id order by i.created_at, i.id) into v_items
    from public.myr_order_items i where i.order_id = p_order and i.id = any (coalesce(p_items, '{}'));
  if v_items is null then return jsonb_build_object('ok', false, 'code', 'NO_ITEMS'); end if;
  insert into public.myr_ebut_fails (order_id, kind, item_ids, reason, tries)
  values (p_order, v_kind, v_items, public.myr_ebut_fail_reason(p_reason), public.myr_ebut_fail_tries(p_tries))
  returning id into v_id;
  return jsonb_build_object('ok', true, 'id', v_id, 'items', cardinality(v_items));
end;
$$;
revoke all on function public.myr_app_ebut_fail_record(uuid, text, uuid[], text, integer) from public, anon, authenticated;
grant execute on function public.myr_app_ebut_fail_record(uuid, text, uuid[], text, integer) to service_role;

-- ── 5. 운영 콘솔 응답 ────────────────────────────────────

-- 0133 정의 + ebut_fail(종류 · 목록 줄 칩)
create or replace function public.myr_admin_order_console(o public.myr_orders, p_now timestamptz default now())
returns jsonb
language sql
stable
set search_path = public
as $$
  select jsonb_build_object(
    'tab', public.myr_admin_order_tab(o),
    'can', coalesce(public.myr_admin_order_can(o), '{"ship": false, "fix_ship": false, "deliver": false}'::jsonb),
    'overdue_days', d.v,
    'overdue', d.v is not null,
    -- 남은 줄이 전부 이벗 발주(배송 준비 중) — 결제 완료 탭 칩
    'preparing', public.myr_order_status_open(o.status) and coalesce(public.myr_ship_status_preparing(public.myr_order_ship_status(o.id)), false),
    'claim', public.myr_order_claim_status(o.id),
    'partial_refund', public.myr_order_status_partial_refunded(o.status),
    'net', public.myr_order_net(o),
    -- 0138: 이벗 실패 종류(prepare · sync · 없으면 null)
    'ebut_fail', public.myr_order_ebut_fail(o) ->> 'kind')
    from (select public.myr_admin_order_overdue_days(o, p_now) as v) d
$$;
revoke all on function public.myr_admin_order_console(public.myr_orders, timestamptz) from public, anon, authenticated;

-- 0134 정의 + ebut_fail(상세 빨간 상자)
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
    'log', public.myr_admin_order_log(o),
    -- 0138: 이벗 실패(종류 · 시각 · 이유 · 시도 수 · 아직 실패한 줄 — 없으면 null)
    'ebut_fail', public.myr_order_ebut_fail(o));
end;
$$;
revoke all on function public.myr_app_admin_order(text, timestamptz) from public, anon, authenticated;
grant execute on function public.myr_app_admin_order(text, timestamptz) to service_role;

-- 0133 정의 + ebut_fail — 아직 안 나간 줄(결제 완료 · 배송준비중 — myr_ship_status_unshipped · 부분 인덱스 ship_open_idx)이 있고
--   실패 기록이 있는 주문만 판정한다(원칙 5 · 리뷰 2026-12-04). 두 종류 실패 모두 안 나간 줄이 있어야 열린다(발주: 결제 완료 줄 · 송장 수집: 배송준비중 줄) —
--   기록은 지우지 않아 "기록이 있었던 주문"은 계속 늘지만, 판정 대상은 지금 진행 중인 주문으로 묶인다
create or replace function public.myr_app_admin_order_counts(p_now timestamptz default now())
returns jsonb
language sql
stable
security definer set search_path = public
as $$
  -- 예외는 배송 중인 줄에서만 생긴다 — 배송 중 줄이 있는 주문만 판정한다(배송 상태 인덱스 · 원칙 5)
  select jsonb_build_object('overdue', count(d.v), 'overdue_oldest', max(d.v),
                            'ebut_fail', (select count(*) from public.myr_orders x
                                           where x.id in (select i.order_id from public.myr_order_items i where public.myr_ship_status_unshipped(i.ship_status))
                                             and x.id in (select f.order_id from public.myr_ebut_fails f)
                                             and public.myr_order_ebut_fail(x) is not null))
    from public.myr_orders o
    cross join lateral (select public.myr_admin_order_overdue_days(o, p_now) as v) d
   where public.myr_order_status_open(o.status)
     and o.id in (select i.order_id from public.myr_order_items i where public.myr_ship_status_shipping(i.ship_status))
$$;
revoke all on function public.myr_app_admin_order_counts(timestamptz) from public, anon, authenticated;
grant execute on function public.myr_app_admin_order_counts(timestamptz) to service_role;

-- 0134 정의 + 자동 줄 ebut_fail(종류 · 시도 수 · 이유)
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
