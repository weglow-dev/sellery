-- ============================================================
-- 0130 · MYR 운영 콘솔 상품 검수 쓰기 — 승인 · 반려 · 일시중지 · 다시 판매 · 판매 종료 · 재고 수정 · 이벗 주문 코드(docs/myr-admin-plan.md §2 · 열린 결정 16)
--
--   운영 콘솔(apps/myr-admin) 상품 화면의 버튼을 RPC 로 연결한다. 운영 스크립트 myr-products.mjs review · revisions · review-revision 을 대신한다.
--   버튼 표시(콘솔 console.can)와 RPC 허용이 같은 함수 하나(myr_admin_product_can)를 쓴다 — 화면에 보이는 버튼만 서버가 받는다.
--
--   myr_ebut_code_clean(text)               이벗 상품코드 정리(앞뒤 공백 빼기 · 비면 null) — myr_product_ebut_code(0129)도 이것을 부른다
--   myr_ebut_code_ok(text)                  이벗 상품코드 형식(영문 · 숫자 · - · _ · 40자까지 · 입력 형식 규칙)
--   myr_product_stock_max()                 재고 입력 한도(99,999개) · myr_product_stock_ok(n) 0~한도
--   myr_product_stock_for_left(p, n)        남은 재고가 n 이 되는 입고 수(판매 수량 + n) — 승인 처음 재고 · 재고 수정이 같이 쓴다(화면은 남은 재고를 보여 주고 받는다)
--   myr_product_stock_locked(p)             재고 수정 잠금(이벗 상품코드가 있으면 재고는 이벗에서 — 콘솔 stock_locked · 재고 RPC 가 같이 쓴다)
--   myr_product_pending(p)                  신규 심사 대기(상품 status pending) — 버튼 판정 · 콘솔 줄 종류 · 크리에이터 심사 N일차가 같이 쓴다(0129 에서 세 곳에 같은 식이 있었다)
--   myr_admin_product_can(p)                운영 상품 버튼 — review(신규 심사 승인 · 반려) · pause · resume · stock · end. 콘솔 console.can 과 아래 RPC 의 허용이 이것 하나
--   myr_admin_product_console(p, rv)        0129 정의 + can = myr_admin_product_can · stock_locked = myr_product_stock_locked · 신규 심사 = myr_product_pending
--   myr_app_seller_products(seller)         0129 정의 + 심사 N일차 대상 = myr_product_pending(반환 모양 그대로)
--   myr_app_admin_review_product(...)       0120 정의 → 상태 확인을 can 으로(그전에는 반려 · 승인이 아무 상태에서나 됐다) · resume 결정 추가(다시 판매 — 그전에는 approve 로 했다)
--                                           · 승인 때 이벗 상품코드 또는 처음 재고(둘 다 비면 STOCK_REQUIRED) · 제조금액 필수 — 원장 1차를 같은 트랜잭션에서(myr_mfg_add)
--                                           거부: BAD_DECISION · NOT_FOUND · WRONG_STATUS · REASON_REQUIRED · BAD_EBUT_CODE · STOCK_REQUIRED · BAD_STOCK(max) · MFG_REQUIRED · BAD_AMOUNT(myr_mfg_add)
--   myr_app_admin_set_stock(id, n)          재고 수정(남은 재고를 n 으로) — 거부: NOT_FOUND · WRONG_STATUS · STOCK_LOCKED · BAD_STOCK(max)
--   myr_app_admin_set_ebut_code(id, code)   이벗 상품코드 입력 · 수정 · 지우기(비우면 지움 → 재고 수정 잠금 풀림) — 거부: NOT_FOUND · WRONG_STATUS · BAD_EBUT_CODE · NO_CHANGE
--   myr_app_admin_prepare_candidates(...)   0120 정의 → 이벗 주문 등록 상품코드는 늘 우리 code(이벗 상품코드는 재고 조회 전용 · 2026-11-25 이벗 확인 · 열린 결정 16)
--   수정본 승인 · 반려는 0120 myr_app_admin_review_revision 그대로(p_reviewer 에 운영자 id).
--   모두 service_role 만(운영 콘솔 서버가 운영자 세션을 확인한 뒤 부른다 · anon · authenticated EXECUTE 없음).
-- ============================================================

