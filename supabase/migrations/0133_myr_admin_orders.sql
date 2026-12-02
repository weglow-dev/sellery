-- ============================================================
-- 0133 · MYR 운영 콘솔 주문 읽기 — 목록 · 상세 · 홈/메뉴 숫자 · 배송 완료 예외 기준(docs/myr-admin-plan.md §4 · screens §6 · 작업 순서 4-1a)
--
--   운영 콘솔(apps/myr-admin) 주문 화면을 목 데이터에서 실데이터로. 판정은 여기서 하고 화면은 응답 값만 글자로 바꾼다(백엔드 원칙 1).
--   송장 입력 · 정정 · 배송 완료 쓰기는 다음 단계(4-1b) — 버튼 표시 판정(myr_admin_order_can)은 여기서 만들고 그때 쓰기 RPC 허용도 같은 함수로 맞춘다.
--
--   판정
--   myr_line_ebut(i)                     이벗에 발주된 줄(ebut_registered_at 있음) — 송장 수집 대상 · 배송 완료 예외 기준이 같이 쓴다
--   myr_deliver_manual_days()            직접 입력한 송장의 배송 완료 예외 기준 날 수(5) — 자동 배송 완료가 없어 발송 5일째부터 예외
--   myr_line_deliver_overdue(i, now)     배송 완료 예외 줄 — 배송 중이고 (이벗 송장: 자동 배송 완료 기준(0118 발송 10일)을 하루 넘겨도 그대로 ·
--                                        직접 입력 송장: 발송 5일째부터). 이벗은 18시 송장 수집이 하루 한 번이라 하루 여유(2026-12-02 결정)
--   myr_order_status_partial_refunded(s) 부분 환불 주문(상태 PARTIAL_REFUNDED) — 콘솔 줄 칩 "부분 환불"(0120 myr_order_status_* 와 같은 모양)
--   myr_admin_order_tab_of(status, ship) 주문 탭 본체(두 값만 받는 순수 식 — 목록이 주문마다 한 번) · myr_admin_order_tab(o) 는 이것 + myr_order_ship_status
--   myr_admin_order_tab(o)               주문 탭 — wait(입금 대기) · paid(결제 완료 · 배송 준비 중) · shipping · delivered · refunded(전액 환불) · null(입금 기한 지나 취소 — 전체 탭만).
--                                        부분 환불 주문은 배송 상태의 탭(2026-12-02 결정)
--   myr_admin_order_overdue_days(o, now) 그 주문에서 예외 줄의 가장 오래된 발송 날 수(없으면 null) — 줄 칩 "배송 완료 예외 · 발송 N일째"
--   myr_admin_order_can(o)               운영 주문 버튼 — ship(송장 입력 · 남은 줄이 있다) · fix_ship(송장 정정) · deliver(배송 완료) — 4-1b 쓰기 RPC 허용도 이것으로
--   myr_admin_order_console(o, now)      탭 · 버튼 · 예외 · 배송 준비 중 · 열린 교환/환불 · 부분 환불(partial_refund) · 남은 금액 — 목록 · 상세가 같이
--   myr_order_toss_cancels(o)            토스 취소 기록(raw_cancel.cancels — 취소 한 번 = 한 줄 · 완료된 것만) · 기록이 없으면 null — 처리 이력 환불 줄(크리에이터 정산 · 고객 환불 타임라인도 쓰게 되면 이것을)
--   myr_mask_phone(text)                 연락처 가림 010-****-1234(10자리 미만이면 null) — 0116 myr_refund_request_json 안의 같은 식을 꺼냈다
--   myr_mask_address(text)               주소 가림(앞 두 낱말 + ****)
--
--   응답
--   myr_admin_order_row(o, now)          목록 줄 — 주문자 가림 · 첫 상품 · 나머지 줄 수 · 크리에이터(첫 사람 + 나머지 수) · 송장 · console.
--                                        첫 상품과 첫 크리에이터는 같은 줄(취소 아닌 줄 먼저 · 전부 취소면 취소 줄) · 나머지 수는 둘 다 취소 아닌 줄만
--   myr_admin_order_log(o)               처리 이력 — 입금 대기 · 결제 · 이벗 발주 · 송장 · 배송 완료 · 교환/환불 요청 · 환불 + 운영 처리 기록(0132) · 오래된 것부터.
--                                        환불은 토스 취소 기록(raw_cancel.cancels — 취소 한 번 = 한 줄 · 시각 · 금액 · 사유)에서. 줄 칸 refunded_at 은 부분 환불마다
--                                        덮여(0120 myr_app_refund_record) 나눠 한 환불이 한 줄로 합쳐지므로, 토스 기록이 없는 주문(옛 주문)만 줄 칸으로 대신한다
--   myr_app_admin_orders(tab, q, limit, now)   목록 + 탭 숫자(검색과 관계없이 전체) — 거부: BAD_TAB
--   myr_app_admin_order(code, now)       상세(줄은 고객 화면과 같은 myr_order_item_json + 운영 칸) — 거부: NOT_FOUND
--   myr_app_admin_order_counts(now)      홈 · 메뉴 숫자 — 배송 완료 예외 주문 수 · 가장 오래된 발송 날 수
--   myr_app_admin_order_recipient(code, admin)  수취인 원문 [보기] — 운영 처리 기록(0132)에 recipient_view 한 줄(2026-12-02 결정) — 거부: NOT_FOUND
--
--   다시 정의
--   myr_app_admin_undelivered(now)       0088 · 0120 → 예외 기준을 myr_line_deliver_overdue 로 · p_days 인자를 없앤다 · 날 수는 myr_days_since
--   myr_app_admin_ship_sync_candidates() 0120 → 이벗 발주 줄은 myr_line_ebut(반환 모양 그대로)
--   myr_refund_request_json(r)           0116 → 주문자 연락처 가림은 myr_mask_phone(반환 모양 · 값 그대로)
--   모두 service_role 만(anon · authenticated EXECUTE 없음).
-- ============================================================

