-- pgTAP — 0139 이벗 재고: 권한 · 저장 RPC 거부 코드 전부 · 받은 목록 읽기 · 판매 가능 재고(이벗 재고 − 안 나간 수량 · 못 가져왔으면 0)
--         · 품절 · 샵 노출이 같은 함수 · 운영 이력 상품(이벗 코드 없음)은 그대로 · 재고 출처(none · ok · missing · unknown) · 운영 콘솔 행
begin;
select plan(35);

-- 권한 — service_role 만
select function_privs_are('public', 'myr_app_ebut_stock_save', '{jsonb,text}'::text[], 'anon', '{}'::text[], 'anon 은 ebut_stock_save 불가');
select function_privs_are('public', 'myr_app_ebut_stock_save', '{jsonb,text}'::text[], 'authenticated', '{}'::text[], 'authenticated 도 ebut_stock_save 불가');
select function_privs_are('public', 'myr_app_ebut_stock_save', '{jsonb,text}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 ebut_stock_save 가능');
select table_privs_are('public', 'myr_ebut_stock', 'authenticated', '{}'::text[], 'authenticated 는 이벗 재고 표 불가');
select table_privs_are('public', 'myr_ebut_stock_sync', 'anon', '{}'::text[], 'anon 은 가져오기 기록 표 불가');

-- 처음 상태(이 트랜잭션 안에서만 비운다)
delete from public.myr_ebut_stock where true;
delete from public.myr_ebut_stock_sync where true;

-- 픽스처: e 이벗 코드 상품 · m 운영 재고 상품 · x 이벗에 없는 코드 상품
insert into public.sellers (id, name, handle, platform, active) values ('00000000-0000-4000-8000-0000000021e1', '재고 민지', '@pgtap.ebs', 'instagram', true);
insert into public.myr_products (id, code, seller_id, category, name, price, stock, sold_qty, status, icon, ebut_goods_code)
values ('00000000-0000-4000-8000-0000000021f1', 'pgtap-ebs-e', '00000000-0000-4000-8000-0000000021e1', 'diet', '이벗 젤리', 30000, 999, 0, 'listed', 'grape', 'EBS-1'),
       ('00000000-0000-4000-8000-0000000021f2', 'pgtap-ebs-m', '00000000-0000-4000-8000-0000000021e1', 'diet', '운영 젤리', 30000, 5, 2, 'listed', 'grape', null),
       ('00000000-0000-4000-8000-0000000021f3', 'pgtap-ebs-x', '00000000-0000-4000-8000-0000000021e1', 'diet', '없는 코드', 30000, 999, 0, 'listed', 'grape', 'EBS-NONE');
create or replace function pg_temp.p(c text) returns public.myr_products language sql as $$ select * from public.myr_products where code = c $$;
create or replace function pg_temp.s() returns public.sellers language sql as $$ select * from public.sellers where handle = '@pgtap.ebs' $$;
create or replace function pg_temp.left(c text) returns integer language sql as $$ select public.myr_product_left(pg_temp.p(c)) $$;

-- 아직 한 번도 못 가져옴 — 품절(모르는 재고로 팔지 않는다) · 이유 unknown
select is(pg_temp.left('pgtap-ebs-e'), 0, '이벗 재고 확인 전 — 0(품절)');
select is(public.myr_product_available(pg_temp.p('pgtap-ebs-e'), pg_temp.s()), false, '샵 노출 · 결제도 같은 함수 — 팔지 않는다');
select is(public.myr_ebut_stock_state(pg_temp.p('pgtap-ebs-e')), 'unknown', '재고 출처 — 아직 못 가져옴');
select is(pg_temp.left('pgtap-ebs-m'), 3, '이벗 코드 없는 상품 — 운영 재고 − 팔린 수량 그대로');
select is(public.myr_ebut_stock_state(pg_temp.p('pgtap-ebs-m')), 'none', '재고 출처 — 이벗 코드 없음');

-- 받은 목록 읽기 · 저장 거부
select is((select jsonb_agg(jsonb_build_array(code, qty) order by code) from public.myr_ebut_stock_rows('[{"code":" A1 ","qty":3},{"code":"A1","qty":"x"},{"code":"","qty":9},{"code":"B2","qty":4.0},"x"]')),
          '[["A1", 0], ["B2", 4]]'::jsonb, '목록 — 앞뒤 공백 · 숫자가 아니면 0 · 빈 코드 버림 · 같은 코드는 마지막 값');
