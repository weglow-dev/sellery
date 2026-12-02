-- pgTAP — 0134 운영 콘솔 주문 쓰기: 권한(새 인자) · 배송 완료일(발송일 이후 · 오늘 이전) · 허용 = 버튼(myr_admin_order_can)
--         · 이벗 발주된 줄에 송장 입력 · 운영 처리 기록(ship · fix_ship · deliver — 거절 · already 는 기록 없음) · 처리 이력이 두 줄로 보이지 않는다 · 지운 목록 함수
begin;
select plan(64);

-- 권한 — service_role 만
select function_privs_are('public', 'myr_app_admin_ship', '{text,text,text,uuid,text,text}'::text[], 'anon', '{}'::text[], 'anon 은 ship 불가');
select function_privs_are('public', 'myr_app_admin_ship', '{text,text,text,uuid,text,text}'::text[], 'authenticated', '{}'::text[], 'authenticated 도 ship 불가');
select function_privs_are('public', 'myr_app_admin_ship', '{text,text,text,uuid,text,text}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 ship 가능');
select function_privs_are('public', 'myr_app_admin_deliver', '{text,timestamptz,uuid}'::text[], 'anon', '{}'::text[], 'anon 은 deliver 불가');
select function_privs_are('public', 'myr_app_admin_deliver', '{text,timestamptz,uuid}'::text[], 'authenticated', '{}'::text[], 'authenticated 도 deliver 불가');
select function_privs_are('public', 'myr_app_admin_deliver', '{text,timestamptz,uuid}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 deliver 가능');
select function_privs_are('public', 'myr_deliver_date_ok', '{myr_orders,timestamptz,timestamptz}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 deliver_date_ok 불가');
select hasnt_function('public', 'myr_app_admin_ship_pending', '발송 대기 목록(0069)은 지웠다');
select hasnt_function('public', 'myr_app_admin_undelivered', '배송 완료 예외 목록(0088)은 지웠다');

-- 픽스처: p 결제 완료 · r 이벗 발주(배송 준비 중) · s 직접 입력 송장 배송 중(3일 전 발송) · d 배송 완료 · e 이벗 송장 배송 중
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values ('00000000-0000-4000-8000-0000000016a1', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'pgtap-adm-ordw@myr.test', '', now(), '{"provider":"email","providers":["email"]}', '{}', now(), now());
insert into public.sellers (id, name, handle, platform, active) values ('00000000-0000-4000-8000-0000000016e1', '쓰기 민지', '@pgtap.ordw', 'instagram', true);
insert into public.myr_products (id, code, seller_id, category, name, price, stock, status, icon)
values ('00000000-0000-4000-8000-0000000016f1', 'pgtap-ordw-a', '00000000-0000-4000-8000-0000000016e1', 'diet', '쓰기 젤리', 30000, 100, 'listed', 'grape');
insert into public.myr_orders (id, code, status, paid_at, created_at, buyer_name, shipping, order_name, items_amount)
values ('00000000-0000-4000-8000-0000000016b1', 'pgtap-ordw-p', 'PAID', now() - interval '2 days', now() - interval '2 days', '강수아', '{}', 'p', 30000),
       ('00000000-0000-4000-8000-0000000016b2', 'pgtap-ordw-r', 'PAID', now() - interval '2 days', now() - interval '2 days', '문재호', '{}', 'r', 30000),
       ('00000000-0000-4000-8000-0000000016b3', 'pgtap-ordw-s', 'PAID', now() - interval '6 days', now() - interval '6 days', '오지수', '{}', 's', 30000),
       ('00000000-0000-4000-8000-0000000016b4', 'pgtap-ordw-d', 'PAID', now() - interval '9 days', now() - interval '9 days', '정다은', '{}', 'd', 30000),
       ('00000000-0000-4000-8000-0000000016b5', 'pgtap-ordw-e', 'PAID', now() - interval '9 days', now() - interval '9 days', '이하늘', '{}', 'e', 30000);
