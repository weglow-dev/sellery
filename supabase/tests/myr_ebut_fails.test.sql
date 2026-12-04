-- pgTAP — 0138 이벗 발주 · 송장 수집 실패: 권한 · 기록 RPC 거부 코드 전부 · 판정(아직 실패한 줄 · 저절로 풀림 · 가장 최근 기록)
--         · 운영 콘솔 응답(목록 칩 · 상세 · 홈 숫자 · 처리 이력) · 발주할 줄 판정(prepare_candidates · mark_prepared 값 그대로)
begin;
select plan(43);

-- 권한 — service_role 만
select function_privs_are('public', 'myr_app_ebut_fail_record', '{uuid,text,uuid[],text,integer}'::text[], 'anon', '{}'::text[], 'anon 은 fail_record 불가');
select function_privs_are('public', 'myr_app_ebut_fail_record', '{uuid,text,uuid[],text,integer}'::text[], 'authenticated', '{}'::text[], 'authenticated 도 fail_record 불가');
select function_privs_are('public', 'myr_app_ebut_fail_record', '{uuid,text,uuid[],text,integer}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 fail_record 가능');
select function_privs_are('public', 'myr_order_ebut_fail', '{myr_orders}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 order_ebut_fail 불가');
select function_privs_are('public', 'myr_app_admin_ebut_checked', '{uuid[]}'::text[], 'anon', '{}'::text[], 'anon 은 ebut_checked 불가');
select function_privs_are('public', 'myr_app_admin_ebut_checked', '{uuid[]}'::text[], 'authenticated', '{}'::text[], 'authenticated 도 ebut_checked 불가');
select function_privs_are('public', 'myr_app_admin_ebut_checked', '{uuid[]}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 ebut_checked 가능');
select table_privs_are('public', 'myr_ebut_fails', 'authenticated', '{}'::text[], 'authenticated 는 실패 기록 표 불가');
select table_privs_are('public', 'myr_ebut_fails', 'anon', '{}'::text[], 'anon 도 실패 기록 표 불가');

-- 픽스처: a 결제 완료 두 줄(발주 실패) · b 배송준비중(송장 수집 실패) · c 배송 중(송장 수집 실패여도 표시 안 함) · z 다른 주문
insert into public.sellers (id, name, handle, platform, active) values ('00000000-0000-4000-8000-0000000020e1', '이벗 민지', '@pgtap.ebf', 'instagram', true);
insert into public.myr_products (id, code, seller_id, category, name, price, stock, status, icon)
values ('00000000-0000-4000-8000-0000000020f1', 'pgtap-ebf-a', '00000000-0000-4000-8000-0000000020e1', 'diet', '이벗 젤리', 30000, 100, 'listed', 'grape'),
       ('00000000-0000-4000-8000-0000000020f2', 'pgtap-ebf-b', '00000000-0000-4000-8000-0000000020e1', 'diet', '이벗 스틱', 20000, 100, 'listed', 'lemon');
insert into public.myr_orders (id, code, status, paid_at, created_at, buyer_name, shipping, order_name, items_amount)
values ('00000000-0000-4000-8000-0000000020b1', 'pgtap-ebf-a', 'PAID', now() - interval '1 day', now() - interval '1 day', '강수아', '{}', 'a', 50000),
       ('00000000-0000-4000-8000-0000000020b2', 'pgtap-ebf-b', 'PAID', now() - interval '2 days', now() - interval '2 days', '문재호', '{}', 'b', 30000),
       ('00000000-0000-4000-8000-0000000020b3', 'pgtap-ebf-c', 'PAID', now() - interval '3 days', now() - interval '3 days', '오지수', '{}', 'c', 30000),
       ('00000000-0000-4000-8000-0000000020b9', 'pgtap-ebf-z', 'PAID', now() - interval '1 day', now() - interval '1 day', '한민지', '{}', 'z', 30000);
insert into public.myr_order_items (id, order_id, product_id, seller_id, product_name, option_name, qty, unit_price, ship_status, ebut_registered_at, courier, tracking_no, shipped_at)
values ('00000000-0000-4000-8000-0000000020c1', '00000000-0000-4000-8000-0000000020b1', '00000000-0000-4000-8000-0000000020f1', '00000000-0000-4000-8000-0000000020e1', '이벗 젤리', '포도', 1, 30000, 'PAID', null, null, null, null),
       ('00000000-0000-4000-8000-0000000020c2', '00000000-0000-4000-8000-0000000020b1', '00000000-0000-4000-8000-0000000020f2', '00000000-0000-4000-8000-0000000020e1', '이벗 스틱', '', 1, 20000, 'PAID', null, null, null, null),
       ('00000000-0000-4000-8000-0000000020c3', '00000000-0000-4000-8000-0000000020b2', '00000000-0000-4000-8000-0000000020f1', '00000000-0000-4000-8000-0000000020e1', '이벗 젤리', '', 1, 30000, 'PREPARING', now() - interval '1 day', null, null, null),
       ('00000000-0000-4000-8000-0000000020c4', '00000000-0000-4000-8000-0000000020b3', '00000000-0000-4000-8000-0000000020f1', '00000000-0000-4000-8000-0000000020e1', '이벗 젤리', '', 1, 30000, 'SHIPPING', now() - interval '2 days', 'CJ대한통운', '555566667777', now() - interval '1 day'),
       ('00000000-0000-4000-8000-0000000020c9', '00000000-0000-4000-8000-0000000020b9', '00000000-0000-4000-8000-0000000020f1', '00000000-0000-4000-8000-0000000020e1', '이벗 젤리', '', 1, 30000, 'PAID', null, null, null, null);