-- ── 1. 판정 ─────────────────────────────────────────────

create or replace function public.myr_ebut_code_clean(p_code text)
returns text
language sql
immutable
as $$
  select nullif(btrim(coalesce(p_code, '')), '')
$$;
revoke all on function public.myr_ebut_code_clean(text) from public, anon, authenticated;

-- 0129 정의 → myr_ebut_code_clean
create or replace function public.myr_product_ebut_code(p public.myr_products)
returns text
language sql
immutable
as $$
  select public.myr_ebut_code_clean(p.ebut_goods_code)
$$;
revoke all on function public.myr_product_ebut_code(public.myr_products) from public, anon, authenticated;

create or replace function public.myr_ebut_code_ok(p_code text)
returns boolean
language sql
immutable
as $$
  select coalesce(public.myr_ebut_code_clean(p_code) ~ '^[A-Za-z0-9_-]{1,40}$', false)
$$;
revoke all on function public.myr_ebut_code_ok(text) from public, anon, authenticated;

create or replace function public.myr_product_stock_max()
returns integer
language sql
immutable
as $$
  select 99999
$$;
revoke all on function public.myr_product_stock_max() from public, anon, authenticated;

create or replace function public.myr_product_stock_ok(p_n integer)
returns boolean
language sql
immutable
as $$
  select p_n is not null and p_n between 0 and public.myr_product_stock_max()
$$;
revoke all on function public.myr_product_stock_ok(integer) from public, anon, authenticated;

create or replace function public.myr_product_stock_for_left(p public.myr_products, p_left integer)
returns integer
language sql
stable
as $$
  select coalesce(p.sold_qty, 0) + p_left
$$;
revoke all on function public.myr_product_stock_for_left(public.myr_products, integer) from public, anon, authenticated;

create or replace function public.myr_product_stock_locked(p public.myr_products)
returns boolean
language sql
immutable
as $$
  select public.myr_product_ebut_code(p) is not null
$$;
revoke all on function public.myr_product_stock_locked(public.myr_products) from public, anon, authenticated;

create or replace function public.myr_product_pending(p public.myr_products)
returns boolean
language sql
immutable
as $$
  select p.status = 'pending'
$$;
revoke all on function public.myr_product_pending(public.myr_products) from public, anon, authenticated;

create or replace function public.myr_admin_product_can(p public.myr_products)
returns jsonb
language sql
stable
as $$
  select jsonb_build_object(
    'review', public.myr_product_pending(p),
    'pause',  public.myr_product_listed(p),
    'resume', p.status = 'paused',
    'stock',  public.myr_product_status_approved(p.status),
    'end',    public.myr_product_status_approved(p.status))
$$;
revoke all on function public.myr_admin_product_can(public.myr_products) from public, anon, authenticated;

-- 0129 정의 → can = myr_admin_product_can · stock_locked = myr_product_stock_locked(반환 모양 그대로 + can.review)
create or replace function public.myr_admin_product_console(p public.myr_products, rv public.myr_product_revisions, p_now timestamptz default now())
returns jsonb
language sql
stable
as $$
  with f as (
    select public.myr_product_pending(p) as is_new,
           coalesce(public.myr_product_status_approved(p.status) and rv.id is not null and public.myr_revision_pending(rv), false) as is_rev,
           public.myr_product_status_approved(p.status) as approved,
           public.myr_product_listed(p) as listed,
           p.status = 'rejected' as rejected,
           p.status = 'ended' as ended,
           public.myr_mfg_has_ledger(p.id) as has_ledger
  ), w as (
    select f.*, f.is_new or f.is_rev as waiting,
           case when f.is_new then p.submitted_at when f.is_rev then rv.submitted_at end as wait_since,
           case when p.status = 'draft' then p.updated_at else coalesce(p.reviewed_at, p.updated_at) end as since
      from f
  )
  select jsonb_build_object(
    'tabs', to_jsonb(array_remove(array[
              case when w.approved then 'live' end,
              case when w.waiting or w.rejected then 'review' end,
              case when w.ended then 'ended' end], null)),
    'counted', to_jsonb(array_remove(array[
              case when w.waiting then 'review' end,
              case when w.listed then 'live' end,
              case when w.ended then 'ended' end], null)),
    'kind', case when w.is_new then 'new' when w.is_rev then 'rev' else 'etc' end,
    'waiting', w.waiting,
    'wait_since', w.wait_since,
    'wait_days', public.myr_days_since(w.wait_since, p_now),
    'since', w.since,
    'since_days', public.myr_days_since(w.since, p_now),
    'rev_open', w.is_rev,
    'sold_out_live', public.myr_product_sold_out_live(p),
    'can', public.myr_admin_product_can(p),
    'stock_locked', public.myr_product_stock_locked(p),
    'was_approved', public.myr_product_was_approved(p),
    'has_ledger', w.has_ledger,
    -- 상품 관리 원장 칸 — 승인된 상품은 늘(없으면 "제조금액 입력" 안내) · 판매 종료는 원장이 있을 때만
    'show_ledger', w.approved or (w.ended and w.has_ledger))
    from w
