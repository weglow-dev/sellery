-- pgTAP — 0130 운영 콘솔 상품 검수 쓰기: 권한 · 새 판정 함수 · 버튼 판정 · 승인 RPC 거부 코드 전부 · 승인(처음 재고 · 이벗 상품코드 · 제조금액) · 원장 거절 시 되돌림
--         · 반려 · 일시중지 · 다시 판매 · 판매 종료 · 재고 수정 · 이벗 주문 등록 상품코드
begin;
select plan(73);

-- 권한 — service_role 만
select function_privs_are('public', 'myr_app_admin_review_product', '{uuid,text,text,uuid,jsonb,integer,text,integer}'::text[], 'anon', '{}'::text[], 'anon 은 review_product 불가');
select function_privs_are('public', 'myr_app_admin_review_product', '{uuid,text,text,uuid,jsonb,integer,text,integer}'::text[], 'authenticated', '{}'::text[], 'authenticated 도 review_product 불가');
select function_privs_are('public', 'myr_app_admin_review_product', '{uuid,text,text,uuid,jsonb,integer,text,integer}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 review_product 가능');
select function_privs_are('public', 'myr_app_admin_set_stock', '{uuid,integer,uuid}'::text[], 'anon', '{}'::text[], 'anon 은 set_stock 불가');
select function_privs_are('public', 'myr_app_admin_set_stock', '{uuid,integer,uuid}'::text[], 'authenticated', '{}'::text[], 'authenticated 도 set_stock 불가');
select function_privs_are('public', 'myr_app_admin_set_stock', '{uuid,integer,uuid}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 set_stock 가능');

-- 새 판정 함수
select is(public.myr_ebut_code_clean('  EB2048101 '), 'EB2048101', '이벗 코드 정리 — 앞뒤 공백을 뺀다');
select is(public.myr_ebut_code_clean('   '), null, '공백만이면 없음');
select ok(public.myr_ebut_code_ok('EB-2048_101a'), '영문 · 숫자 · - · _ 는 된다');
select ok(not public.myr_ebut_code_ok('EB 2048'), '가운데 공백은 안 된다');
select ok(not public.myr_ebut_code_ok(repeat('A', 41)), '41자는 안 된다');
select ok(not public.myr_ebut_code_ok(null), '없으면 형식 통과 아님');
select is(public.myr_product_stock_max(), 99999, '재고 한도 99,999');
select ok(public.myr_product_stock_ok(0), '재고 0 은 된다(품절로 보인다)');
select ok(public.myr_product_stock_ok(99999), '한도까지 된다');
select ok(not public.myr_product_stock_ok(100000), '한도를 넘으면 안 된다');
select ok(not public.myr_product_stock_ok(-1), '음수는 안 된다');
select ok(not public.myr_product_stock_ok(null), '없으면 안 된다');

-- 픽스처
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values ('00000000-0000-4000-8000-0000000013a1', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'pgtap-adm-write@myr.test', '', now(), '{"provider":"email","providers":["email"]}', '{}', now(), now());
insert into public.sellers (id, name, handle, platform, active)
values ('00000000-0000-4000-8000-0000000013e1', '검수 쓰기', '@pgtap.admw', 'instagram', true);
insert into public.myr_products (id, code, seller_id, category, name, price, options, stock, sold_qty, status, ebut_goods_code, submitted_at)
values ('00000000-0000-4000-8000-0000000013f1', 'pgtap-admw-stock',   '00000000-0000-4000-8000-0000000013e1', 'diet', '재고로 승인',     30000, '[]', 0, 0, 'pending', null, now()),
       ('00000000-0000-4000-8000-0000000013f2', 'pgtap-admw-ebut',    '00000000-0000-4000-8000-0000000013e1', 'diet', '이벗 코드로 승인', 30000, '[]', 0, 0, 'pending', null, now()),
       ('00000000-0000-4000-8000-0000000013f3', 'pgtap-admw-reject',  '00000000-0000-4000-8000-0000000013e1', 'diet', '반려',            30000, '[]', 0, 0, 'pending', null, now()),
       ('00000000-0000-4000-8000-0000000013f4', 'pgtap-admw-live',    '00000000-0000-4000-8000-0000000013e1', 'diet', '판매 중',         30000, '[]', 10, 3, 'listed', null, now()),
       ('00000000-0000-4000-8000-0000000013f5', 'pgtap-admw-paused',  '00000000-0000-4000-8000-0000000013e1', 'diet', '일시중지',        30000, '[]', 10, 0, 'paused', null, now()),
       ('00000000-0000-4000-8000-0000000013f6', 'pgtap-admw-locked',  '00000000-0000-4000-8000-0000000013e1', 'diet', '이벗 연동',       30000, '[]', 10, 0, 'listed', 'EB-9', now()),
       ('00000000-0000-4000-8000-0000000013f7', 'pgtap-admw-badmfg',  '00000000-0000-4000-8000-0000000013e1', 'diet', '원장 거절',       30000, '[]', 0, 0, 'pending', null, now());