-- ── 1. 판정 ─────────────────────────────────────────────

create or replace function public.myr_line_ebut(i public.myr_order_items)
returns boolean
language sql
immutable
as $$
  select i.ebut_registered_at is not null
$$;
revoke all on function public.myr_line_ebut(public.myr_order_items) from public, anon, authenticated;

create or replace function public.myr_deliver_manual_days()
returns integer
language sql
immutable
as $$
  select 5
$$;
revoke all on function public.myr_deliver_manual_days() from public, anon, authenticated;

create or replace function public.myr_line_deliver_overdue(i public.myr_order_items, p_now timestamptz default now())
returns boolean
language sql
stable
as $$
  select coalesce(public.myr_ship_status_shipping(i.ship_status)
                  and case when public.myr_line_ebut(i) then public.myr_line_auto_delivered(i, p_now - interval '1 day')
                           else public.myr_days_since(i.shipped_at, p_now) >= public.myr_deliver_manual_days() end, false)
$$;
revoke all on function public.myr_line_deliver_overdue(public.myr_order_items, timestamptz) from public, anon, authenticated;

create or replace function public.myr_order_status_partial_refunded(p_status text)
returns boolean language sql immutable as $$ select p_status = 'PARTIAL_REFUNDED' $$;
revoke all on function public.myr_order_status_partial_refunded(text) from public, anon, authenticated;

-- 탭 판정 본체 — 주문 상태 · 주문 배송 상태(myr_order_ship_status) 두 값만 받는 순수 식(설정 없음 · 목록이 주문 5만 건에 한 번씩 불러도 가볍게 · 원칙 5)
create or replace function public.myr_admin_order_tab_of(p_status text, p_ship text)
returns text
language sql
immutable
as $$
  select case when public.myr_order_status_waiting_deposit(p_status) then 'wait'
              when public.myr_order_status_open(p_status) then
                case when public.myr_ship_status_shipping(p_ship) then 'shipping' when public.myr_ship_status_delivered(p_ship) then 'delivered' else 'paid' end
              when public.myr_order_status_paid(p_status) then 'refunded'
         end
$$;
revoke all on function public.myr_admin_order_tab_of(text, text) from public, anon, authenticated;

create or replace function public.myr_admin_order_tab(o public.myr_orders)
returns text
language sql
stable
set search_path = public
as $$
  select public.myr_admin_order_tab_of(o.status, public.myr_order_ship_status(o.id))
$$;
revoke all on function public.myr_admin_order_tab(public.myr_orders) from public, anon, authenticated;

create or replace function public.myr_admin_order_overdue_days(o public.myr_orders, p_now timestamptz default now())
returns integer
language sql
stable
set search_path = public
as $$
  select max(public.myr_days_since(i.shipped_at, p_now))
    from public.myr_order_items i
   where i.order_id = o.id and public.myr_line_ship_work(o, i) and public.myr_line_deliver_overdue(i, p_now)
$$;
revoke all on function public.myr_admin_order_overdue_days(public.myr_orders, timestamptz) from public, anon, authenticated;

