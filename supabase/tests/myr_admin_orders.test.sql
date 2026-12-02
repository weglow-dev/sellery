-- pgTAP — 0133 운영 콘솔 주문 읽기: 권한 · 가림 · 이벗 줄 · 배송 완료 예외 기준(직접 입력 5일째 · 이벗 10일 + 하루) · 주문 탭 · 버튼
--         · 목록(탭 · 검색 · BAD_TAB) · 줄(첫 상품 · 나머지 · 크리에이터 여럿) · 상세(줄 · 가림 · 처리 이력) · 숫자 · 수취인 열람 기록
begin;
select plan(65);

-- 권한 — service_role 만
select function_privs_are('public', 'myr_app_admin_orders', '{text,text,integer,timestamptz}'::text[], 'anon', '{}'::text[], 'anon 은 admin_orders 불가');
select function_privs_are('public', 'myr_app_admin_orders', '{text,text,integer,timestamptz}'::text[], 'authenticated', '{}'::text[], 'authenticated 도 admin_orders 불가');
select function_privs_are('public', 'myr_app_admin_orders', '{text,text,integer,timestamptz}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 admin_orders 가능');
select function_privs_are('public', 'myr_app_admin_order', '{text,timestamptz}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 admin_order 불가');
select function_privs_are('public', 'myr_app_admin_order', '{text,timestamptz}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 admin_order 가능');
select function_privs_are('public', 'myr_app_admin_order_counts', '{timestamptz}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 order_counts 불가');
select function_privs_are('public', 'myr_app_admin_order_recipient', '{text,uuid}'::text[], 'anon', '{}'::text[], 'anon 은 order_recipient 불가');
select function_privs_are('public', 'myr_app_admin_order_recipient', '{text,uuid}'::text[], 'authenticated', '{}'::text[], 'authenticated 도 order_recipient 불가');
select function_privs_are('public', 'myr_app_admin_order_recipient', '{text,uuid}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 order_recipient 가능');
select function_privs_are('public', 'myr_line_deliver_overdue', '{myr_order_items,timestamptz}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 deliver_overdue 불가');

-- 가림
select is(public.myr_mask_phone('010-3312-7780'), '010-****-7780', '연락처 가림');
select is(public.myr_mask_phone('0101234'), null, '10자리 미만이면 없음(0116 교환/환불 응답과 같은 규칙)');
select is(public.myr_mask_address('서울 마포구 월드컵북로 21, 804호'), '서울 마포구 ****', '주소 가림 — 앞 두 낱말');
select is(public.myr_mask_address('  '), null, '주소 없음');
select is(public.myr_deliver_manual_days(), 5, '직접 입력 송장 예외 기준 5일');

-- 픽스처
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values ('00000000-0000-4000-8000-0000000015a1', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'pgtap-adm-ord@myr.test', '', now(), '{"provider":"email","providers":["email"]}', '{}', now(), now());
insert into public.sellers (id, name, handle, platform, active)
values ('00000000-0000-4000-8000-0000000015e1', '주문 민지', '@pgtap.ord1', 'instagram', true),
       ('00000000-0000-4000-8000-0000000015e2', '주문 하늘', '@pgtap.ord2', 'instagram', true);
insert into public.myr_products (id, code, seller_id, category, name, price, stock, status, icon)
values ('00000000-0000-4000-8000-0000000015f1', 'pgtap-ord-a', '00000000-0000-4000-8000-0000000015e1', 'diet', '주문 포도 젤리', 30000, 100, 'listed', 'grape'),
       ('00000000-0000-4000-8000-0000000015f2', 'pgtap-ord-b', '00000000-0000-4000-8000-0000000015e2', 'diet', '주문 레몬 스틱', 20000, 100, 'listed', 'lemon');