insert into public.myr_order_items (id, order_id, product_id, seller_id, product_name, qty, unit_price, ship_status, courier, tracking_no, shipped_at, ebut_registered_at, delivered_at)
values ('00000000-0000-4000-8000-0000000016c1', '00000000-0000-4000-8000-0000000016b1', '00000000-0000-4000-8000-0000000016f1', '00000000-0000-4000-8000-0000000016e1', '쓰기 젤리', 1, 30000, 'PAID',      null, null, null, null, null),
       ('00000000-0000-4000-8000-0000000016c2', '00000000-0000-4000-8000-0000000016b2', '00000000-0000-4000-8000-0000000016f1', '00000000-0000-4000-8000-0000000016e1', '쓰기 젤리', 1, 30000, 'PREPARING', null, null, null, now() - interval '1 day', null),
       ('00000000-0000-4000-8000-0000000016c3', '00000000-0000-4000-8000-0000000016b3', '00000000-0000-4000-8000-0000000016f1', '00000000-0000-4000-8000-0000000016e1', '쓰기 젤리', 1, 30000, 'SHIPPING',  'CJ대한통운', '561200001003', now() - interval '3 days', null, null),
       ('00000000-0000-4000-8000-0000000016c4', '00000000-0000-4000-8000-0000000016b4', '00000000-0000-4000-8000-0000000016f1', '00000000-0000-4000-8000-0000000016e1', '쓰기 젤리', 1, 30000, 'DELIVERED', 'CJ대한통운', '561200001004', now() - interval '8 days', null, now() - interval '6 days'),
       ('00000000-0000-4000-8000-0000000016c5', '00000000-0000-4000-8000-0000000016b5', '00000000-0000-4000-8000-0000000016f1', '00000000-0000-4000-8000-0000000016e1', '쓰기 젤리', 1, 30000, 'SHIPPING',  '롯데택배', '238000001005', now() - interval '7 days', now() - interval '8 days', null);
update public.myr_orders set courier = 'CJ대한통운', tracking_no = '561200001003', shipped_at = now() - interval '3 days' where code = 'pgtap-ordw-s';
update public.myr_orders set courier = 'CJ대한통운', tracking_no = '561200001004', shipped_at = now() - interval '8 days' where code = 'pgtap-ordw-d';

create or replace function pg_temp.ord(p_code text) returns public.myr_orders language sql as $$ select * from public.myr_orders where code = p_code $$;
create or replace function pg_temp.acts(p_code text) returns jsonb language sql as $$
  select coalesce(jsonb_agg(jsonb_build_array(a.action, a.detail, a.actor) order by a.id), '[]'::jsonb) from public.myr_admin_actions a where a.target_id = (select id from public.myr_orders where code = p_code) $$;

-- 배송 중인 대상 줄 · 같은 송장 상자
select is((select jsonb_object_agg(o.code, public.myr_line_in_transit(o, i)) from public.myr_orders o join public.myr_order_items i on i.order_id = o.id where o.code in ('pgtap-ordw-p', 'pgtap-ordw-s', 'pgtap-ordw-d')),
          '{"pgtap-ordw-d": false, "pgtap-ordw-p": false, "pgtap-ordw-s": true}'::jsonb, '배송 중인 대상 줄 — 배송 중만(결제 완료 · 배송 완료 아님)');
select ok(public.myr_order_has_box(pg_temp.ord('pgtap-ordw-s'), 'CJ대한통운', '561200001003') and not public.myr_order_has_box(pg_temp.ord('pgtap-ordw-s'), '한진택배', '561200001003'),
          '같은 송장 상자 — 택배사 · 송장이 둘 다 같아야');

-- 배송 완료일 — 발송일(한국 날짜) 이후 · 오늘 이전
select is(public.myr_order_first_shipped_at(pg_temp.ord('pgtap-ordw-s')), now() - interval '3 days', '가장 이른 발송 시각(배송 중 줄)');
select ok(public.myr_deliver_date_ok(pg_temp.ord('pgtap-ordw-s'), now()), '오늘 — 된다');
select ok(public.myr_deliver_date_ok(pg_temp.ord('pgtap-ordw-s'), now() - interval '3 days'), '발송한 날 — 된다');
select ok(not public.myr_deliver_date_ok(pg_temp.ord('pgtap-ordw-s'), now() - interval '5 days'), '발송 전 날 — 안 된다(결제일 뒤여도)');
select ok(not public.myr_deliver_date_ok(pg_temp.ord('pgtap-ordw-s'), now() + interval '1 day'), '내일 — 안 된다');
-- 오전에 "오늘"을 고르면(그날 정오로 들어온다) — 한국 날짜로 비교해 된다(리뷰 재현 · 그전에는 오전 10시에 거절)
select ok(public.myr_deliver_date_ok(pg_temp.ord('pgtap-ordw-s'), (public.myr_kst_date(now()) + time '12:00') at time zone 'Asia/Seoul', (public.myr_kst_date(now()) + time '10:00') at time zone 'Asia/Seoul'),
          '오전 10시에 오늘(정오) — 된다');