-- 버튼 판정 — 신규 심사는 review 만
select is(public.myr_admin_product_can(p), '{"end": false, "pause": false, "stock": false, "resume": false, "review": true}'::jsonb, '신규 심사 버튼 — 승인 · 반려만')
  from public.myr_products p where p.id = '00000000-0000-4000-8000-0000000013f1';

-- 승인 RPC 거부 코드
select is(public.myr_app_admin_review_product('00000000-0000-4000-8000-0000000013f3', 'bogus'), '{"ok": false, "code": "BAD_DECISION"}'::jsonb, '모르는 결정 BAD_DECISION');
select is(public.myr_app_admin_review_product('00000000-0000-4000-8000-0000000013ff', 'approve', null, null, null, 1), '{"ok": false, "code": "NOT_FOUND"}'::jsonb, '없는 상품 NOT_FOUND');
select is(public.myr_app_admin_review_product('00000000-0000-4000-8000-0000000013f4', 'approve', null, null, null, 1), '{"ok": false, "code": "WRONG_STATUS", "status": "listed"}'::jsonb, '판매 중은 승인 WRONG_STATUS');
select is(public.myr_app_admin_review_product('00000000-0000-4000-8000-0000000013f4', 'reject', '사유') ->> 'code', 'WRONG_STATUS', '판매 중은 반려 WRONG_STATUS');
select is(public.myr_app_admin_review_product('00000000-0000-4000-8000-0000000013f4', 'resume') ->> 'code', 'WRONG_STATUS', '판매 중은 다시 판매 WRONG_STATUS');
select is(public.myr_app_admin_review_product('00000000-0000-4000-8000-0000000013f5', 'pause') ->> 'code', 'WRONG_STATUS', '일시중지는 일시중지 WRONG_STATUS');
select is(public.myr_app_admin_review_product('00000000-0000-4000-8000-0000000013f3', 'reject', '  ', null, '[]') ->> 'code', 'REASON_REQUIRED', '반려는 사유 또는 의견 필수');
select is(public.myr_app_admin_review_product('00000000-0000-4000-8000-0000000013f3', 'approve', null, null, null, null, '   '), '{"ok": false, "code": "STOCK_REQUIRED"}'::jsonb, '이벗 코드도 재고도 없으면 STOCK_REQUIRED');
select is(public.myr_app_admin_review_product('00000000-0000-4000-8000-0000000013f3', 'approve', null, null, null, 100000), '{"ok": false, "code": "BAD_STOCK", "max": 99999}'::jsonb, '한도를 넘는 재고 BAD_STOCK + max');
select is(public.myr_app_admin_review_product('00000000-0000-4000-8000-0000000013f3', 'approve', null, null, null, null, 'EB 1'), '{"ok": false, "code": "BAD_EBUT_CODE"}'::jsonb, '형식이 틀린 이벗 코드 BAD_EBUT_CODE');
-- 제조금액 필수 — 없으면 승인하지 않는다(원장 없이 판매 중이 되면 정산 보류)
select is(public.myr_app_admin_review_product('00000000-0000-4000-8000-0000000013f7', 'approve', null, null, null, 5), '{"ok": false, "code": "MFG_REQUIRED"}'::jsonb, '제조금액이 없으면 MFG_REQUIRED');
select is((select jsonb_build_array(status, stock) from public.myr_products where id = '00000000-0000-4000-8000-0000000013f7'), '["pending", 0]'::jsonb, 'MFG_REQUIRED — 상태 · 재고 그대로');
-- 원장 거절(음수 제조금액) — 상품은 그대로
select is(public.myr_app_admin_review_product('00000000-0000-4000-8000-0000000013f7', 'approve', null, null, null, 5, null, -1) ->> 'code', 'BAD_AMOUNT', '제조금액 거절 BAD_AMOUNT(0147 부터 myr_admin_mfg_add — 범위 밖 · 음수)');
select is((select status from public.myr_products where id = '00000000-0000-4000-8000-0000000013f7'), 'pending', '원장이 거절되면 심사 대기 그대로');
select ok(not public.myr_mfg_has_ledger('00000000-0000-4000-8000-0000000013f7'), '원장이 거절되면 차수도 없다');