-- 주문: p 결제 완료 · r 배송 준비 중(이벗 발주) · m 직접 송장 6일 · m4 직접 송장 4일 · e 이벗 송장 12일 · e10 이벗 송장 10일 반
--       d 배송 완료 · x 부분 환불 + 배송 중 · f 전액 환불 · w 입금 대기 · c 입금 기한 지나 취소 · k 크리에이터 둘
insert into public.myr_orders (id, code, status, paid_at, created_at, deposit_due_at, buyer_name, shipping, order_name, items_amount, refund_amount)
values ('00000000-0000-4000-8000-0000000015b1', 'pgtap-ord-p',   'PAID',             now() - interval '1 day',   now() - interval '1 day',   null, '강수아', '{"recipient":"강수아","phone":"010-3312-7780","address1":"서울 마포구 월드컵북로 21","address2":"804호","postcode":"03900","memo":"문 앞"}', 'p', 30000, 0),
       ('00000000-0000-4000-8000-0000000015b2', 'pgtap-ord-r',   'PAID',             now() - interval '2 days',  now() - interval '2 days',  null, '문재호', '{}', 'r', 30000, 0),
       ('00000000-0000-4000-8000-0000000015b3', 'pgtap-ord-m',   'PAID',             now() - interval '8 days',  now() - interval '8 days',  null, '오지수', '{}', 'm', 30000, 0),
       ('00000000-0000-4000-8000-0000000015b4', 'pgtap-ord-m4',  'PAID',             now() - interval '5 days',  now() - interval '5 days',  null, '윤서원', '{}', 'm4', 30000, 0),
       ('00000000-0000-4000-8000-0000000015b5', 'pgtap-ord-e',   'PAID',             now() - interval '14 days', now() - interval '14 days', null, '이하늘', '{}', 'e', 30000, 0),
       ('00000000-0000-4000-8000-0000000015b6', 'pgtap-ord-e10', 'PAID',             now() - interval '12 days', now() - interval '12 days', null, '장서윤', '{}', 'e10', 30000, 0),
       ('00000000-0000-4000-8000-0000000015b7', 'pgtap-ord-d',   'PAID',             now() - interval '9 days',  now() - interval '9 days',  null, '정다은', '{}', 'd', 30000, 0),
       ('00000000-0000-4000-8000-0000000015b8', 'pgtap-ord-x',   'PARTIAL_REFUNDED', now() - interval '6 days',  now() - interval '6 days',  null, '배현준', '{}', 'x', 60000, 30000),
       ('00000000-0000-4000-8000-0000000015b9', 'pgtap-ord-f',   'REFUNDED',         now() - interval '6 days',  now() - interval '6 days',  null, '서예린', '{}', 'f', 30000, 30000),
       ('00000000-0000-4000-8000-0000000015ba', 'pgtap-ord-w',   'WAITING_DEPOSIT',  null,                       now() - interval '1 day',   now() + interval '2 days', '박지훈', '{}', 'w', 30000, 0),
       ('00000000-0000-4000-8000-0000000015bb', 'pgtap-ord-c',   'CANCELED',         null,                       now() - interval '9 days',  now() - interval '6 days', '김서연', '{}', 'c', 30000, 0),
       ('00000000-0000-4000-8000-0000000015bc', 'pgtap-ord-k',   'PAID',             now() - interval '1 day',   now() - interval '1 day',   null, '한민지', '{}', 'k', 50000, 0);