select ok(not public.myr_deliver_date_ok(pg_temp.ord('pgtap-ordw-s'), (public.myr_kst_date(now()) + 1 + time '12:00') at time zone 'Asia/Seoul', (public.myr_kst_date(now()) + time '23:50') at time zone 'Asia/Seoul'),
          '밤 11시 50분에 내일(정오) — 안 된다');

-- 송장 입력 — 허용은 버튼과 같다
select is(public.myr_app_admin_ship('pgtap-ordw-d', 'CJ대한통운', '561299990000', '00000000-0000-4000-8000-0000000016a1', 'fix') ->> 'code', 'WRONG_STATUS', '배송 완료 주문 — 버튼이 없어 WRONG_STATUS(그전에는 정정됐다)');
select is(pg_temp.acts('pgtap-ordw-d'), '[]'::jsonb, '거절은 기록 없음');
select is(public.myr_app_admin_ship('pgtap-ordw-p', 'CJ대한통운', '5612-0000-1001', '00000000-0000-4000-8000-0000000016a1', 'ship') ->> 'ok', 'true', '결제 완료 주문 송장 입력');
select is(pg_temp.acts('pgtap-ordw-p'), '[["ship", {"courier": "CJ대한통운", "tracking_no": "561200001001"}, "admin:00000000-0000-4000-8000-0000000016a1"]]'::jsonb, '송장 입력 기록 — 택배사 · 운송장 · 운영자');
select is(public.myr_app_admin_ship('pgtap-ordw-p', 'CJ대한통운', '561200001001', '00000000-0000-4000-8000-0000000016a1', 'ship') ->> 'already', 'true', '같은 송장 — already');
select is(jsonb_array_length(pg_temp.acts('pgtap-ordw-p')), 1, 'already 는 기록 없음');
select is(public.myr_app_admin_ship('pgtap-ordw-p', '한진택배', '441000001001', '00000000-0000-4000-8000-0000000016a1', 'fix', '561200001001') ->> 'already', 'false', '송장 정정');
select is(pg_temp.acts('pgtap-ordw-p') -> 1, '["fix_ship", {"before": "561200001001", "courier": "한진택배", "tracking_no": "441000001001", "before_courier": "CJ대한통운"}, "admin:00000000-0000-4000-8000-0000000016a1"]'::jsonb,
          '정정 기록 — 이전 송장 · 새 송장');
select is(public.myr_app_admin_ship('pgtap-ordw-p', '한진택배', '441000001001', null, 'bogus') ->> 'code', 'BAD_MODE', '모르는 방식 BAD_MODE');
select is(public.myr_app_admin_ship('pgtap-ordw-p', '한진택배', '441000002002', null, 'ship') ->> 'code', 'WRONG_STATUS', '보낼 줄이 없는 주문에 송장 입력 — WRONG_STATUS(정정으로만)');

-- 크리에이터가 나눠 보내는 주문(리뷰 재현) — A 줄은 이벗이 CJ 로 발송(주문 칸도 그 송장) · B 줄은 아직 발송 전
insert into public.myr_orders (id, code, status, paid_at, created_at, buyer_name, shipping, order_name, items_amount, courier, tracking_no, shipped_at)
values ('00000000-0000-4000-8000-0000000016b6', 'pgtap-ordw-k', 'PAID', now() - interval '3 days', now() - interval '3 days', '한민지', '{}', 'k', 60000, 'CJ대한통운', '111122223333', now() - interval '1 day');
insert into public.myr_order_items (id, order_id, product_id, seller_id, product_name, qty, unit_price, ship_status, courier, tracking_no, shipped_at, ebut_registered_at)
values ('00000000-0000-4000-8000-0000000016c6', '00000000-0000-4000-8000-0000000016b6', '00000000-0000-4000-8000-0000000016f1', '00000000-0000-4000-8000-0000000016e1', 'A 젤리', 1, 30000, 'SHIPPING', 'CJ대한통운', '111122223333', now() - interval '1 day', now() - interval '2 days'),
       ('00000000-0000-4000-8000-0000000016c7', '00000000-0000-4000-8000-0000000016b6', '00000000-0000-4000-8000-0000000016f1', '00000000-0000-4000-8000-0000000016e1', 'B 스틱', 1, 30000, 'PAID', null, null, null, null);
