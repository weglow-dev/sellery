-- ============================================================
-- 0139 · MYR 이벗 재고 연동(docs/myr-admin-plan.md 열린 결정 16 "재고 연동 방식" · screens §4-2 · §4-4 · 작업 순서 13)
--
--   바인허브 `EbutStockService` 와 같은 기준 — 판매 가능 재고 = 이벗 재고(`Stock/v2/stockstatus` 의 boptcodeQty) − 아직 안 나간 수량(결제 완료 + 배송준비중).
--   바인허브는 이벗 재고를 5분 캐시로 가져온다 — MYR 은 서버리스라 샵 크론(/api/cron/ebut-stock · 5분마다)이 가져와 DB 표에 넣는다.
--   이벗이 응답하지 않으면 표를 그대로 둬 마지막으로 성공한 값을 쓴다(0 으로 바꾸면 전부 품절이 된다).
--   빼는 수량은 판정하는 그 순간 DB 에서 바로 센다(계산 결과를 캐시하지 않는다 — 그 사이 결제가 안 빠져 재고 0 인데 팔리는 일을 막는다).
--   이벗 상품코드가 없는 상품은 지금처럼 운영이 넣은 재고 − 팔린 수량이다.
--   운영이 직접 켜고 끄는 품절은 두지 않는다(시안 · 2026-12-04 — 판매를 멈출 땐 [일시중지]).
--
--   myr_ebut_stock                       이벗 재고(상품코드 · 재고 · 가져온 시각) — 크론이 성공할 때마다 통째로 바꾼다
--   myr_ebut_stock_sync                  마지막으로 성공한 가져오기(시각 · 코드 수) — 한 줄
--   myr_ebut_stock_rows(rows)            받은 목록 → (코드 · 재고) — 숫자가 아니면 0 · 같은 코드는 마지막 값
--   myr_app_ebut_stock_save(rows, code)  크론 · 운영 콘솔 코드 확인이 저장 — 거부 BAD_ROWS · EMPTY(빈 응답으로 전부 품절이 되지 않게)
--                                        code 를 주면 저장한 표에서 그 코드가 있나 · 재고(check) — 코드 정리는 myr_ebut_code_clean · 있나는 myr_ebut_stock_qty(DB 한 곳)
--   myr_ebut_stock_qty(code)             이벗 재고 표에서 그 코드의 재고(없으면 null) — 상품 쪽(myr_product_ebut_qty)과 코드 확인이 같이 쓴다
--   myr_product_ebut_qty(p)              그 상품 이벗 상품코드의 이벗 재고(없으면 null)
--   myr_line_holds_stock(o, i)           재고를 잡고 있는 줄 — 살아 있는 주문(입금 대기 · 결제 완료 · 부분 환불 — myr_order_status_alive)의 남은 수량이 있는 줄(myr_line_live).
--                                        직접 재고의 판매 수량(myr_recalc_product_sold_qty · 0099)과 이벗 재고의 안 나간 수량이 같은 판정을 쓴다(리뷰 2026-12-04 —
--                                        이벗 쪽만 결제된 주문으로 세어, 가상계좌를 받은 입금 대기 주문이 이벗 재고에서 빠지지 않던 것)
--   myr_recalc_product_sold_qty          0099 정의 → myr_line_holds_stock(값 그대로)
--   myr_product_unshipped_qty(p)         아직 안 나간 수량 — 재고를 잡고 있는 줄 중 결제 완료 · 배송준비중(myr_ship_status_unshipped)의 남은 수량(배송 중 · 배송 완료는 이벗 재고에서 이미 빠졌다)
--   myr_product_left(p)                  0096 정의 → 이벗 상품코드가 있으면 이벗 재고 − 아직 안 나간 수량(이벗 재고를 아직 못 가져왔으면 0 — 품절)
--                                        품절(myr_product_sold_out) · 샵 노출 · 장바구니 · 결제 승인(SOLD_OUT) · 운영 콘솔 재고가 모두 이 함수를 거친다(따로 고칠 곳 없음)
--   myr_ebut_stock_state(p)              재고 출처 — none(이벗 코드 없음) · ok(이벗 재고 있음) · missing(이벗에 없는 코드) · unknown(아직 한 번도 못 가져옴)
--   myr_admin_product_row                0129 정의 + ebut_stock(품절일 때 이유 글자)
--   작업 순서 8 에서 이벗에 확인: 재고가 출고 때 줄어드는지(지금 가정 · 바인허브와 같음) · 발주 등록 때 줄어드는지(그러면 배송준비중은 빼지 않는다 — myr_product_unshipped_qty 한 곳).
--   새 RPC 는 service_role 만(anon · authenticated EXECUTE 없음). 재고 표도 service_role 만 — 판매 가능 재고를 부르는 곳은 모두 service_role · 보안 정의 함수다.
-- ============================================================