-- 승인 — 처음 재고 + 제조금액
create temp table _a as
  select public.myr_app_admin_review_product('00000000-0000-4000-8000-0000000013f1', 'approve', null, '00000000-0000-4000-8000-0000000013a1', null, 300, null, 400000) as r;
select is((select r - 'ledger' from _a), '{"ok": true, "code": "pgtap-admw-stock", "status": "listed", "stock_left": 300, "ebut_goods_code": null}'::jsonb, '승인 — 판매 중 · 남은 재고 300');
select is((select jsonb_build_array(status, stock, reviewed_by) from public.myr_products where id = '00000000-0000-4000-8000-0000000013f1'),
          jsonb_build_array('listed', 300, '00000000-0000-4000-8000-0000000013a1'), '승인 — 상태 · 재고 · 승인한 운영자');
select is((select jsonb_build_array(r -> 'ledger' -> 'seq', r -> 'ledger' -> 'amount', r -> 'ledger' -> 'deposit_amount', r -> 'ledger' -> 'created_by') from _a),
          jsonb_build_array(1, 400000, public.myr_deposit_amount(400000), 'admin:00000000-0000-4000-8000-0000000013a1'), '승인 — 원장 1차(보증금은 myr_deposit_amount)');
select ok(public.myr_mfg_has_ledger('00000000-0000-4000-8000-0000000013f1'), '승인 — 원장이 생겼다');

-- 승인 — 이벗 상품코드만(처음 재고 생략)
select is(public.myr_app_admin_review_product('00000000-0000-4000-8000-0000000013f2', 'approve', null, null, null, null, ' EB2048101 ', 300000) ->> 'ebut_goods_code', 'EB2048101', '이벗 코드로 승인 — 정리한 코드 저장');
select is((select jsonb_build_array(status, stock) from public.myr_products where id = '00000000-0000-4000-8000-0000000013f2'), '["listed", 0]'::jsonb, '이벗 코드 승인 — 처음 재고는 넣지 않는다');
select is((public.myr_app_admin_product('00000000-0000-4000-8000-0000000013f2') -> 'row' -> 'console' ->> 'stock_locked')::boolean, true, '이벗 코드 승인 — 재고 수정 잠금');