select is((select public.myr_admin_order_can(o) from public.myr_orders o where o.code = 'pgtap-ordw-k'), '{"ship": true, "deliver": true, "fix_ship": true}'::jsonb, '나눠 보낸 주문 — 버튼 셋 다');
select is((select jsonb_build_array(r ->> 'courier', r ->> 'tracking_no') from (select public.myr_app_admin_ship('pgtap-ordw-k', '한진택배', '999988887777', null, 'ship') as r) x),
          '["한진택배", "999988887777"]'::jsonb, '나눠 보낸 주문에 송장 입력 — 응답 송장은 넣은 송장(배송 시작 메일도 이 송장)');
select is((select jsonb_object_agg(product_name, jsonb_build_array(ship_status, courier, tracking_no)) from public.myr_order_items where order_id = '00000000-0000-4000-8000-0000000016b6'),
          '{"A 젤리": ["SHIPPING", "CJ대한통운", "111122223333"], "B 스틱": ["SHIPPING", "한진택배", "999988887777"]}'::jsonb, '나눠 보낸 주문에 송장 입력 → 다른 상자 송장은 그대로');
select is((select jsonb_build_array(courier, tracking_no) from public.myr_orders where code = 'pgtap-ordw-k'), '["CJ대한통운", "111122223333"]'::jsonb, '주문 칸(첫 상자)도 그대로');
select is(public.myr_app_admin_ship('pgtap-ordw-k', 'CJ대한통운', '111122229999', null, 'fix', '111122223333') ->> 'ok', 'true', '송장 정정 — A 상자를 골라');
select is((select jsonb_object_agg(product_name, tracking_no) from public.myr_order_items where order_id = '00000000-0000-4000-8000-0000000016b6'),
          '{"A 젤리": "111122229999", "B 스틱": "999988887777"}'::jsonb, '정정은 고른 상자 송장을 단 줄만');
select is(public.myr_app_admin_ship('pgtap-ordw-k', '롯데택배', '238000005555', null, 'fix', '999988887777') ->> 'ok', 'true', '송장 정정 — 두 번째 상자(B)도 고를 수 있다');
select is((select jsonb_object_agg(product_name, jsonb_build_array(courier, tracking_no)) from public.myr_order_items where order_id = '00000000-0000-4000-8000-0000000016b6'),
          '{"A 젤리": ["CJ대한통운", "111122229999"], "B 스틱": ["롯데택배", "238000005555"]}'::jsonb, 'B 상자만 바뀌고 A 는 그대로');
select is((select jsonb_build_array(courier, tracking_no) from public.myr_orders where code = 'pgtap-ordw-k'), '["CJ대한통운", "111122229999"]'::jsonb, '주문 칸(대표 송장 · A)은 B 정정에 따라가지 않는다');

-- 배송 완료된 상자는 정정하지 않는다 — A 는 받음(1111) · B 는 배송 중(2222)
insert into public.myr_orders (id, code, status, paid_at, created_at, buyer_name, shipping, order_name, items_amount, courier, tracking_no, shipped_at)
values ('00000000-0000-4000-8000-0000000016b8', 'pgtap-ordw-m', 'PAID', now() - interval '6 days', now() - interval '6 days', '배현준', '{}', 'm', 60000, 'CJ대한통운', '111100001111', now() - interval '5 days');
insert into public.myr_order_items (id, order_id, product_id, seller_id, product_name, qty, unit_price, ship_status, courier, tracking_no, shipped_at, delivered_at)
values ('00000000-0000-4000-8000-0000000016c9', '00000000-0000-4000-8000-0000000016b8', '00000000-0000-4000-8000-0000000016f1', '00000000-0000-4000-8000-0000000016e1', 'A 젤리', 1, 30000, 'DELIVERED', 'CJ대한통운', '111100001111', now() - interval '5 days', now() - interval '3 days'),
       ('00000000-0000-4000-8000-0000000016ca', '00000000-0000-4000-8000-0000000016b8', '00000000-0000-4000-8000-0000000016f1', '00000000-0000-4000-8000-0000000016e1', 'B 스틱', 1, 30000, 'SHIPPING', '한진택배', '222200002222', now() - interval '2 days', null);
select is((select jsonb_object_agg(l ->> 'name', l -> 'in_transit') from jsonb_array_elements(public.myr_app_admin_order('pgtap-ordw-m') -> 'lines') l),
          '{"A 젤리": false, "B 스틱": true}'::jsonb, '상세 줄 in_transit — 정정 창은 배송 중 상자(B)만');