-- ── 1. 이벗 재고 표 ──────────────────────────────────────

create table if not exists public.myr_ebut_stock (
  code       text        primary key check (code = btrim(code) and code <> '' and char_length(code) <= 100),
  qty        integer     not null,
  fetched_at timestamptz not null default now()
);
comment on table public.myr_ebut_stock is 'MYR 이벗 재고(0139) — 이벗 stockstatus 의 prodCode · boptcodeQty. 크론(5분) · 운영 콘솔 코드 확인이 성공할 때마다 통째로 바꾼다(실패하면 그대로 — 마지막 성공 값)';
alter table public.myr_ebut_stock enable row level security;
revoke all on table public.myr_ebut_stock from public, anon, authenticated;
grant select, insert, update, delete on table public.myr_ebut_stock to service_role;

create table if not exists public.myr_ebut_stock_sync (
  id         boolean     primary key default true check (id),
  fetched_at timestamptz not null,
  codes      integer     not null
);
comment on table public.myr_ebut_stock_sync is 'MYR 이벗 재고 마지막 성공 가져오기(0139) — 한 줄. 이 줄이 있는데 코드가 표에 없으면 "이벗에 없는 코드"';
alter table public.myr_ebut_stock_sync enable row level security;
revoke all on table public.myr_ebut_stock_sync from public, anon, authenticated;
grant select, insert, update on table public.myr_ebut_stock_sync to service_role;

-- 저장 — 받은 목록으로 통째로 바꾼다(같은 코드가 둘이면 마지막 값) · 빈 목록은 저장하지 않는다
create or replace function public.myr_ebut_stock_rows(p_rows jsonb)
returns table (code text, qty integer)
language sql
immutable
as $$
  -- 받은 목록 → (코드 · 재고) — 코드가 비거나 100자를 넘으면 버리고 · 재고가 숫자가 아니면 0(바인허브와 같다) · 같은 코드가 둘이면 마지막 값
  select distinct on (x.code) x.code, x.qty
    from (select btrim(e.r ->> 'code') as code,
                 case when jsonb_typeof(e.r -> 'qty') = 'number' then (e.r ->> 'qty')::numeric::integer else 0 end as qty, e.ord
            from jsonb_array_elements(case when jsonb_typeof(p_rows) = 'array' then p_rows else '[]'::jsonb end) with ordinality as e(r, ord)
           where jsonb_typeof(e.r) = 'object' and nullif(btrim(coalesce(e.r ->> 'code', '')), '') is not null and char_length(btrim(e.r ->> 'code')) <= 100) x
   order by x.code, x.ord desc
$$;
revoke all on function public.myr_ebut_stock_rows(jsonb) from public, anon, authenticated;

-- 이벗 재고 표에서 그 코드의 재고(없으면 null) — 코드는 myr_ebut_code_clean 으로 정리
create or replace function public.myr_ebut_stock_qty(p_code text)
returns integer
language sql
stable
set search_path = public
as $$
  select s.qty from public.myr_ebut_stock s where s.code = public.myr_ebut_code_clean(p_code)