create or replace function public.myr_admin_order_can(o public.myr_orders)
returns jsonb
language sql
stable
set search_path = public
as $$
  select jsonb_build_object(
    'ship',     public.myr_order_status_open(o.status) and bool_or(public.myr_ship_status_unshipped(i.ship_status)) is true,
    'fix_ship', public.myr_order_status_open(o.status) and bool_or(public.myr_ship_status_shipping(i.ship_status)) is true,
    'deliver',  public.myr_order_status_open(o.status) and bool_or(public.myr_ship_status_shipping(i.ship_status)) is true)
    from public.myr_order_items i
   where i.order_id = o.id and public.myr_line_ship_work(o, i)
$$;
revoke all on function public.myr_admin_order_can(public.myr_orders) from public, anon, authenticated;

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
    'net', public.myr_order_net(o))
    from (select public.myr_admin_order_overdue_days(o, p_now) as v) d
$$;
revoke all on function public.myr_admin_order_console(public.myr_orders, timestamptz) from public, anon, authenticated;

-- 0116 myr_refund_request_json 안에 있던 식(10자리 이상만 가린 값 · 아니면 null)을 이름 붙여 꺼냈다 — 그 함수도 아래에서 이것을 부른다
create or replace function public.myr_mask_phone(p_phone text)
returns text
language sql
immutable
as $$
  select case when length(d) >= 10 then left(d, 3) || '-****-' || right(d, 4) end
    from (select public.myr_digits(coalesce(p_phone, '')) as d) x
$$;
revoke all on function public.myr_mask_phone(text) from public, anon, authenticated;

create or replace function public.myr_mask_address(p_address text)
returns text
language sql
immutable
as $$
  select case when btrim(coalesce(p_address, '')) = '' then null
              else array_to_string((regexp_split_to_array(btrim(p_address), '\s+'))[1:2], ' ') || ' ****' end
$$;
revoke all on function public.myr_mask_address(text) from public, anon, authenticated;

-- 토스 취소 기록 — 토스 결제 응답(raw_cancel)의 cancels 배열 중 완료된 취소만. 배열이 없으면(옛 주문 · 취소 없음) null
create or replace function public.myr_order_toss_cancels(o public.myr_orders)
returns jsonb
language sql
immutable
as $$
  select case when jsonb_typeof(o.raw_cancel -> 'cancels') = 'array'
              then coalesce((select jsonb_agg(c) from jsonb_array_elements(o.raw_cancel -> 'cancels') c where coalesce(c ->> 'cancelStatus', 'DONE') = 'DONE'), '[]'::jsonb) end
$$;
revoke all on function public.myr_order_toss_cancels(public.myr_orders) from public, anon, authenticated;

-- ── 2. 응답 ─────────────────────────────────────────────

create or replace function public.myr_admin_order_row(o public.myr_orders, p_now timestamptz default now())
returns jsonb
language sql
stable
set search_path = public
as $$
  select jsonb_build_object(
    'id', o.id, 'code', o.code, 'status', o.status,
    'paid_at', o.paid_at, 'created_at', o.created_at, 'deposit_due_at', o.deposit_due_at,
    'amount', o.amount, 'refund_amount', o.refund_amount,
    'buyer', public.myr_mask_name(o.buyer_name),
    'first', (select jsonb_build_object('name', i.product_name, 'option', i.option_name, 'qty', i.qty, 'tile', p.tile, 'icon', p.icon, 'thumb_url', p.thumb_url)
                from public.myr_order_items i left join public.myr_products p on p.id = i.product_id
               where i.order_id = o.id order by public.myr_line_valid(i) desc, i.created_at, i.id limit 1),
    'more', greatest((select count(*) from public.myr_order_items i where i.order_id = o.id and public.myr_line_valid(i)) - 1, 0),
    'seller', (select jsonb_build_object('id', s.id, 'name', s.name, 'handle', s.handle)
                 from public.myr_order_items i join public.sellers s on s.id = i.seller_id
                where i.order_id = o.id order by public.myr_line_valid(i) desc, i.created_at, i.id limit 1),
    'seller_more', greatest((select count(distinct i.seller_id) from public.myr_order_items i where i.order_id = o.id and public.myr_line_valid(i)) - 1, 0),
    'courier', o.courier, 'tracking_no', o.tracking_no, 'shipped_at', o.shipped_at, 'delivered_at', o.delivered_at, 'refunded_at', o.refunded_at,
    'console', public.myr_admin_order_console(o, p_now))
$$;
revoke all on function public.myr_admin_order_row(public.myr_orders, timestamptz) from public, anon, authenticated;