select is(public.myr_app_admin_ship('pgtap-ordw-m', '롯데택배', '238000009999', null, 'fix', '111100001111') ->> 'code', 'BOX_DELIVERED', '배송 완료된 상자(A) 정정 — BOX_DELIVERED');
select is((select jsonb_build_array((select tracking_no from public.myr_order_items where id = '00000000-0000-4000-8000-0000000016c9'),
                                    (select count(*)::int from public.myr_admin_actions where target_id = '00000000-0000-4000-8000-0000000016b8'))),
          '["111100001111", 0]'::jsonb, 'A 송장 그대로 · 기록 없음(메일 없음)');
select is(public.myr_app_admin_ship('pgtap-ordw-m', '롯데택배', '238000009999', null, 'fix', '222200002222') ->> 'ok', 'true', '배송 중 상자(B) 정정 — 된다');

-- 리뷰 재현 — 이벗 발주 주문에 운영이 한진 5555 입력 → 18시 이벗 수집이 줄을 CJ 7777 로(주문 칸은 5555 로 남음) → 정정
insert into public.myr_orders (id, code, status, paid_at, created_at, buyer_name, shipping, order_name, items_amount)
values ('00000000-0000-4000-8000-0000000016b7', 'pgtap-ordw-x', 'PAID', now() - interval '3 days', now() - interval '3 days', '조하나', '{}', 'x', 30000);
insert into public.myr_order_items (id, order_id, product_id, seller_id, product_name, qty, unit_price, ship_status, ebut_registered_at)
values ('00000000-0000-4000-8000-0000000016c8', '00000000-0000-4000-8000-0000000016b7', '00000000-0000-4000-8000-0000000016f1', '00000000-0000-4000-8000-0000000016e1', 'X 젤리', 1, 30000, 'PREPARING', now() - interval '2 days');
select is(public.myr_app_admin_ship('pgtap-ordw-x', '한진택배', '555555555555', null, 'ship') ->> 'ok', 'true', '배송 준비 중 주문에 송장 입력 5555');
select is(public.myr_app_admin_ship_line('00000000-0000-4000-8000-0000000016c8', 'CJ대한통운', '777777777777') ->> 'ok', 'true', '18시 이벗 수집이 줄을 7777 로');
select is((select jsonb_build_array((select tracking_no from public.myr_order_items where id = '00000000-0000-4000-8000-0000000016c8'), (select tracking_no from public.myr_orders where code = 'pgtap-ordw-x'))),
          '["777777777777", "555555555555"]'::jsonb, '줄은 7777 · 주문 칸은 5555 로 어긋난다');
select is(public.myr_app_admin_ship('pgtap-ordw-x', '롯데택배', '333333333333', null, 'fix', '555555555555') ->> 'code', 'STALE_BOX', '이제 없는 송장(5555)을 고르면 STALE_BOX — 아무것도 바꾸지 않는다');
select is((select count(*)::int from public.myr_admin_actions where target_id = '00000000-0000-4000-8000-0000000016b7' and action = 'fix_ship'), 0, 'STALE_BOX 는 기록 없음(메일도 없음)');
select is((select jsonb_build_array(r ->> 'courier', r ->> 'tracking_no') from (select public.myr_app_admin_ship('pgtap-ordw-x', '롯데택배', '333333333333', null, 'fix', '777777777777') as r) x),
          '["롯데택배", "333333333333"]'::jsonb, '화면의 상자(7777)를 고르면 정정 — 응답(메일) 송장 3333');
select is((select jsonb_build_array((select tracking_no from public.myr_order_items where id = '00000000-0000-4000-8000-0000000016c8'), (select tracking_no from public.myr_orders where code = 'pgtap-ordw-x'))),
          '["333333333333", "333333333333"]'::jsonb, '줄이 3333 · 어느 줄에도 없던 주문 칸(5555)도 3333 으로 따라온다');
select is((select a.detail from public.myr_admin_actions a where a.target_id = '00000000-0000-4000-8000-0000000016b7' and a.action = 'fix_ship'),
          '{"before": "777777777777", "courier": "롯데택배", "tracking_no": "333333333333", "before_courier": "CJ대한통운"}'::jsonb, '정정 기록 — 실제 상자의 이전 송장(7777)');