$$;
revoke all on function public.myr_ebut_stock_qty(text) from public, anon, authenticated;

drop function if exists public.myr_app_ebut_stock_save(jsonb);
create or replace function public.myr_app_ebut_stock_save(p_rows jsonb, p_code text default null)
returns jsonb
language plpgsql
volatile
security definer set search_path = public
as $$
declare
  v_n   integer;
  v_qty integer;
begin
  if p_rows is null or jsonb_typeof(p_rows) <> 'array' then return jsonb_build_object('ok', false, 'code', 'BAD_ROWS'); end if;
  select count(*) into v_n from public.myr_ebut_stock_rows(p_rows);
  if v_n = 0 then return jsonb_build_object('ok', false, 'code', 'EMPTY'); end if;
  delete from public.myr_ebut_stock where true;
  insert into public.myr_ebut_stock (code, qty, fetched_at) select r.code, r.qty, now() from public.myr_ebut_stock_rows(p_rows) r;
  insert into public.myr_ebut_stock_sync (id, fetched_at, codes) values (true, now(), v_n)
  on conflict (id) do update set fetched_at = excluded.fetched_at, codes = excluded.codes;
  if public.myr_ebut_code_clean(p_code) is null then return jsonb_build_object('ok', true, 'codes', v_n); end if;
  -- 운영 콘솔이 넣은 코드 — 방금 저장한 표에서 찾는다
  v_qty := public.myr_ebut_stock_qty(p_code);
  return jsonb_build_object('ok', true, 'codes', v_n, 'check', jsonb_build_object('found', v_qty is not null, 'qty', v_qty));
end;
$$;
revoke all on function public.myr_app_ebut_stock_save(jsonb, text) from public, anon, authenticated;
grant execute on function public.myr_app_ebut_stock_save(jsonb, text) to service_role;

-- ── 2. 판정 ──────────────────────────────────────────────

-- 그 상품 이벗 상품코드의 이벗 재고(코드가 없거나 표에 없으면 null)
create or replace function public.myr_product_ebut_qty(p public.myr_products)
returns integer
language sql
stable
set search_path = public
as $$
  select public.myr_ebut_stock_qty(public.myr_product_ebut_code(p))
$$;
revoke all on function public.myr_product_ebut_qty(public.myr_products) from public, anon, authenticated;

-- 재고를 잡고 있는 줄 — 살아 있는 주문(입금 대기 포함)의 남은 수량이 있는 줄
create or replace function public.myr_line_holds_stock(o public.myr_orders, i public.myr_order_items)
returns boolean
language sql
stable
as $$
  select public.myr_order_status_alive(o.status) and public.myr_line_live(i)
$$;
revoke all on function public.myr_line_holds_stock(public.myr_orders, public.myr_order_items) from public, anon, authenticated;

-- 0099 정의 → 재고를 잡고 있는 줄은 myr_line_holds_stock(값 그대로)
create or replace function public.myr_recalc_product_sold_qty(p_product_id uuid)
returns void
language sql
security definer set search_path = public
as $$
  update public.myr_products p
     set sold_qty = coalesce((
       select sum(public.myr_line_left(i))
         from public.myr_order_items i
         join public.myr_orders o on o.id = i.order_id
        where i.product_id = p_product_id
          and public.myr_line_holds_stock(o, i)), 0)
   where p.id = p_product_id
$$;

-- 아직 안 나간 수량 — 재고를 잡고 있는 줄(myr_line_holds_stock · 입금 대기 포함) 중 결제 완료 · 배송준비중(myr_ship_status_unshipped)의 남은 수량(myr_line_left)
create or replace function public.myr_product_unshipped_qty(p public.myr_products)
returns integer
language sql
stable
set search_path = public
as $$
  select coalesce(sum(public.myr_line_left(i)), 0)::integer
    from public.myr_order_items i join public.myr_orders o on o.id = i.order_id
   where i.product_id = p.id and public.myr_line_holds_stock(o, i) and public.myr_ship_status_unshipped(i.ship_status)