select is(public.myr_app_ebut_stock_save('{"code":"A1"}'), '{"ok": false, "code": "BAD_ROWS"}'::jsonb, '배열이 아님 — BAD_ROWS');
select is(public.myr_app_ebut_stock_save('[]'), '{"ok": false, "code": "EMPTY"}'::jsonb, '빈 목록 — EMPTY(전부 품절이 되지 않게)');
select is(public.myr_app_ebut_stock_save('[{"code":"","qty":1}]'), '{"ok": false, "code": "EMPTY"}'::jsonb, '쓸 줄이 없음 — EMPTY');
select is((select count(*)::int from public.myr_ebut_stock_sync), 0, '거절은 저장 없음');

-- 저장 — 통째로 바꾼다
select is(public.myr_app_ebut_stock_save('[{"code":"EBS-1","qty":10},{"code":"OLD","qty":5}]'), '{"ok": true, "codes": 2}'::jsonb, '저장');
select is(public.myr_app_ebut_stock_save('[{"code":"EBS-1","qty":10},{"code":"OTHER","qty":7}]') ->> 'codes', '2', '다시 저장');
select is((select array_agg(code order by code) from public.myr_ebut_stock), array['EBS-1', 'OTHER'], '통째로 바뀐다(OLD 없음)');
select is(pg_temp.left('pgtap-ebs-e'), 10, '이벗 재고 10 · 안 나간 수량 0');
select is(public.myr_app_ebut_stock_save('[{"code":"EBS-1","qty":10},{"code":"OTHER","qty":7}]', '  OTHER ') -> 'check', '{"qty": 7, "found": true}'::jsonb, '코드 확인 — 저장한 표에서 찾는다(앞뒤 공백 정리)');
select is(public.myr_app_ebut_stock_save('[{"code":"EBS-1","qty":10},{"code":"OTHER","qty":7}]', 'NOPE') -> 'check', '{"qty": null, "found": false}'::jsonb, '코드 확인 — 없는 코드');
select is(public.myr_app_ebut_stock_save('[{"code":"EBS-1","qty":10},{"code":"OTHER","qty":7}]', '   ') ? 'check', false, '코드가 비면 확인 없음');
select is(public.myr_ebut_stock_state(pg_temp.p('pgtap-ebs-e')), 'ok', '재고 출처 — 이벗 재고 있음');
select is(public.myr_ebut_stock_state(pg_temp.p('pgtap-ebs-x')), 'missing', '재고 출처 — 이벗에 없는 코드');
select is(pg_temp.left('pgtap-ebs-x'), 0, '이벗에 없는 코드 — 0(품절)');

-- 안 나간 수량 — 결제된 주문의 결제 완료 · 배송준비중 줄의 남은 수량만
insert into public.myr_orders (id, code, status, paid_at, created_at, buyer_name, shipping, order_name, items_amount)
values ('00000000-0000-4000-8000-0000000021b1', 'pgtap-ebs-1', 'PAID', now(), now(), '가', '{}', 'a', 0),
       ('00000000-0000-4000-8000-0000000021b2', 'pgtap-ebs-2', 'WAITING_DEPOSIT', null, now(), '나', '{}', 'b', 0),
       ('00000000-0000-4000-8000-0000000021b3', 'pgtap-ebs-3', 'REFUNDED', now(), now(), '다', '{}', 'c', 0);
insert into public.myr_order_items (order_id, product_id, seller_id, product_name, option_name, qty, refunded_qty, unit_price, ship_status)
values ('00000000-0000-4000-8000-0000000021b1', '00000000-0000-4000-8000-0000000021f1', '00000000-0000-4000-8000-0000000021e1', '이벗 젤리', '', 2, 0, 1000, 'PAID'),
       ('00000000-0000-4000-8000-0000000021b1', '00000000-0000-4000-8000-0000000021f1', '00000000-0000-4000-8000-0000000021e1', '이벗 젤리', '맛2', 3, 1, 1000, 'PREPARING'),
       ('00000000-0000-4000-8000-0000000021b1', '00000000-0000-4000-8000-0000000021f1', '00000000-0000-4000-8000-0000000021e1', '이벗 젤리', '맛3', 4, 0, 1000, 'SHIPPING'),
       ('00000000-0000-4000-8000-0000000021b1', '00000000-0000-4000-8000-0000000021f1', '00000000-0000-4000-8000-0000000021e1', '이벗 젤리', '맛4', 1, 0, 1000, 'DELIVERED'),
       ('00000000-0000-4000-8000-0000000021b2', '00000000-0000-4000-8000-0000000021f1', '00000000-0000-4000-8000-0000000021e1', '이벗 젤리', '', 5, 0, 1000, 'PAID'),
       ('00000000-0000-4000-8000-0000000021b3', '00000000-0000-4000-8000-0000000021f1', '00000000-0000-4000-8000-0000000021e1', '이벗 젤리', '', 6, 6, 1000, 'PAID');