$$;
revoke all on function public.myr_admin_product_console(public.myr_products, public.myr_product_revisions, timestamptz) from public, anon, authenticated;

-- ── 2. 운영 콘솔 쓰기 RPC ───────────────────────────────

-- 0120 정의 → 상태 확인 can · resume · 승인 입력(이벗 상품코드 · 처음 재고 · 제조금액). 인자가 늘어 다시 만든다
drop function if exists public.myr_app_admin_review_product(uuid, text, text, uuid, jsonb);
create or replace function public.myr_app_admin_review_product(
  p_product_id uuid, p_decision text, p_reason text default null, p_reviewer uuid default null, p_items jsonb default null,
  p_stock integer default null, p_ebut_code text default null, p_mfg_amount integer default null)
returns jsonb
language plpgsql
volatile
security definer set search_path = public
as $$
declare
  p          public.myr_products%rowtype;
  v_decision text := lower(btrim(coalesce(p_decision, '')));
  v_items    jsonb := public.myr_reject_items(p_items);
  v_reason   text := public.myr_reject_reason(p_reason, v_items);
  v_ebut     text := public.myr_ebut_code_clean(p_ebut_code);
  v_mfg      jsonb;
  v_status   text;
begin
  if v_decision not in ('approve', 'reject', 'pause', 'resume', 'end') then return jsonb_build_object('ok', false, 'code', 'BAD_DECISION'); end if;
  select * into p from public.myr_products where id = p_product_id and deleted_at is null for update;
  if not found then return jsonb_build_object('ok', false, 'code', 'NOT_FOUND'); end if;
  -- 버튼과 같은 판정 — 승인 · 반려는 신규 심사(review) · 나머지는 같은 이름의 버튼
  if not coalesce((public.myr_admin_product_can(p) ->> case when v_decision in ('approve', 'reject') then 'review' else v_decision end)::boolean, false) then
    return jsonb_build_object('ok', false, 'code', 'WRONG_STATUS', 'status', p.status);
  end if;
  if v_decision = 'reject' and v_reason is null then return jsonb_build_object('ok', false, 'code', 'REASON_REQUIRED'); end if;

  if v_decision = 'approve' then
    -- 이벗 상품코드를 주면 재고는 이벗에서(처음 재고 생략 가능) · 아니면 처음 재고 필수
    if v_ebut is not null and not public.myr_ebut_code_ok(v_ebut) then return jsonb_build_object('ok', false, 'code', 'BAD_EBUT_CODE'); end if;
    if v_ebut is null and p_stock is null then return jsonb_build_object('ok', false, 'code', 'STOCK_REQUIRED'); end if;
    if p_stock is not null and not public.myr_product_stock_ok(p_stock) then
      return jsonb_build_object('ok', false, 'code', 'BAD_STOCK', 'max', public.myr_product_stock_max());
    end if;
    -- 제조금액 필수(필수 칸 — 화면도 보지만 최종은 여기) · 원장 1차(보증금은 myr_mfg_add 가 myr_deposit_amount 로).
    --   원장 없이 판매 중이 되면 다음 정산에서 보류된다. 거절되면 아무것도 바꾸지 않는다(아래 상품 변경 전)
    if p_mfg_amount is null then return jsonb_build_object('ok', false, 'code', 'MFG_REQUIRED'); end if;
    v_mfg := public.myr_mfg_add(p.id, p_mfg_amount, null, coalesce('admin:' || p_reviewer::text, 'script'));
    if not coalesce((v_mfg ->> 'ok')::boolean, false) then return v_mfg; end if;
    v_status := 'listed';
    update public.myr_products
       set status = v_status,
           stock = case when p_stock is null then stock else public.myr_product_stock_for_left(p, p_stock) end,
           ebut_goods_code = coalesce(v_ebut, ebut_goods_code),
           reject_reason = null,
           reject_items = '[]'::jsonb,
           reviewed_at = now(),
           reviewed_by = p_reviewer
     where id = p.id
    returning * into p;
    return jsonb_build_object('ok', true, 'code', p.code, 'status', v_status, 'stock_left', public.myr_product_left(p),
                              'ebut_goods_code', public.myr_product_ebut_code(p), 'ledger', v_mfg -> 'batch');
  end if;

  if v_decision = 'end' then
    update public.myr_products set status = 'ended', reviewed_at = now(), reviewed_by = p_reviewer where id = p.id;
    update public.myr_product_revisions set status = 'canceled' where product_id = p.id and public.myr_revision_pending(myr_product_revisions);
    return jsonb_build_object('ok', true, 'code', p.code, 'status', 'ended');
  end if;

  v_status := case v_decision when 'reject' then 'rejected' when 'pause' then 'paused' else 'listed' end;
  update public.myr_products
     set status = v_status,
         reject_reason = case v_decision when 'reject' then v_reason else null end,
         reject_items = case v_decision when 'reject' then v_items else '[]'::jsonb end,
         reviewed_at = now(),
         reviewed_by = p_reviewer
   where id = p.id;
  return jsonb_build_object('ok', true, 'code', p.code, 'status', v_status);
