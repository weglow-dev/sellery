-- ============================================================
-- 0141 · MYR 이벗 재고 — 표 하나로(0139 정리 · 2026-12-04 결정)
--
--   0139 는 "마지막으로 성공한 가져오기"를 따로 한 줄 표(myr_ebut_stock_sync)에 남겨, 재고 출처가 "이벗에 없는 코드"(missing)인지
--   "아직 한 번도 못 가져옴"(unknown)인지를 가렸다. 그런데 재고 저장(myr_app_ebut_stock_save)은 빈 목록이면 저장하지 않고(EMPTY)
--   저장할 때는 재고 표를 통째로 바꾸며, 그 밖에 재고 표를 지우는 곳이 없다 — 재고 표에 줄이 하나라도 있으면 한 번이라도 성공한 것과 같다.
--   가져온 시각은 재고 표 각 줄(fetched_at)에, 코드 수는 줄 수로 안다 → myr_ebut_stock 하나만 쓴다(결과 그대로).
--
--   myr_ebut_stock_state(p)              0139 정의 → missing 은 "재고 표에 줄이 있는데 그 코드만 없음"(sync 표 대신 재고 표)
--   myr_app_ebut_stock_save(rows, code)  0139 정의 → sync 표 쓰기를 뺀다(나머지 · 응답 그대로)
--   myr_ebut_stock_sync                  지운다
-- ============================================================

create or replace function public.myr_ebut_stock_state(p public.myr_products)
returns text
language sql
stable
set search_path = public
as $$
  select case when public.myr_product_ebut_code(p) is null then 'none'
              when public.myr_product_ebut_qty(p) is not null then 'ok'
              -- 재고 표에 줄이 있다 = 한 번이라도 성공적으로 가져왔다(저장은 빈 목록을 받지 않고 통째로 바꾼다)
              when exists (select 1 from public.myr_ebut_stock) then 'missing'
              else 'unknown'
         end
$$;
revoke all on function public.myr_ebut_stock_state(public.myr_products) from public, anon, authenticated;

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
  if public.myr_ebut_code_clean(p_code) is null then return jsonb_build_object('ok', true, 'codes', v_n); end if;
  -- 운영 콘솔이 넣은 코드 — 방금 저장한 표에서 찾는다
  v_qty := public.myr_ebut_stock_qty(p_code);
  return jsonb_build_object('ok', true, 'codes', v_n, 'check', jsonb_build_object('found', v_qty is not null, 'qty', v_qty));
end;
$$;
revoke all on function public.myr_app_ebut_stock_save(jsonb, text) from public, anon, authenticated;
grant execute on function public.myr_app_ebut_stock_save(jsonb, text) to service_role;

drop table if exists public.myr_ebut_stock_sync;