-- 처리 이력 — 자동 기록(시각 칸)과 운영 처리 기록(0132)을 합친다. 같은 시각이면 자동 먼저 · 운영 기록끼리는 쓴 순서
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
      select min(i.shipped_at), 1, 0, 'auto', 'shipped', jsonb_build_object('courier', i.courier, 'tracking_no', i.tracking_no, 'ebut', bool_or(public.myr_line_ebut(i)))
        from public.myr_order_items i where i.order_id = o.id and i.shipped_at is not null and i.tracking_no is not null
       group by i.courier, i.tracking_no
      union all
      select i.delivered_at, 1, 0, 'auto', 'delivered', jsonb_build_object('lines', count(*))
        from public.myr_order_items i where i.order_id = o.id and i.delivered_at is not null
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

create or replace function public.myr_app_admin_orders(p_tab text default 'paid', p_q text default null, p_limit integer default 200, p_now timestamptz default now())
returns jsonb
language plpgsql
stable
security definer set search_path = public
as $$
declare
  v_tab text := lower(btrim(coalesce(p_tab, 'paid')));
  v_q   text := nullif(btrim(coalesce(p_q, '')), '');
  v_tabs jsonb;
  v_rows jsonb;
begin
  if v_tab not in ('paid', 'wait', 'shipping', 'delivered', 'refunded', 'all') then return jsonb_build_object('ok', false, 'code', 'BAD_TAB'); end if;
  -- 탭은 주문마다 한 번만 판정해 탭 숫자 · 필터가 같이 쓴다(원칙 5 — 주문 5만 건에서 목록 한 번 0.5초 안팎 · PR 본문)
  with t as materialized (
         select o.id, public.myr_admin_order_tab_of(o.status, public.myr_order_ship_status(o.id)) as tab
           from public.myr_orders o),
       -- 검색 — 주문번호 · 주문자 · 상품 · 크리에이터(이름 · 핸들). 상품 · 크리에이터는 줄 표를 한 번 훑어 주문을 고른다
       hit as (
         select i.order_id from public.myr_order_items i join public.sellers s on s.id = i.seller_id
          where v_q is not null and (i.product_name ilike '%' || v_q || '%' or s.name ilike '%' || v_q || '%' or s.handle ilike '%' || v_q || '%')),
       pick as (
         select o.*
           from public.myr_orders o join t on t.id = o.id
          where (v_tab = 'all' or t.tab = v_tab)
            and (v_q is null or o.code ilike '%' || v_q || '%' or o.buyer_name ilike '%' || v_q || '%' or o.id in (select order_id from hit))
          order by coalesce(o.paid_at, o.created_at) desc, o.code desc
          limit least(greatest(coalesce(p_limit, 200), 1), 500))
  select (select jsonb_build_object(
                   'paid', count(*) filter (where t.tab = 'paid'), 'wait', count(*) filter (where t.tab = 'wait'),
                   'shipping', count(*) filter (where t.tab = 'shipping'), 'delivered', count(*) filter (where t.tab = 'delivered'),
                   'refunded', count(*) filter (where t.tab = 'refunded'), 'all', count(*))
            from t),
         (select coalesce(jsonb_agg(public.myr_admin_order_row(x, p_now) order by coalesce(x.paid_at, x.created_at) desc, x.code desc), '[]'::jsonb) from pick x)
    into v_tabs, v_rows;
  return jsonb_build_object('ok', true, 'tabs', v_tabs, 'rows', v_rows);
end;
$$;
revoke all on function public.myr_app_admin_orders(text, text, integer, timestamptz) from public, anon, authenticated;
grant execute on function public.myr_app_admin_orders(text, text, integer, timestamptz) to service_role;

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
                                 'seller_id', i.seller_id, 'ebut', public.myr_line_ebut(i), 'overdue', public.myr_line_deliver_overdue(i, p_now))
                               order by i.created_at, i.id)
                         from public.myr_order_items i where i.order_id = o.id), '[]'::jsonb),
    'claims', coalesce((select jsonb_agg(jsonb_build_object('code', r.code, 'kind', r.kind, 'status', r.status, 'created_at', r.created_at) order by r.created_at)
                          from public.myr_refund_requests r where r.order_id = o.id), '[]'::jsonb),
    'log', public.myr_admin_order_log(o));
end;
$$;
revoke all on function public.myr_app_admin_order(text, timestamptz) from public, anon, authenticated;
grant execute on function public.myr_app_admin_order(text, timestamptz) to service_role;

create or replace function public.myr_app_admin_order_counts(p_now timestamptz default now())
returns jsonb
language sql
stable
security definer set search_path = public
as $$
  -- 예외는 배송 중인 줄에서만 생긴다 — 배송 중 줄이 있는 주문만 판정한다(배송 상태 인덱스 · 원칙 5)
  select jsonb_build_object('overdue', count(d.v), 'overdue_oldest', max(d.v))
    from public.myr_orders o
    cross join lateral (select public.myr_admin_order_overdue_days(o, p_now) as v) d
   where public.myr_order_status_open(o.status)
     and o.id in (select i.order_id from public.myr_order_items i where public.myr_ship_status_shipping(i.ship_status))