end;
$$;
revoke all on function public.myr_app_admin_review_product(uuid, text, text, uuid, jsonb, integer, text, integer) from public, anon, authenticated;
grant execute on function public.myr_app_admin_review_product(uuid, text, text, uuid, jsonb, integer, text, integer) to service_role;

-- 재고 수정 — 남은 재고를 p_stock 으로(판매 중 · 일시중지 · 이벗 상품코드가 없을 때)
create or replace function public.myr_app_admin_set_stock(p_product_id uuid, p_stock integer)
returns jsonb
language plpgsql
volatile
security definer set search_path = public
as $$
declare
  p        public.myr_products%rowtype;
  v_before integer;
begin
  select * into p from public.myr_products where id = p_product_id and deleted_at is null for update;
  if not found then return jsonb_build_object('ok', false, 'code', 'NOT_FOUND'); end if;
  if not coalesce((public.myr_admin_product_can(p) ->> 'stock')::boolean, false) then
    return jsonb_build_object('ok', false, 'code', 'WRONG_STATUS', 'status', p.status);
  end if;
  if public.myr_product_stock_locked(p) then return jsonb_build_object('ok', false, 'code', 'STOCK_LOCKED'); end if;
  if not public.myr_product_stock_ok(p_stock) then return jsonb_build_object('ok', false, 'code', 'BAD_STOCK', 'max', public.myr_product_stock_max()); end if;
  v_before := public.myr_product_left(p);
  update public.myr_products set stock = public.myr_product_stock_for_left(p, p_stock) where id = p.id returning * into p;
  return jsonb_build_object('ok', true, 'code', p.code, 'before', v_before, 'stock_left', public.myr_product_left(p));
end;
$$;
revoke all on function public.myr_app_admin_set_stock(uuid, integer) from public, anon, authenticated;
grant execute on function public.myr_app_admin_set_stock(uuid, integer) to service_role;