-- 이벗 발주된 줄(배송 준비 중)에도 송장 입력 — 18시 이벗 수집이 이벗 송장으로 바꿀 수 있다(창 안내)
select is(public.myr_app_admin_ship('pgtap-ordw-r', 'CJ대한통운', '561200001002', null, 'ship') ->> 'ok', 'true', '배송 준비 중 주문 송장 입력');
select is((select jsonb_build_array(ship_status, tracking_no) from public.myr_order_items where id = '00000000-0000-4000-8000-0000000016c2'), '["SHIPPING", "561200001002"]'::jsonb, '이벗 발주 줄도 배송 중');
select is(pg_temp.acts('pgtap-ordw-r') -> 0 ->> 2, 'script', '운영자 없음은 script');

-- 배송 완료
select is(public.myr_app_admin_deliver('pgtap-ordw-p', public.myr_kst_date(now())::timestamp at time zone 'Asia/Seoul', '00000000-0000-4000-8000-0000000016a1') ->> 'ok', 'true', '오늘 송장 넣은 주문 — 오늘(0시) 배송 완료(발송한 날)');
select is((select delivered_at >= shipped_at from public.myr_order_items where id = '00000000-0000-4000-8000-0000000016c1'), true, '같은 날이면 배송 완료 시각은 발송 시각보다 이르지 않다(마지막 발송 시각으로)');
-- 기록 시각은 지금을 넘지 않는다 — 오늘 정오가 아직 안 왔을 때 오늘을 고르면 지금으로(한국 자정 직전에는 날짜가 바뀌어 건너뛴다)
select is(case when public.myr_kst_date(now() + interval '2 hours') = public.myr_kst_date(now())
               then (select (public.myr_app_admin_deliver('pgtap-ordw-x', now() + interval '2 hours') ->> 'delivered_at')::timestamptz <= now())
               else true end, true, '미래 시각으로 기록하지 않는다(지금으로)');
select is((select jsonb_build_array(r ->> 'code', (r ->> 'shipped_at')::timestamptz = now() - interval '3 days') from (select public.myr_app_admin_deliver('pgtap-ordw-s', now() - interval '5 days', '00000000-0000-4000-8000-0000000016a1') as r) x),
          '["BAD_DATE", true]'::jsonb, '발송 전 날짜 — BAD_DATE + 발송 시각');
select is(public.myr_app_admin_deliver('pgtap-ordw-s', now() - interval '1 day', '00000000-0000-4000-8000-0000000016a1') ->> 'delivered', '1', '배송 완료 기록 — 배송 중 줄 1개');
select is((select jsonb_build_array(a ->> 0, (a -> 1 ->> 'delivered_at')::timestamptz = now() - interval '1 day', a -> 1 -> 'lines') from (select pg_temp.acts('pgtap-ordw-s') -> 0 as a) x),
          '["deliver", true, 1]'::jsonb, '배송 완료 기록 — 배송일 · 줄 수');
select is(public.myr_app_admin_deliver('pgtap-ordw-s', null, '00000000-0000-4000-8000-0000000016a1') ->> 'already', 'true', '다시 — already');
select is(jsonb_array_length(pg_temp.acts('pgtap-ordw-s')), 1, 'already 는 기록 없음');
select is(public.myr_app_admin_deliver('pgtap-ordw-p', null) ->> 'already', 'true', '이미 완료된 주문 — already');

-- 처리 이력 — 운영이 넣은 송장 · 기록한 배송 완료는 운영 기록 한 줄로(자동 줄과 겹치지 않는다)
select is((select jsonb_agg(jsonb_build_array(e ->> 'by', e ->> 'action')) from jsonb_array_elements(public.myr_app_admin_order('pgtap-ordw-p') -> 'log') e),
          '[["auto", "paid"], ["operator", "ship"], ["operator", "fix_ship"], ["operator", "deliver"]]'::jsonb, '직접 입력 · 정정 · 배송 완료 — 운영 기록만(자동 송장 · 배송 완료 줄 없음)');
select is((select jsonb_agg(jsonb_build_array(e ->> 'by', e ->> 'action')) from jsonb_array_elements(public.myr_app_admin_order('pgtap-ordw-s') -> 'log') e),
          '[["auto", "paid"], ["auto", "shipped"], ["operator", "deliver"]]'::jsonb, '스크립트 때 넣은 송장은 자동 줄 · 배송 완료는 운영 기록');
select is((select jsonb_agg(jsonb_build_array(e ->> 'by', e ->> 'action')) from jsonb_array_elements(public.myr_app_admin_order('pgtap-ordw-e') -> 'log') e),
          '[["auto", "paid"], ["auto", "ebut_registered"], ["auto", "shipped"]]'::jsonb, '이벗 송장은 그대로 자동 줄');

select * from finish();
rollback;