insert into public.myr_order_items (id, order_id, product_id, seller_id, product_name, qty, unit_price, ship_status, courier, tracking_no, shipped_at, ebut_registered_at, delivered_at, refunded_qty, refund_amount, refunded_at, created_at)
values ('00000000-0000-4000-8000-0000000015c1', '00000000-0000-4000-8000-0000000015b1', '00000000-0000-4000-8000-0000000015f1', '00000000-0000-4000-8000-0000000015e1', '주문 포도 젤리', 1, 30000, 'PAID',      null, null, null, null, null, 0, 0, null, now() - interval '1 day'),
       ('00000000-0000-4000-8000-0000000015c2', '00000000-0000-4000-8000-0000000015b2', '00000000-0000-4000-8000-0000000015f1', '00000000-0000-4000-8000-0000000015e1', '주문 포도 젤리', 1, 30000, 'PREPARING', null, null, null, now() - interval '1 day', null, 0, 0, null, now() - interval '2 days'),
       ('00000000-0000-4000-8000-0000000015c3', '00000000-0000-4000-8000-0000000015b3', '00000000-0000-4000-8000-0000000015f1', '00000000-0000-4000-8000-0000000015e1', '주문 포도 젤리', 1, 30000, 'SHIPPING',  'CJ대한통운', '561200000003', now() - interval '6 days', null, null, 0, 0, null, now() - interval '8 days'),
       ('00000000-0000-4000-8000-0000000015c4', '00000000-0000-4000-8000-0000000015b4', '00000000-0000-4000-8000-0000000015f1', '00000000-0000-4000-8000-0000000015e1', '주문 포도 젤리', 1, 30000, 'SHIPPING',  'CJ대한통운', '561200000004', now() - interval '4 days', null, null, 0, 0, null, now() - interval '5 days'),
       ('00000000-0000-4000-8000-0000000015c5', '00000000-0000-4000-8000-0000000015b5', '00000000-0000-4000-8000-0000000015f1', '00000000-0000-4000-8000-0000000015e1', '주문 포도 젤리', 1, 30000, 'SHIPPING',  '롯데택배', '238000000005', now() - interval '12 days', now() - interval '13 days', null, 0, 0, null, now() - interval '14 days'),
       ('00000000-0000-4000-8000-0000000015c6', '00000000-0000-4000-8000-0000000015b6', '00000000-0000-4000-8000-0000000015f1', '00000000-0000-4000-8000-0000000015e1', '주문 포도 젤리', 1, 30000, 'SHIPPING',  '롯데택배', '238000000006', now() - interval '10 days 12 hours', now() - interval '11 days', null, 0, 0, null, now() - interval '12 days'),
       ('00000000-0000-4000-8000-0000000015c7', '00000000-0000-4000-8000-0000000015b7', '00000000-0000-4000-8000-0000000015f1', '00000000-0000-4000-8000-0000000015e1', '주문 포도 젤리', 1, 30000, 'DELIVERED', 'CJ대한통운', '561200000007', now() - interval '8 days', null, now() - interval '6 days', 0, 0, null, now() - interval '9 days'),
       ('00000000-0000-4000-8000-0000000015c8', '00000000-0000-4000-8000-0000000015b8', '00000000-0000-4000-8000-0000000015f1', '00000000-0000-4000-8000-0000000015e1', '주문 포도 젤리', 2, 30000, 'SHIPPING',  'CJ대한통운', '561200000008', now() - interval '2 days', null, null, 1, 30000, now() - interval '1 day', now() - interval '6 days'),
       ('00000000-0000-4000-8000-0000000015c9', '00000000-0000-4000-8000-0000000015b9', '00000000-0000-4000-8000-0000000015f1', '00000000-0000-4000-8000-0000000015e1', '주문 포도 젤리', 1, 30000, 'PAID',      null, null, null, null, null, 1, 30000, now() - interval '5 days', now() - interval '6 days'),
       ('00000000-0000-4000-8000-0000000015ca', '00000000-0000-4000-8000-0000000015ba', '00000000-0000-4000-8000-0000000015f1', '00000000-0000-4000-8000-0000000015e1', '주문 포도 젤리', 1, 30000, 'PAID',      null, null, null, null, null, 0, 0, null, now() - interval '1 day'),
       ('00000000-0000-4000-8000-0000000015cb', '00000000-0000-4000-8000-0000000015bb', '00000000-0000-4000-8000-0000000015f1', '00000000-0000-4000-8000-0000000015e1', '주문 포도 젤리', 1, 30000, 'PAID',      null, null, null, null, null, 0, 0, null, now() - interval '9 days'),
       ('00000000-0000-4000-8000-0000000015cc', '00000000-0000-4000-8000-0000000015bc', '00000000-0000-4000-8000-0000000015f1', '00000000-0000-4000-8000-0000000015e1', '주문 포도 젤리', 1, 30000, 'PAID',      null, null, null, null, null, 0, 0, null, now() - interval '1 day'),
       ('00000000-0000-4000-8000-0000000015cd', '00000000-0000-4000-8000-0000000015bc', '00000000-0000-4000-8000-0000000015f2', '00000000-0000-4000-8000-0000000015e2', '주문 레몬 스틱', 1, 20000, 'PAID',      null, null, null, null, null, 0, 0, null, now() - interval '1 day' + interval '1 second');