create or replace function pg_temp.o(c text) returns public.myr_orders language sql as $$ select * from public.myr_orders where code = c $$;
create or replace function pg_temp.fail(c text) returns jsonb language sql as $$ select public.myr_order_ebut_fail(pg_temp.o(c)) $$;
create temp table _cnt as select (public.myr_app_admin_order_counts() ->> 'ebut_fail')::int as n;

-- 기록 칸 규칙(표 제약과 기록 RPC 가 같은 함수)
select is(array[public.myr_ebut_fail_kind_ok('prepare'), public.myr_ebut_fail_kind_ok('sync'), public.myr_ebut_fail_kind_ok('stock'), public.myr_ebut_fail_kind_ok(null)], array[true, true, false, false], '종류 — prepare · sync 만');
select is(array[public.myr_ebut_fail_reason('  '), public.myr_ebut_fail_reason(null), public.myr_ebut_fail_reason(' 이유 '), char_length(public.myr_ebut_fail_reason(repeat('가', 320)))::text], array[null, null, '이유', '300'], '이유 — 앞뒤 공백 · 빈 값 null · 300자');
select is(array[public.myr_ebut_fail_tries(null), public.myr_ebut_fail_tries(0), public.myr_ebut_fail_tries(3), public.myr_ebut_fail_tries(99)], array[3, 1, 3, 10], '시도 수 — 1~10 · 없으면 3');

-- 기록 RPC 거부 코드
select is(public.myr_app_ebut_fail_record('00000000-0000-4000-8000-0000000020b1', 'stock', '{00000000-0000-4000-8000-0000000020c1}', '이유'), '{"ok": false, "code": "BAD_KIND"}'::jsonb, '모르는 종류 — BAD_KIND');
select is(public.myr_app_ebut_fail_record('00000000-0000-4000-8000-0000000020ff', 'prepare', '{00000000-0000-4000-8000-0000000020c1}', '이유'), '{"ok": false, "code": "NOT_FOUND"}'::jsonb, '없는 주문 — NOT_FOUND');
select is(public.myr_app_ebut_fail_record('00000000-0000-4000-8000-0000000020b1', 'prepare', '{00000000-0000-4000-8000-0000000020c9}', '이유'), '{"ok": false, "code": "NO_ITEMS"}'::jsonb, '다른 주문의 줄 — NO_ITEMS');
select is(public.myr_app_ebut_fail_record('00000000-0000-4000-8000-0000000020b1', 'prepare', '{}', '이유'), '{"ok": false, "code": "NO_ITEMS"}'::jsonb, '줄 없음 — NO_ITEMS');
select is((select count(*)::int from public.myr_ebut_fails where order_id in (select id from public.myr_orders where code like 'pgtap-ebf-%')), 0, '거절은 기록 없음');

-- 발주 실패 — 두 줄 · 다른 주문 줄 id 는 버린다 · 이유 300자 · 시도 수 범위
select is(public.myr_app_ebut_fail_record('00000000-0000-4000-8000-0000000020b1', 'prepare',
            '{00000000-0000-4000-8000-0000000020c1,00000000-0000-4000-8000-0000000020c2,00000000-0000-4000-8000-0000000020c9}', '  ' || repeat('가', 320), 99) ->> 'items', '2', '발주 실패 기록 — 이 주문의 두 줄만');
select is((select array[char_length(reason), tries] from public.myr_ebut_fails where order_id = '00000000-0000-4000-8000-0000000020b1'), array[300, 10], '이유는 300자까지 · 시도 수는 10 까지');
select is(pg_temp.fail('pgtap-ebf-a') -> 'items', '[{"id": "00000000-0000-4000-8000-0000000020c1", "code": "pgtap-ebf-a", "name": "이벗 젤리", "option": "포도"},
                                                   {"id": "00000000-0000-4000-8000-0000000020c2", "code": "pgtap-ebf-b", "name": "이벗 스틱", "option": ""}]'::jsonb,
          '판정 — 아직 실패한 줄마다 상품명 · 옵션 · 우리 상품코드');