-- 반려(섹션 의견) · 일시중지 · 다시 판매 · 판매 종료
select is(public.myr_app_admin_review_product('00000000-0000-4000-8000-0000000013f3', 'reject', null, '00000000-0000-4000-8000-0000000013a1', '[{"step":2,"msg":"효능 표현"},{"step":null,"msg":"전체 의견"}]') ->> 'status', 'rejected', '반려 — 의견만으로');
select is((select jsonb_array_length(reject_items) from public.myr_products where id = '00000000-0000-4000-8000-0000000013f3'), 2, '반려 — 섹션 의견 저장');
select is(public.myr_app_admin_review_product('00000000-0000-4000-8000-0000000013f4', 'pause') ->> 'status', 'paused', '일시중지');
select is(public.myr_app_admin_review_product('00000000-0000-4000-8000-0000000013f4', 'resume') ->> 'status', 'listed', '다시 판매(resume)');
-- 일시중지 상품에 심사 중 수정본 + 지난 반려 수정본 — 판매 종료하면 심사 중인 것만 canceled(0082 동작 · 0130 에서 다시 정의한 RPC)
insert into public.myr_product_revisions (product_id, seller_id, fields, status, reject_reason, submitted_at, reviewed_at, created_at)
values ('00000000-0000-4000-8000-0000000013f5', '00000000-0000-4000-8000-0000000013e1', '{"name":"옛 수정"}', 'rejected', '문구 보완', now() - interval '3 days', now() - interval '2 days', now() - interval '3 days'),
       ('00000000-0000-4000-8000-0000000013f5', '00000000-0000-4000-8000-0000000013e1', '{"name":"새 수정"}', 'pending', null, now(), null, now());
select is(public.myr_app_admin_review_product('00000000-0000-4000-8000-0000000013f5', 'end') ->> 'status', 'ended', '일시중지 → 판매 종료');
select is((select status from public.myr_product_revisions where product_id = '00000000-0000-4000-8000-0000000013f5' and fields ->> 'name' = '새 수정'), 'canceled', '판매 종료 — 심사 중 수정본은 canceled');
select is((select status from public.myr_product_revisions where product_id = '00000000-0000-4000-8000-0000000013f5' and fields ->> 'name' = '옛 수정'), 'rejected', '판매 종료 — 이미 반려된 수정본은 그대로');
select is(public.myr_app_admin_review_revision('00000000-0000-4000-8000-0000000013f5', 'approve') ->> 'code', 'NOT_FOUND', '판매 종료 뒤에는 수정본을 승인할 수 없다');

-- 재고 수정 — 남은 재고를 n 으로
select is(public.myr_app_admin_set_stock('00000000-0000-4000-8000-0000000013ff', 5), '{"ok": false, "code": "NOT_FOUND"}'::jsonb, '재고 — 없는 상품 NOT_FOUND');
select is(public.myr_app_admin_set_stock('00000000-0000-4000-8000-0000000013f7', 5), '{"ok": false, "code": "WRONG_STATUS", "status": "pending"}'::jsonb, '재고 — 심사 대기 WRONG_STATUS');
select is(public.myr_app_admin_set_stock('00000000-0000-4000-8000-0000000013f6', 5), '{"ok": false, "code": "STOCK_LOCKED"}'::jsonb, '재고 — 이벗 코드가 있으면 STOCK_LOCKED');
select is(public.myr_app_admin_set_stock('00000000-0000-4000-8000-0000000013f4', -1), '{"ok": false, "code": "BAD_STOCK", "max": 99999}'::jsonb, '재고 — 음수 BAD_STOCK + max');
select is(public.myr_app_admin_set_stock('00000000-0000-4000-8000-0000000013f4', null) ->> 'code', 'BAD_STOCK', '재고 — 없으면 BAD_STOCK');
select is(public.myr_app_admin_set_stock('00000000-0000-4000-8000-0000000013f4', 20), '{"ok": true, "code": "pgtap-admw-live", "before": 7, "stock_left": 20}'::jsonb, '재고 — 남은 7 → 20');
select is((select stock from public.myr_products where id = '00000000-0000-4000-8000-0000000013f4'), 23, '재고 — 입고 수 = 판매 3 + 남은 20');
select is((select stock from public.myr_products where id = '00000000-0000-4000-8000-0000000013f6'), 10, '잠긴 상품 재고는 그대로');