-- y: 같은 줄을 두 번 나눠 환불(10일 전 1개 · 2일 전 1개) — 줄 칸 refunded_at 은 마지막 시각 하나로 덮였고, 토스 취소 기록(raw_cancel.cancels)에는 두 번이 남아 있다
insert into public.myr_orders (id, code, status, paid_at, created_at, buyer_name, shipping, order_name, items_amount, refund_amount, raw_cancel)
values ('00000000-0000-4000-8000-0000000015bd', 'pgtap-ord-y', 'PARTIAL_REFUNDED', now() - interval '12 days', now() - interval '12 days', '조하나', '{}', 'y', 90000, 60000,
        jsonb_build_object('cancels', jsonb_build_array(
          jsonb_build_object('canceledAt', to_char((now() - interval '10 days') at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'), 'cancelAmount', 30000, 'cancelReason', '단순 변심', 'cancelStatus', 'DONE'),
          jsonb_build_object('canceledAt', to_char((now() - interval '2 days') at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'), 'cancelAmount', 30000, 'cancelReason', '파손', 'cancelStatus', 'DONE'),
          jsonb_build_object('canceledAt', to_char((now() - interval '1 day') at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'), 'cancelAmount', 30000, 'cancelReason', '실패한 취소', 'cancelStatus', 'ABORTED'))));
insert into public.myr_order_items (id, order_id, product_id, seller_id, product_name, qty, unit_price, ship_status, courier, tracking_no, shipped_at, delivered_at, refunded_qty, refund_amount, refunded_at, created_at)
values ('00000000-0000-4000-8000-0000000015ce', '00000000-0000-4000-8000-0000000015bd', '00000000-0000-4000-8000-0000000015f1', '00000000-0000-4000-8000-0000000015e1', '주문 포도 젤리', 3, 30000, 'DELIVERED', 'CJ대한통운', '561200000013', now() - interval '11 days', now() - interval '10 days 12 hours', 2, 60000, now() - interval '2 days', now() - interval '12 days');

-- 입금 기한 지나 취소 — 줄도 전부 취소(0120 myr_app_refund_record 와 같게) · k 주문에 다른 크리에이터의 취소 줄을 하나 더(취소 줄은 나머지 수에서 빠진다)
update public.myr_order_items set status = 'CANCELED' where id = '00000000-0000-4000-8000-0000000015cb';
insert into public.myr_order_items (id, order_id, product_id, seller_id, product_name, qty, unit_price, status, ship_status, created_at)
values ('00000000-0000-4000-8000-0000000015cf', '00000000-0000-4000-8000-0000000015bc', '00000000-0000-4000-8000-0000000015f2', '00000000-0000-4000-8000-0000000015e2', '주문 레몬 스틱', 1, 20000, 'CANCELED', 'PAID', now() - interval '2 days');

create or replace function pg_temp.con(p_code text) returns jsonb language sql as $$ select public.myr_admin_order_console(o) from public.myr_orders o where o.code = p_code $$;
create or replace function pg_temp.line(p_id uuid) returns public.myr_order_items language sql as $$ select * from public.myr_order_items where id = p_id $$;

-- 이벗 줄 · 배송 완료 예외 기준
select ok(public.myr_line_ebut(pg_temp.line('00000000-0000-4000-8000-0000000015c5')) and not public.myr_line_ebut(pg_temp.line('00000000-0000-4000-8000-0000000015c3')), '이벗 줄 = 발주 시각 있음');
select ok(public.myr_line_deliver_overdue(pg_temp.line('00000000-0000-4000-8000-0000000015c3')), '직접 입력 송장 발송 6일 — 예외');
select ok(not public.myr_line_deliver_overdue(pg_temp.line('00000000-0000-4000-8000-0000000015c4')), '직접 입력 송장 발송 4일 — 아직');
select ok(public.myr_line_deliver_overdue(pg_temp.line('00000000-0000-4000-8000-0000000015c5')), '이벗 송장 발송 12일 — 예외(10일 + 하루를 넘김)');
select ok(public.myr_line_auto_delivered(pg_temp.line('00000000-0000-4000-8000-0000000015c6'), now()) and not public.myr_line_deliver_overdue(pg_temp.line('00000000-0000-4000-8000-0000000015c6')),
          '이벗 송장 발송 10일 반 — 자동 완료 기준은 넘었지만 18시 수집 전이라 아직 예외 아님');
select ok(not public.myr_line_deliver_overdue(pg_temp.line('00000000-0000-4000-8000-0000000015c7')), '배송 완료 줄은 예외 아님');
select ok(not public.myr_line_deliver_overdue(pg_temp.line('00000000-0000-4000-8000-0000000015c2')), '배송 준비 중 줄은 예외 아님');

-- 주문 탭 · 예외 날 수 · 배송 준비 중 · 부분 환불
select is(jsonb_build_array(public.myr_admin_order_tab_of('PAID', 'PREPARING'), public.myr_admin_order_tab_of('PARTIAL_REFUNDED', 'SHIPPING'), public.myr_admin_order_tab_of('PAID', 'DELIVERED'),
                            public.myr_admin_order_tab_of('REFUNDED', null), public.myr_admin_order_tab_of('WAITING_DEPOSIT', 'PAID'), public.myr_admin_order_tab_of('CANCELED', null)),
          '["paid", "shipping", "delivered", "refunded", "wait", null]'::jsonb, '탭 본체 — 두 값만으로');
select is((select jsonb_object_agg(c, pg_temp.con(c) -> 'tab') from unnest(array['pgtap-ord-p','pgtap-ord-r','pgtap-ord-m','pgtap-ord-d','pgtap-ord-x','pgtap-ord-f','pgtap-ord-w','pgtap-ord-c']) c),
          '{"pgtap-ord-p": "paid", "pgtap-ord-r": "paid", "pgtap-ord-m": "shipping", "pgtap-ord-d": "delivered", "pgtap-ord-x": "shipping", "pgtap-ord-f": "refunded", "pgtap-ord-w": "wait", "pgtap-ord-c": null}'::jsonb,
          '주문 탭 — 배송 준비 중은 결제 완료 · 부분 환불은 배송 상태 · 전액 환불 · 입금 대기 · 취소는 탭 없음');
select is(jsonb_build_array(pg_temp.con('pgtap-ord-m') -> 'overdue_days', pg_temp.con('pgtap-ord-e') -> 'overdue_days', pg_temp.con('pgtap-ord-m4') -> 'overdue_days', pg_temp.con('pgtap-ord-m') -> 'overdue'),
          '[6, 12, null, true]'::jsonb, '예외 날 수 — 발송 날 수(myr_days_since) · 아니면 없음');
select is(jsonb_build_array(pg_temp.con('pgtap-ord-r') -> 'preparing', pg_temp.con('pgtap-ord-p') -> 'preparing'), '[true, false]'::jsonb, '배송 준비 중 — 남은 줄이 전부 이벗 발주');
select is(jsonb_build_array(pg_temp.con('pgtap-ord-x') -> 'partial_refund', pg_temp.con('pgtap-ord-x') -> 'net', pg_temp.con('pgtap-ord-p') -> 'partial_refund', pg_temp.con('pgtap-ord-f') -> 'partial_refund'),
          '[true, 30000, false, false]'::jsonb, '부분 환불 — 부분 환불 주문만(전액 환불 · 환불 없음은 아님) · 남은 금액(myr_order_net)');

-- 버튼
select is(pg_temp.con('pgtap-ord-p') -> 'can', '{"ship": true, "deliver": false, "fix_ship": false}'::jsonb, '결제 완료 — 송장 입력');
select is(pg_temp.con('pgtap-ord-m') -> 'can', '{"ship": false, "deliver": true, "fix_ship": true}'::jsonb, '배송 중 — 송장 정정 · 배송 완료');
select is(pg_temp.con('pgtap-ord-d') -> 'can', '{"ship": false, "deliver": false, "fix_ship": false}'::jsonb, '배송 완료 — 버튼 없음');
select is(pg_temp.con('pgtap-ord-w') -> 'can', '{"ship": false, "deliver": false, "fix_ship": false}'::jsonb, '입금 대기 — 버튼 없음');
select is(pg_temp.con('pgtap-ord-f') -> 'can', '{"ship": false, "deliver": false, "fix_ship": false}'::jsonb, '전액 환불 — 버튼 없음');

-- 목록
select is(public.myr_app_admin_orders('bogus'), '{"ok": false, "code": "BAD_TAB"}'::jsonb, '모르는 탭 BAD_TAB');
select is((select jsonb_agg(e ->> 'code' order by e ->> 'code') from jsonb_array_elements(public.myr_app_admin_orders('shipping', '@pgtap.ord1') -> 'rows') e),
          '["pgtap-ord-e", "pgtap-ord-e10", "pgtap-ord-m", "pgtap-ord-m4", "pgtap-ord-x"]'::jsonb, '배송 중 탭 — 크리에이터 핸들로 검색');
select is((select jsonb_agg(e ->> 'code' order by e ->> 'code') from jsonb_array_elements(public.myr_app_admin_orders('paid', '주문 민지') -> 'rows') e),
          '["pgtap-ord-k", "pgtap-ord-p", "pgtap-ord-r"]'::jsonb, '결제 완료 탭 — 크리에이터 이름으로 검색');
select is((select count(*)::int from jsonb_array_elements(public.myr_app_admin_orders('all', '@pgtap.ord1') -> 'rows') e), 13, '전체 탭 — 취소 주문까지 13건');
select is((select jsonb_agg(e ->> 'code') from jsonb_array_elements(public.myr_app_admin_orders('all', 'PGTAP-ORD-M4') -> 'rows') e), '["pgtap-ord-m4"]'::jsonb, '주문번호 검색(대소문자 무시)');
select is((select jsonb_agg(e ->> 'code') from jsonb_array_elements(public.myr_app_admin_orders('all', '서예린') -> 'rows') e where e ->> 'code' like 'pgtap-ord-%'), '["pgtap-ord-f"]'::jsonb, '주문자 이름 검색');
select is((select jsonb_agg(e ->> 'code' order by e ->> 'code') from jsonb_array_elements(public.myr_app_admin_orders('paid', '주문 레몬') -> 'rows') e), '["pgtap-ord-k"]'::jsonb, '상품 이름 검색');
select ok((select (t ->> 'all')::int >= 12 and (t ->> 'shipping')::int >= 5 from (select public.myr_app_admin_orders('paid', 'zzz-없음') -> 'tabs' as t) x), '탭 숫자는 검색과 관계없이 전체');
select is((select (r -> 'rows') from (select public.myr_app_admin_orders('paid', 'zzz-없음') as r) x), '[]'::jsonb, '찾는 것이 없으면 빈 줄');

-- 목록 줄 — 주문자 가림 · 첫 상품 · 나머지 · 크리에이터 여럿
select is((select jsonb_build_array(e ->> 'buyer', e -> 'first' ->> 'name', e -> 'more', e -> 'seller' ->> 'name', e -> 'seller_more')
             from jsonb_array_elements(public.myr_app_admin_orders('paid', 'pgtap-ord-k') -> 'rows') e),
          '["한*지", "주문 포도 젤리", 1, "주문 민지", 1]'::jsonb, '크리에이터 둘 주문 — 첫 상품 외 1개 · 첫 크리에이터 외 1명(더 먼저 생긴 취소 줄은 첫 줄도 나머지도 아니다)');
select is((select jsonb_build_array(e -> 'first' ->> 'name', e -> 'more', e -> 'seller' ->> 'name', e -> 'seller_more')
             from jsonb_array_elements(public.myr_app_admin_orders('all', 'pgtap-ord-c') -> 'rows') e),
          '["주문 포도 젤리", 0, "주문 민지", 0]'::jsonb, '줄이 전부 취소된 주문 — 첫 상품 · 크리에이터는 같은 취소 줄에서(빈칸이 아니다)');

-- 상세
select is(public.myr_app_admin_order('nope'), '{"ok": false, "code": "NOT_FOUND"}'::jsonb, '없는 주문 NOT_FOUND');
select is(public.myr_app_admin_order('PGTAP-ORD-P') -> 'recipient', '{"name": "강*아", "phone": "010-****-7780", "address": "서울 마포구 ****"}'::jsonb, '상세 수취인은 가린 값만');
select is(public.myr_app_admin_order('pgtap-ord-p') -> 'order' ->> 'memo', '문 앞', '배송 메모');
select is((select jsonb_agg(jsonb_build_array(l ->> 'name', l -> 'left_qty', l -> 'live', l -> 'ebut', l -> 'overdue', l -> 'valid')) from jsonb_array_elements(public.myr_app_admin_order('pgtap-ord-x') -> 'lines') l),
          '[["주문 포도 젤리", 1, true, false, false, true]]'::jsonb, '상세 줄 — 남은 수량 · 살아 있음 · 이벗 · 예외 · 취소 아님');
select is((select jsonb_agg(jsonb_build_array(l ->> 'creator', l -> 'valid') order by l ->> 'creator', l ->> 'valid') from jsonb_array_elements(public.myr_app_admin_order('pgtap-ord-k') -> 'lines') l),
          '[["주문 민지", true], ["주문 하늘", false], ["주문 하늘", true]]'::jsonb, '상세 줄마다 크리에이터 · 취소 줄도 보인다(valid false — 화면은 흐리게)');
select is((select jsonb_agg(e ->> 'action') from jsonb_array_elements(public.myr_app_admin_order('pgtap-ord-e') -> 'log') e), '["paid", "ebut_registered", "shipped"]'::jsonb, '처리 이력 — 결제 → 이벗 발주 → 송장(이벗)');
select is((select e -> 'detail' from jsonb_array_elements(public.myr_app_admin_order('pgtap-ord-e') -> 'log') e where e ->> 'action' = 'shipped'),
          '{"ebut": true, "courier": "롯데택배", "tracking_no": "238000000005"}'::jsonb, '송장 이력 — 택배사 · 운송장 · 이벗 수집');
select is((select jsonb_agg(e ->> 'action') from jsonb_array_elements(public.myr_app_admin_order('pgtap-ord-x') -> 'log') e), '["paid", "shipped", "refund"]'::jsonb, '부분 환불 이력 — 환불 줄');
select is((select e -> 'detail' from jsonb_array_elements(public.myr_app_admin_order('pgtap-ord-x') -> 'log') e where e ->> 'action' = 'refund'), '{"qty": 1, "amount": 30000}'::jsonb, '환불 이력 — 수량 · 금액');
select is((select jsonb_agg(e ->> 'action') from jsonb_array_elements(public.myr_app_admin_order('pgtap-ord-w') -> 'log') e), '["deposit_wait"]'::jsonb, '입금 대기 이력 — 가상계좌 발급');
select is((select jsonb_build_array(jsonb_array_length(public.myr_order_toss_cancels(o)), public.myr_order_toss_cancels(o) -> 1 ->> 'cancelReason') from public.myr_orders o where o.code = 'pgtap-ord-y'),
          '[2, "파손"]'::jsonb, '토스 취소 기록 — 완료된 취소만(실패한 취소는 빠진다)');
select is((select public.myr_order_toss_cancels(o) from public.myr_orders o where o.code = 'pgtap-ord-x'), null, '토스 취소 기록이 없는 주문은 null(줄 칸으로 대신)');
select is((select jsonb_agg(jsonb_build_array(e ->> 'action', e -> 'detail')) from jsonb_array_elements(public.myr_app_admin_order('pgtap-ord-y') -> 'log') e where e ->> 'action' = 'refund'),
          '[["refund", {"amount": 30000, "reason": "단순 변심"}], ["refund", {"amount": 30000, "reason": "파손"}]]'::jsonb,
          '나눠 한 환불 — 토스 취소 기록대로 두 줄(완료된 취소만 · 줄 칸 refunded_at 하나로 합치지 않는다)');
select is((select jsonb_agg(public.myr_days_since((e ->> 'at')::timestamptz)) from jsonb_array_elements(public.myr_app_admin_order('pgtap-ord-y') -> 'log') e where e ->> 'action' = 'refund'),
          '[10, 2]'::jsonb, '나눠 한 환불 — 각자 제 시각에(10일 전 · 2일 전 — 앞선 환불이 마지막 시각으로 밀리지 않는다)');
select is((select jsonb_agg(e ->> 'action') from jsonb_array_elements(public.myr_app_admin_order('pgtap-ord-d') -> 'log') e), '["paid", "shipped", "delivered"]'::jsonb, '배송 완료 이력');

-- 숫자 — 열린 주문 중 예외(m · e) 가 들어간다
select ok((select (c ->> 'overdue')::int >= 2 and (c ->> 'overdue_oldest')::int >= 12 from (select public.myr_app_admin_order_counts() as c) x), '홈 숫자 — 배송 완료 예외 주문 수 · 가장 오래된 발송 날 수');
select is((select public.myr_app_admin_order_counts(now() - interval '30 days') -> 'overdue'), '0'::jsonb, '기준 시각 전에는 예외 없음');

-- 수취인 원문 — 열람 기록
select is(public.myr_app_admin_order_recipient('nope', '00000000-0000-4000-8000-0000000015a1'), '{"ok": false, "code": "NOT_FOUND"}'::jsonb, '없는 주문 수취인 NOT_FOUND');
select is(public.myr_app_admin_order_recipient('pgtap-ord-p', '00000000-0000-4000-8000-0000000015a1') -> 'recipient',
          '{"name": "강수아", "phone": "010-3312-7780", "address": "서울 마포구 월드컵북로 21 804호", "postcode": "03900"}'::jsonb, '수취인 원문');
select is((select jsonb_build_array(target_kind, action, actor) from public.myr_admin_actions where target_id = '00000000-0000-4000-8000-0000000015b1'),
          '["order", "recipient_view", "admin:00000000-0000-4000-8000-0000000015a1"]'::jsonb, '열람 기록 한 줄 — 운영자');
select is((select jsonb_agg(jsonb_build_array(e ->> 'by', e ->> 'action')) from jsonb_array_elements(public.myr_app_admin_order('pgtap-ord-p') -> 'log') e),
          '[["auto", "paid"], ["operator", "recipient_view"]]'::jsonb, '처리 이력에 열람이 보인다');

-- 0088 다시 정의 — 예외 기준이 목록 · 상세와 같다(m · e 만, m4 · e10 은 아직)
select is((select jsonb_agg(e ->> 'order_code' order by e ->> 'order_code') from jsonb_array_elements(public.myr_app_admin_undelivered()) e where e ->> 'seller' = '@pgtap.ord1'),
          '["pgtap-ord-e", "pgtap-ord-m"]'::jsonb, '배송 완료 예외 목록(0088) — 같은 기준');

select * from finish();
rollback;