$$;
revoke all on function public.myr_product_unshipped_qty(public.myr_products) from public, anon, authenticated;

-- 0096 정의 → 이벗 상품코드가 있으면 이벗 재고 − 아직 안 나간 수량(이벗 재고를 아직 못 가져왔으면 0 — 품절)
create or replace function public.myr_product_left(p public.myr_products)
returns integer
language sql
stable
set search_path = public
as $$
  select case when public.myr_product_ebut_code(p) is null
              then greatest(coalesce(p.stock, 0) - coalesce(p.sold_qty, 0), 0)
              else greatest(coalesce(public.myr_product_ebut_qty(p), 0) - public.myr_product_unshipped_qty(p), 0)
         end
$$;
revoke all on function public.myr_product_left(public.myr_products) from public, anon, authenticated;

-- 재고 출처 — 운영 콘솔 재고 칸의 품절 이유
create or replace function public.myr_ebut_stock_state(p public.myr_products)
returns text
language sql
stable
set search_path = public
as $$
  select case when public.myr_product_ebut_code(p) is null then 'none'
              when public.myr_product_ebut_qty(p) is not null then 'ok'
              when exists (select 1 from public.myr_ebut_stock_sync) then 'missing'
              else 'unknown'
         end
$$;
revoke all on function public.myr_ebut_stock_state(public.myr_products) from public, anon, authenticated;

-- ── 3. 운영 콘솔 응답 ────────────────────────────────────

-- 0129 정의 + ebut_stock(재고 출처 — 품절일 때 이유)
create or replace function public.myr_admin_product_row(p public.myr_products, rv public.myr_product_revisions, s public.sellers, p_now timestamptz default now())
returns jsonb
language sql
stable
as $$
  select jsonb_build_object(
    'id', p.id, 'code', p.code, 'name', p.name, 'status', p.status, 'category', p.category, 'unit', p.unit, 'price', p.price,
    'tile', p.tile, 'icon', p.icon, 'thumb_url', p.thumb_url, 'option_count', jsonb_array_length(p.options),
    'stock', p.stock, 'stock_left', case when public.myr_product_was_approved(p) then public.myr_product_left(p) end, 'sold_out', public.myr_product_sold_out(p), 'sold_qty', p.sold_qty,
    'ebut_goods_code', public.myr_product_ebut_code(p),
    -- 0139: 재고 출처(none · ok · missing · unknown)
    'ebut_stock', public.myr_ebut_stock_state(p),
    'reject_reason', p.reject_reason, 'reject_items', p.reject_items,
    'submitted_at', p.submitted_at, 'reviewed_at', p.reviewed_at, 'created_at', p.created_at, 'updated_at', p.updated_at,
    'seller', jsonb_build_object('id', s.id, 'name', s.name, 'handle', s.handle, 'platform', s.platform, 'avatar_url', s.avatar_url),
    -- 진행 중 공구 할인율 — 판매 중 상품만(목록 "공구 중 N%" 칩)
    'groupbuy_pct', case when public.myr_product_listed(p) then
                      (select g.discount_pct from public.myr_groupbuys g
                        where g.product_id = p.id and public.myr_groupbuy_state(g, p_now) = 'active'
                        order by g.starts_at desc limit 1) end,
    'revision', case when rv.id is null then null
                     else jsonb_build_object('id', rv.id, 'status', rv.status, 'submitted_at', rv.submitted_at, 'reviewed_at', rv.reviewed_at,
                                             'reject_reason', rv.reject_reason, 'reject_items', rv.reject_items) end,
    'console', public.myr_admin_product_console(p, rv, p_now))
$$;
revoke all on function public.myr_admin_product_row(public.myr_products, public.myr_product_revisions, public.sellers, timestamptz) from public, anon, authenticated;