-- 이벗 상품코드 입력 · 수정 · 지우기
select function_privs_are('public', 'myr_app_admin_set_ebut_code', '{uuid,text,uuid}'::text[], 'anon', '{}'::text[], 'anon 은 set_ebut_code 불가');
select function_privs_are('public', 'myr_app_admin_set_ebut_code', '{uuid,text,uuid}'::text[], 'authenticated', '{}'::text[], 'authenticated 도 set_ebut_code 불가');
select function_privs_are('public', 'myr_app_admin_set_ebut_code', '{uuid,text,uuid}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 set_ebut_code 가능');
select is(public.myr_app_admin_set_ebut_code('00000000-0000-4000-8000-0000000013ff', 'EB1'), '{"ok": false, "code": "NOT_FOUND"}'::jsonb, '이벗 코드 — 없는 상품 NOT_FOUND');
select is(public.myr_app_admin_set_ebut_code('00000000-0000-4000-8000-0000000013f7', 'EB1'), '{"ok": false, "code": "WRONG_STATUS", "status": "pending"}'::jsonb, '이벗 코드 — 심사 대기 WRONG_STATUS');
select is(public.myr_app_admin_set_ebut_code('00000000-0000-4000-8000-0000000013f4', 'EB 1'), '{"ok": false, "code": "BAD_EBUT_CODE"}'::jsonb, '이벗 코드 — 형식이 틀리면 BAD_EBUT_CODE');
select is(public.myr_app_admin_set_ebut_code('00000000-0000-4000-8000-0000000013f4', '   '), '{"ok": false, "code": "NO_CHANGE"}'::jsonb, '이벗 코드 — 없던 코드를 비우면 NO_CHANGE');
select is(public.myr_app_admin_set_ebut_code('00000000-0000-4000-8000-0000000013f4', ' EB-77 '), '{"ok": true, "code": "pgtap-admw-live", "before": null, "ebut_goods_code": "EB-77"}'::jsonb, '이벗 코드 입력 — 정리해 저장');
select is(public.myr_app_admin_set_ebut_code('00000000-0000-4000-8000-0000000013f4', 'EB-77') ->> 'code', 'NO_CHANGE', '같은 코드면 NO_CHANGE');
select is(public.myr_app_admin_set_stock('00000000-0000-4000-8000-0000000013f4', 5) ->> 'code', 'STOCK_LOCKED', '코드가 있으면 재고 수정 잠김');
-- 이벗 코드로 잘못 승인한 상품 되돌리기 — 지우면 재고 수정이 다시 된다
select is(public.myr_app_admin_set_ebut_code('00000000-0000-4000-8000-0000000013f2', ''), '{"ok": true, "code": "pgtap-admw-ebut", "before": "EB2048101", "ebut_goods_code": null}'::jsonb, '이벗 코드 지우기');
select is((public.myr_app_admin_product('00000000-0000-4000-8000-0000000013f2') -> 'row' -> 'console' ->> 'stock_locked')::boolean, false, '지우면 재고 수정 잠금이 풀린다(콘솔 값)');
select is(public.myr_app_admin_set_stock('00000000-0000-4000-8000-0000000013f2', 50) ->> 'stock_left', '50', '지운 뒤 재고 수정 가능');
select is((select ebut_goods_code from public.myr_products where id = '00000000-0000-4000-8000-0000000013f2'), null, '이벗 코드 칸은 비었다');

-- 이벗 주문 등록 상품코드 — 늘 우리 code(열린 결정 16)
select ok(pg_get_functiondef('public.myr_app_admin_prepare_candidates(timestamptz)'::regprocedure) !~ 'ebut_goods_code', '발주 후보는 이벗 상품코드를 읽지 않는다');
select ok(pg_get_functiondef('public.myr_app_admin_prepare_candidates(timestamptz)'::regprocedure) ~ '''goods_code'',\s*p\.code', '발주 후보 goods_code = 상품 code');

select * from finish();
rollback;