-- 0129 정의 → 심사 N일차 대상은 myr_product_pending(반환 모양 그대로)
create or replace function public.myr_app_seller_products(p_seller uuid)
returns jsonb
language sql
stable
security definer set search_path = public
as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', p.id, 'code', p.code, 'name', p.name, 'status', p.status, 'reject_reason', p.reject_reason, 'reject_items', p.reject_items,
           'category', p.category, 'price', p.price, 'option_count', jsonb_array_length(p.options),
           'stock', p.stock, 'sold_qty', p.sold_qty, 'stock_left', public.myr_product_left(p), 'sold_out', public.myr_product_sold_out(p),
           'editable', public.myr_product_status_editable(p.status), 'approved', public.myr_product_status_approved(p.status),
           'console', public.myr_seller_product_console(p, rv.status),
           'tile', p.tile, 'icon', p.icon, 'thumb_url', p.thumb_url,
           'submitted_at', p.submitted_at, 'reviewed_at', p.reviewed_at, 'created_at', p.created_at, 'updated_at', p.updated_at,
           'review_day', case when public.myr_product_pending(p) then public.myr_review_day(p.submitted_at) end,
           'revision', case when rv.id is null then null
                            else jsonb_build_object('status', rv.status, 'reject_reason', rv.reject_reason, 'reject_items', rv.reject_items, 'submitted_at', rv.submitted_at, 'reviewed_at', rv.reviewed_at,
                                                    'review_day', case when public.myr_revision_pending(rv) then public.myr_review_day(rv.submitted_at) end) end
         ) order by p.updated_at desc, p.created_at desc), '[]'::jsonb)
    from public.myr_products p
    left join lateral public.myr_product_open_revision(p.id) rv on true
   where p.seller_id = p_seller
     and p.deleted_at is null
$$;
revoke all on function public.myr_app_seller_products(uuid) from public, anon, authenticated;
grant execute on function public.myr_app_seller_products(uuid) to service_role;

-- 이벗 상품코드 입력 · 수정 · 지우기(상품 관리 · 판매 중 · 일시중지 — 재고 수정과 같은 버튼 판정 can.stock).
--   비우면 지운다 → 재고 수정 잠금이 풀린다(이벗 코드로 잘못 승인한 상품을 화면에서 되돌리는 길). 주문 등록은 늘 code 라 발주에는 영향이 없다
create or replace function public.myr_app_admin_set_ebut_code(p_product_id uuid, p_code text)
returns jsonb
language plpgsql
volatile
security definer set search_path = public
as $$
declare
  p        public.myr_products%rowtype;
  v_code   text := public.myr_ebut_code_clean(p_code);
  v_before text;
begin
  select * into p from public.myr_products where id = p_product_id and deleted_at is null for update;
  if not found then return jsonb_build_object('ok', false, 'code', 'NOT_FOUND'); end if;
  if not coalesce((public.myr_admin_product_can(p) ->> 'stock')::boolean, false) then
    return jsonb_build_object('ok', false, 'code', 'WRONG_STATUS', 'status', p.status);
  end if;
  if v_code is not null and not public.myr_ebut_code_ok(v_code) then return jsonb_build_object('ok', false, 'code', 'BAD_EBUT_CODE'); end if;
  v_before := public.myr_product_ebut_code(p);
  if v_code is not distinct from v_before then return jsonb_build_object('ok', false, 'code', 'NO_CHANGE'); end if;
  update public.myr_products set ebut_goods_code = v_code where id = p.id returning * into p;
  -- 재고 잠금 · 버튼은 화면이 상세(console)를 다시 읽어 받는다
  return jsonb_build_object('ok', true, 'code', p.code, 'before', v_before, 'ebut_goods_code', public.myr_product_ebut_code(p));
end;
$$;
revoke all on function public.myr_app_admin_set_ebut_code(uuid, text) from public, anon, authenticated;
grant execute on function public.myr_app_admin_set_ebut_code(uuid, text) to service_role;

-- ── 3. 이벗 주문 등록 상품코드 — 늘 우리 code(열린 결정 16) ─────────

-- 0120 정의 → goods_code = p.code(이벗 상품코드는 재고 조회 전용)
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
   where public.myr_ship_status_awaiting_prepare(i.ship_status) and public.myr_line_ship_work(o, i) and o.paid_at < coalesce(p_cutoff, public.myr_prepare_cutoff(now()))
$$;
revoke all on function public.myr_app_admin_prepare_candidates(timestamptz) from public, anon, authenticated;
grant execute on function public.myr_app_admin_prepare_candidates(timestamptz) to service_role;