select is(public.myr_product_unshipped_qty(pg_temp.p('pgtap-ebs-e')), 9, '안 나간 수량 — 결제 완료 2 + 배송준비중 남은 2(환불 1 뺌) + 입금 대기 5 · 배송 중 · 배송 완료 · 환불 주문은 빼지 않음');
select is(pg_temp.left('pgtap-ebs-e'), 1, '판매 가능 = 이벗 재고 10 − 안 나간 9');
select is(public.myr_product_sold_out(pg_temp.p('pgtap-ebs-e')), false, '품절 아님');
select is(public.myr_app_ebut_stock_save('[{"code":"EBS-1","qty":3}]') ->> 'ok', 'true', '이벗 재고가 3 으로 줄어듦');
select is(pg_temp.left('pgtap-ebs-e'), 0, '이벗 재고 3 − 안 나간 9 → 0(음수 아님)');
select is(public.myr_product_sold_out(pg_temp.p('pgtap-ebs-e')), true, '품절 — 같은 함수');

-- 리뷰 재현(2026-12-04) — 재고 1개인 직접 재고 상품 · 이벗 상품에 같은 입금 대기 주문(1개씩) → 둘 다 0(품절)으로 같게
insert into public.myr_products (id, code, seller_id, category, name, price, stock, sold_qty, status, icon, ebut_goods_code)
values ('00000000-0000-4000-8000-0000000021f4', 'pgtap-ebs-m1', '00000000-0000-4000-8000-0000000021e1', 'diet', '직접 1개', 30000, 1, 0, 'listed', 'grape', null),
       ('00000000-0000-4000-8000-0000000021f5', 'pgtap-ebs-e1', '00000000-0000-4000-8000-0000000021e1', 'diet', '이벗 1개', 30000, 0, 0, 'listed', 'grape', 'EBS-ONE');
select public.myr_app_ebut_stock_save('[{"code":"EBS-1","qty":3},{"code":"EBS-ONE","qty":1}]');
insert into public.myr_order_items (order_id, product_id, seller_id, product_name, option_name, qty, refunded_qty, unit_price, ship_status)
values ('00000000-0000-4000-8000-0000000021b2', '00000000-0000-4000-8000-0000000021f4', '00000000-0000-4000-8000-0000000021e1', '직접 1개', '', 1, 0, 1000, 'PAID'),
       ('00000000-0000-4000-8000-0000000021b2', '00000000-0000-4000-8000-0000000021f5', '00000000-0000-4000-8000-0000000021e1', '이벗 1개', '', 1, 0, 1000, 'PAID');
select public.myr_recalc_product_sold_qty('00000000-0000-4000-8000-0000000021f4');
select is(pg_temp.left('pgtap-ebs-m1'), 0, '직접 재고 — 입금 대기 주문이 재고를 잡는다(0 · 품절)');
select is(pg_temp.left('pgtap-ebs-e1'), 0, '이벗 재고 — 같은 기준으로 잡는다(0 · 품절)');
select is(public.myr_line_holds_stock((select o from public.myr_orders o where o.code = 'pgtap-ebs-3'), (select i from public.myr_order_items i where i.order_id = '00000000-0000-4000-8000-0000000021b3' limit 1)), false, '환불된 주문은 재고를 잡지 않는다');

-- 운영 콘솔 행 — 재고 출처
select is(public.myr_app_admin_product('00000000-0000-4000-8000-0000000021f3') -> 'row' ->> 'ebut_stock', 'missing', '운영 콘솔 행 — 이벗에 없는 코드');

select * from finish();
rollback;