select is(pg_temp.fail('pgtap-ebf-a') ->> 'kind', 'prepare', '판정 — 종류 prepare');
select is(public.myr_admin_order_console(pg_temp.o('pgtap-ebf-a')) ->> 'ebut_fail', 'prepare', '목록 줄 칩 — 같은 판정');
select is(public.myr_app_admin_order('pgtap-ebf-a') -> 'ebut_fail', pg_temp.fail('pgtap-ebf-a'), '상세 — 같은 판정');
select is((select e -> 'detail' ->> 'kind' from jsonb_array_elements(public.myr_app_admin_order('pgtap-ebf-a') -> 'log') e where e ->> 'action' = 'ebut_fail'), 'prepare', '처리 이력 — 이벗 실패 줄');

-- 송장 수집 실패 — 배송준비중은 표시 · 배송 중은 표시 안 함(배송 완료 예외가 잡는다)
select is(public.myr_app_ebut_fail_record('00000000-0000-4000-8000-0000000020b2', 'sync', '{00000000-0000-4000-8000-0000000020c3}', 'HTTP 500') ->> 'ok', 'true', '송장 수집 실패 기록(배송준비중)');
select is(pg_temp.fail('pgtap-ebf-b') ->> 'kind', 'sync', '배송준비중 줄 — 송장 수집 실패');
select is(public.myr_app_ebut_fail_record('00000000-0000-4000-8000-0000000020b3', 'sync', '{00000000-0000-4000-8000-0000000020c4}', 'HTTP 500') ->> 'ok', 'true', '송장 수집 실패 기록(배송 중)');
select is(pg_temp.fail('pgtap-ebf-c'), null, '배송 중 줄 — 표시 안 함');
select is((public.myr_app_admin_order_counts() ->> 'ebut_fail')::int - (select n from _cnt), 2, '홈 숫자 — 발주 실패 + 송장 수집 실패(배송 중 제외)');

-- 저절로 풀림 — 다음 발주 성공(한 줄씩) · 송장이 들어옴 · 환불
select is(public.myr_app_admin_mark_prepared('{00000000-0000-4000-8000-0000000020c1}', true) ->> 'count', '1', '다음 발주 — 한 줄 성공');
select is(jsonb_array_length(pg_temp.fail('pgtap-ebf-a') -> 'items'), 1, '남은 한 줄만 실패');
select is(public.myr_app_admin_mark_prepared('{00000000-0000-4000-8000-0000000020c2}', true) ->> 'count', '1', '다음 발주 — 나머지 줄 성공');
select is(pg_temp.fail('pgtap-ebf-a'), null, '모두 발주되면 풀린다');
select is(public.myr_admin_order_console(pg_temp.o('pgtap-ebf-a')) ->> 'ebut_fail', null, '목록 칩도 사라진다');
-- 그 뒤 송장 수집이 실패하면 — 가장 최근 기록(송장 수집)으로
select is(public.myr_app_ebut_fail_record('00000000-0000-4000-8000-0000000020b1', 'sync', '{00000000-0000-4000-8000-0000000020c1}', '이벗 응답 시간 초과') ->> 'ok', 'true', '발주된 뒤 송장 수집 실패');
select is(pg_temp.fail('pgtap-ebf-a') ->> 'reason', '이벗 응답 시간 초과', '가장 최근 기록 — 송장 수집 실패 · 이유');
-- 다음 수집이 성공했지만 이벗이 아직 출고 전(송장 없음 · 줄은 배송준비중 그대로) — 지난 실패는 풀린다(리뷰 2026-12-04)
update public.myr_ebut_fails set created_at = now() - interval '1 day' where order_id = '00000000-0000-4000-8000-0000000020b1' and kind = 'sync';
select is(public.myr_app_admin_ebut_checked('{00000000-0000-4000-8000-0000000020c1,00000000-0000-4000-8000-0000000020c9}'), 1, '조회 성공 시각 — 이벗에 발주된 줄만');
select is(pg_temp.fail('pgtap-ebf-a'), null, '다음 수집 성공 — 송장이 없어도 송장 수집 실패가 풀린다');
select is((select ship_status from public.myr_order_items where id = '00000000-0000-4000-8000-0000000020c1'), 'PREPARING', '줄은 배송준비중 그대로(출고 전)');
select is(public.myr_app_ebut_fail_record('00000000-0000-4000-8000-0000000020b1', 'sync', '{00000000-0000-4000-8000-0000000020c1}', '이벗 서버 오류(HTTP 502)') ->> 'ok', 'true', '그 뒤 다시 실패');
select is(pg_temp.fail('pgtap-ebf-a') ->> 'reason', '이벗 서버 오류(HTTP 502)', '조회 성공보다 뒤의 실패는 다시 보인다');
update public.myr_order_items set ship_status = 'SHIPPING', courier = 'CJ대한통운', tracking_no = '999900001111', shipped_at = now() where id = '00000000-0000-4000-8000-0000000020c3';
select is(pg_temp.fail('pgtap-ebf-b'), null, '송장이 들어오면 풀린다');
update public.myr_orders set status = 'REFUNDED' where code = 'pgtap-ebf-a';
select is(pg_temp.fail('pgtap-ebf-a'), null, '환불된 주문은 풀린다');

select * from finish();
rollback;