$$;
revoke all on function public.myr_app_admin_order_counts(timestamptz) from public, anon, authenticated;
grant execute on function public.myr_app_admin_order_counts(timestamptz) to service_role;

-- 수취인 원문 — 운영자가 [보기]를 누를 때만 · 열람은 운영 처리 기록에 남는다
create or replace function public.myr_app_admin_order_recipient(p_code text, p_admin uuid default null)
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
  perform public.myr_admin_log('order', o.id, 'recipient_view', '{}'::jsonb, p_admin);
  return jsonb_build_object('ok', true, 'recipient', jsonb_build_object(
    'name', o.shipping ->> 'recipient', 'phone', o.shipping ->> 'phone',
    'address', btrim(concat_ws(' ', o.shipping ->> 'address1', o.shipping ->> 'address2')), 'postcode', o.shipping ->> 'postcode'));
end;
$$;
revoke all on function public.myr_app_admin_order_recipient(text, uuid) from public, anon, authenticated;
grant execute on function public.myr_app_admin_order_recipient(text, uuid) to service_role;

-- ── 3. 다시 정의 ─────────────────────────────────────────

-- 0120 정의 → 예외 기준 myr_line_deliver_overdue · 날 수 myr_days_since · 이벗 여부 myr_line_ebut · p_days 인자 없음(운영 스크립트 undelivered 전용 — 4-1b 에서 스크립트와 함께 지운다)
drop function if exists public.myr_app_admin_undelivered(integer);
create or replace function public.myr_app_admin_undelivered(p_now timestamptz default now())
returns jsonb
language sql
stable
security definer set search_path = public
as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'order_code', o.code, 'item_id', i.id, 'product', i.product_name, 'option', i.option_name, 'qty', public.myr_line_left(i),
           'seller', s.handle, 'courier', i.courier, 'tracking_no', i.tracking_no, 'shipped_at', i.shipped_at,
           'days', public.myr_days_since(i.shipped_at, p_now), 'ebut', public.myr_line_ebut(i))
         order by i.shipped_at, o.code), '[]'::jsonb)
    from public.myr_order_items i
    join public.myr_orders o on o.id = i.order_id
    join public.sellers s on s.id = i.seller_id
   where public.myr_line_ship_work(o, i) and public.myr_line_deliver_overdue(i, p_now)
$$;
revoke all on function public.myr_app_admin_undelivered(timestamptz) from public, anon, authenticated;
grant execute on function public.myr_app_admin_undelivered(timestamptz) to service_role;

-- 0120 정의 → 이벗 발주 줄 = myr_line_ebut(반환 모양 그대로)
create or replace function public.myr_app_admin_ship_sync_candidates()
returns jsonb
language sql
stable
security definer set search_path = public
as $$
  select coalesce(jsonb_agg(jsonb_build_object('item_id', i.id, 'order_id', i.order_id, 'ship_status', i.ship_status, 'tracking_no', i.tracking_no, 'shipped_at', i.shipped_at)
                            order by i.order_id, i.id), '[]'::jsonb)
    from public.myr_order_items i
    join public.myr_orders o on o.id = i.order_id
   where public.myr_ship_status_syncing(i.ship_status) and public.myr_line_ebut(i)
     and public.myr_line_ship_work(o, i)
$$;
revoke all on function public.myr_app_admin_ship_sync_candidates() from public, anon, authenticated;
grant execute on function public.myr_app_admin_ship_sync_candidates() to service_role;

-- 0116 정의 → 주문자 연락처 가림 = myr_mask_phone(10자리 이상만 · 아니면 null — 값 그대로)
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
    'needs_collect', r.needs_collect, 'collected_at', r.collected_at,
    'needs_reship', r.needs_reship, 'reship_courier', r.reship_courier, 'reship_tracking_no', r.reship_tracking_no, 'reshipped_at', r.reshipped_at,
    'needs_refund', r.needs_refund, 'deduction', r.deduction, 'return_fee', public.myr_refund_request_fee_due(r),
    'refund_amount', r.refund_amount, 'refunded_at', r.refunded_at, 'done_at', r.done_at, 'created_at', r.created_at,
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
revoke all on function public.myr_refund_request_json(public.myr_refund_requests) from public, anon, authenticated;
grant execute on function public.myr_refund_request_json(public.myr_refund_requests) to service_role;
