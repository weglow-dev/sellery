-- pgTAP — 0145 운영 콘솔 예외 환불: 권한 · 상태(ok · claim · 대상 아님) · 버튼 = RPC 허용 · 확인 RPC 거부 코드 전부 · 상세 응답(금액 = precheck)
--         · 운영 처리 기록 exception_refund · 처리 이력에서 같은 토스 취소 줄은 빠진다 · 환불 기록 뒤 대상 아님
begin;
select plan(46);

-- 권한 — service_role 만
select function_privs_are('public', 'myr_app_admin_order_refund_check', '{text,text}'::text[], 'anon', '{}'::text[], 'anon 은 refund_check 불가');
select function_privs_are('public', 'myr_app_admin_order_refund_check', '{text,text}'::text[], 'authenticated', '{}'::text[], 'authenticated 도 refund_check 불가');
select function_privs_are('public', 'myr_app_admin_order_refund_check', '{text,text}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 refund_check 가능');
select function_privs_are('public', 'myr_app_admin_order_refund_log', '{text,text,integer,uuid,integer}'::text[], 'anon', '{}'::text[], 'anon 은 refund_log 불가');
select function_privs_are('public', 'myr_app_admin_order_refund_log', '{text,text,integer,uuid,integer}'::text[], 'authenticated', '{}'::text[], 'authenticated 도 refund_log 불가');
select function_privs_are('public', 'myr_app_admin_order_refund_log', '{text,text,integer,uuid,integer}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 refund_log 가능');
select function_privs_are('public', 'myr_admin_order_refund_state', '{myr_orders}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 refund_state 불가');
select function_privs_are('public', 'myr_refund_reason_max', '{}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 reason_max 불가');
select function_privs_are('public', 'myr_order_ebut_waiting', '{myr_orders}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 ebut_waiting 불가');

-- 픽스처: a 결제 완료(배송비 3천) · b 배송 완료 + 처리 대기 요청 · c 입금 대기 · d 전액 환불 · e 부분 환불(남은 1개) · f 배송 완료 + 끝난 요청
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values ('00000000-0000-4000-8000-0000000025a1', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'pgtap-adm-ref@myr.test', '', now(), '{"provider":"email","providers":["email"]}', '{}', now(), now());
insert into public.sellers (id, name, handle, platform, active) values ('00000000-0000-4000-8000-0000000025e1', '환불 민지', '@pgtap.oref', 'instagram', true);
insert into public.myr_products (id, code, seller_id, category, name, price, stock, status, icon)
values ('00000000-0000-4000-8000-0000000025f1', 'pgtap-oref-a', '00000000-0000-4000-8000-0000000025e1', 'diet', '환불 젤리', 30000, 100, 'listed', 'grape');
insert into public.myr_orders (id, code, status, paid_at, created_at, buyer_name, shipping, order_name, items_amount, shipping_fee, refund_amount)
values ('00000000-0000-4000-8000-0000000025b1', 'pgtap-oref-a', 'PAID',             now() - interval '2 days', now() - interval '2 days', '강수아', '{}', 'a', 30000, 3000, 0),
       ('00000000-0000-4000-8000-0000000025b2', 'pgtap-oref-b', 'PAID',             now() - interval '9 days', now() - interval '9 days', '문재호', '{}', 'b', 30000, 0, 0),
       ('00000000-0000-4000-8000-0000000025b3', 'pgtap-oref-c', 'WAITING_DEPOSIT',  null,                      now() - interval '1 day',  '오지수', '{}', 'c', 30000, 0, 0),
       ('00000000-0000-4000-8000-0000000025b4', 'pgtap-oref-d', 'REFUNDED',         now() - interval '5 days', now() - interval '5 days', '정다은', '{}', 'd', 30000, 0, 30000),
       ('00000000-0000-4000-8000-0000000025b5', 'pgtap-oref-e', 'PARTIAL_REFUNDED', now() - interval '5 days', now() - interval '5 days', '이하늘', '{}', 'e', 60000, 0, 30000),
       ('00000000-0000-4000-8000-0000000025b6', 'pgtap-oref-f', 'PAID',             now() - interval '9 days', now() - interval '9 days', '한민지', '{}', 'f', 30000, 0, 0);
insert into public.myr_order_items (id, order_id, product_id, seller_id, product_name, qty, unit_price, ship_status, status, refunded_qty, refund_amount, refunded_at, delivered_at)
values ('00000000-0000-4000-8000-0000000025c1', '00000000-0000-4000-8000-0000000025b1', '00000000-0000-4000-8000-0000000025f1', '00000000-0000-4000-8000-0000000025e1', '환불 젤리', 1, 30000, 'PAID',      'PAID',     0, 0,     null,                      null),
       ('00000000-0000-4000-8000-0000000025c2', '00000000-0000-4000-8000-0000000025b2', '00000000-0000-4000-8000-0000000025f1', '00000000-0000-4000-8000-0000000025e1', '환불 젤리', 1, 30000, 'DELIVERED', 'PAID',     0, 0,     null,                      now() - interval '3 days'),
       ('00000000-0000-4000-8000-0000000025c3', '00000000-0000-4000-8000-0000000025b3', '00000000-0000-4000-8000-0000000025f1', '00000000-0000-4000-8000-0000000025e1', '환불 젤리', 1, 30000, 'PAID',      'PAID',     0, 0,     null,                      null),
       ('00000000-0000-4000-8000-0000000025c4', '00000000-0000-4000-8000-0000000025b4', '00000000-0000-4000-8000-0000000025f1', '00000000-0000-4000-8000-0000000025e1', '환불 젤리', 1, 30000, 'PAID',      'REFUNDED', 1, 30000, now() - interval '4 days', null),
       ('00000000-0000-4000-8000-0000000025c5', '00000000-0000-4000-8000-0000000025b5', '00000000-0000-4000-8000-0000000025f1', '00000000-0000-4000-8000-0000000025e1', '환불 젤리', 2, 30000, 'SHIPPING',  'PARTIAL_REFUNDED', 1, 30000, now() - interval '4 days', null),
       ('00000000-0000-4000-8000-0000000025c6', '00000000-0000-4000-8000-0000000025b6', '00000000-0000-4000-8000-0000000025f1', '00000000-0000-4000-8000-0000000025e1', '환불 젤리', 1, 30000, 'DELIVERED', 'PAID',     0, 0,     null,                      now() - interval '3 days');
insert into public.myr_refund_requests (code, order_id, order_item_id, seller_id, product_id, kind, qty, reason, status, resolution, decided_at, decided_role, needs_collect, needs_refund, needs_reship)
values ('pgoref1', '00000000-0000-4000-8000-0000000025b2', '00000000-0000-4000-8000-0000000025c2', '00000000-0000-4000-8000-0000000025e1', '00000000-0000-4000-8000-0000000025f1',
        'refund', 1, '단순 변심', 'pending', null, null, null, false, false, false),
       ('pgoref2', '00000000-0000-4000-8000-0000000025b6', '00000000-0000-4000-8000-0000000025c6', '00000000-0000-4000-8000-0000000025e1', '00000000-0000-4000-8000-0000000025f1',
        'exchange', 1, '파손 · 누액', 'done', 'reship', now() - interval '1 day', 'seller', false, false, true);

create or replace function pg_temp.ord(p_code text) returns public.myr_orders language sql as $$ select * from public.myr_orders where code = p_code $$;
create or replace function pg_temp.detail(p_code text) returns jsonb language sql as $$ select public.myr_app_admin_order(p_code) $$;

-- 상태 — ok · claim · 대상 아님
select is((select jsonb_object_agg(c, public.myr_admin_order_refund_state(pg_temp.ord(c))) from unnest(array['pgtap-oref-a','pgtap-oref-b','pgtap-oref-c','pgtap-oref-d','pgtap-oref-e','pgtap-oref-f']) c),
          '{"pgtap-oref-a": "ok", "pgtap-oref-b": "claim", "pgtap-oref-c": null, "pgtap-oref-d": null, "pgtap-oref-e": "ok", "pgtap-oref-f": "ok"}'::jsonb,
          '결제 완료 · 부분 환불 · 끝난 요청만 있는 배송 완료는 ok · 처리 대기 요청은 claim · 입금 대기 · 전액 환불은 대상 아님');
select is(public.myr_admin_order_open_claim(pg_temp.ord('pgtap-oref-b')), 'pgoref1', '잠근 요청 — 진행 중인 요청 코드');
select is(public.myr_admin_order_open_claim(pg_temp.ord('pgtap-oref-f')), null, '끝난 요청은 잠그지 않는다');
update public.myr_refund_requests set status = 'progress', resolution = 'refund', decided_at = now(), decided_role = 'seller', needs_refund = true where code = 'pgoref1';
select is(public.myr_admin_order_refund_state(pg_temp.ord('pgtap-oref-b')), 'claim', '진행 중 요청도 잠근다');

-- 상세 응답 — 금액은 실제 환불과 같은 precheck(줄 비움 = 남은 줄 전부 · 다 환불되면 배송비 포함)
select is(pg_temp.detail('pgtap-oref-a') -> 'refund', '{"state": "ok", "claim": null, "amount": 33000, "ebut_waiting": 0, "reason_max": 200}'::jsonb, '결제 완료 — 상품 + 배송비 33,000원');
select is((pg_temp.detail('pgtap-oref-a') -> 'refund' ->> 'amount')::integer, (public.myr_app_refund_precheck('00000000-0000-4000-8000-0000000025b1', '[]'::jsonb, 'admin', null) ->> 'refund_amount')::integer,
          '상세 금액 = precheck refund_amount(같은 함수)');
select is(pg_temp.detail('pgtap-oref-e') -> 'refund' -> 'amount', '30000'::jsonb, '부분 환불 — 남은 1개만');
select is(pg_temp.detail('pgtap-oref-b') -> 'refund', '{"state": "claim", "claim": "pgoref1", "amount": null, "ebut_waiting": 0, "reason_max": 200}'::jsonb, '잠김 — 요청 코드 · 금액 없음');
select is(pg_temp.detail('pgtap-oref-c') -> 'refund', 'null'::jsonb, '입금 대기 — refund 없음');
select is(pg_temp.detail('pgtap-oref-a') -> 'row' -> 'console' -> 'can', '{"ship": true, "deliver": false, "fix_ship": false}'::jsonb, '목록 · 상세 줄의 can 은 그대로(예외 환불은 refund.state 로만 — 목록 줄마다 계산하지 않는다)');

-- 확인 RPC — 거부 코드 전부
select is(public.myr_app_admin_order_refund_check('pgtap-oref-zz', '오배송') ->> 'code', 'NOT_FOUND', '없는 주문 NOT_FOUND');
select is(public.myr_app_admin_order_refund_check('pgtap-oref-a', '   ') ->> 'code', 'REASON_REQUIRED', '사유 비움 REASON_REQUIRED');
select is(public.myr_app_admin_order_refund_check('pgtap-oref-a', null) ->> 'code', 'REASON_REQUIRED', '사유 null REASON_REQUIRED');
select is(public.myr_app_admin_order_refund_check('pgtap-oref-a', repeat('가', 201)), '{"ok": false, "code": "BAD_REASON", "max": 200}'::jsonb, '사유 201자 BAD_REASON + max');
select is(public.myr_app_admin_order_refund_check('pgtap-oref-a', repeat('가', 200)) ->> 'ok', 'true', '사유 200자 — 된다');
select is(public.myr_app_admin_order_refund_check('pgtap-oref-b', '오배송'), '{"ok": false, "code": "CLAIM_OPEN", "claim": "pgoref1"}'::jsonb, '진행 중 요청 CLAIM_OPEN + 요청 코드');
select is(public.myr_app_admin_order_refund_check('pgtap-oref-c', '오배송') ->> 'code', 'WRONG_STATUS', '입금 대기 WRONG_STATUS');
select is(public.myr_app_admin_order_refund_check('pgtap-oref-d', '오배송') ->> 'code', 'WRONG_STATUS', '전액 환불 WRONG_STATUS');
select is(public.myr_app_admin_order_refund_check(' PGTAP-OREF-A ', ' 오배송 '), jsonb_build_object('ok', true, 'order_id', '00000000-0000-4000-8000-0000000025b1', 'order_code', 'pgtap-oref-a', 'ebut_waiting', 0),
          '주문번호는 대소문자 · 공백 무시 — 주문 id 를 돌려준다(이벗 발주 줄 없음 0)');

-- 이벗에 발주됐고 아직 안 나간 줄 수 — 환불해도 이벗 주문은 그대로(취소 API 없음)라 창 · 알림 · 기록이 이 수를 쓴다
update public.myr_order_items set ship_status = 'PREPARING', ebut_registered_at = now() where id = '00000000-0000-4000-8000-0000000025c1';
select is(public.myr_order_ebut_waiting(pg_temp.ord('pgtap-oref-a')), 1, '이벗 발주 + 배송 준비 중 — 1줄');
select is(public.myr_app_admin_order_refund_check('pgtap-oref-a', '오배송') -> 'ebut_waiting', '1'::jsonb, '확인 응답에 환불 직전 이벗 발주 줄 수');
select is(pg_temp.detail('pgtap-oref-a') -> 'refund' -> 'ebut_waiting', '1'::jsonb, '상세 응답에도 같은 수');
update public.myr_order_items set ship_status = 'PREPARING', ebut_registered_at = null where id = '00000000-0000-4000-8000-0000000025c5';
select is(public.myr_order_ebut_waiting(pg_temp.ord('pgtap-oref-e')), 0, '이벗에 발주하지 않은 배송 준비 중 줄은 세지 않는다');
update public.myr_order_items set ship_status = 'SHIPPING', ebut_registered_at = now() where id = '00000000-0000-4000-8000-0000000025c5';
select is(public.myr_order_ebut_waiting(pg_temp.ord('pgtap-oref-e')), 0, '이미 배송 중인 줄은 세지 않는다');
update public.myr_order_items set ship_status = 'PREPARING', ebut_registered_at = now() where id = '00000000-0000-4000-8000-0000000025c4';
select is(public.myr_order_ebut_waiting(pg_temp.ord('pgtap-oref-d')), 0, '이미 환불된 줄은 세지 않는다');

-- 운영 처리 기록 · 처리 이력
select is(public.myr_app_admin_order_refund_log('pgtap-oref-zz', '오배송', 33000, null) ->> 'code', 'NOT_FOUND', '기록 — 없는 주문 NOT_FOUND');
select is(public.myr_app_admin_order_refund_log('pgtap-oref-a', ' 택배 분실 ', 33000, '00000000-0000-4000-8000-0000000025a1', 1) ->> 'ok', 'true', '기록');
select is((select jsonb_build_array(a.action, a.detail, a.actor) from public.myr_admin_actions a where a.target_id = '00000000-0000-4000-8000-0000000025b1'),
          '["exception_refund", {"amount": 33000, "reason": "택배 분실", "ebut_waiting": 1}, "admin:00000000-0000-4000-8000-0000000025a1"]'::jsonb, '기록 — 금액 · 사유(공백 정리) · 운영자 · 이벗 발주 줄 수');
select is(public.myr_app_admin_order_refund_log('pgtap-oref-f', '오배송', 1000, '00000000-0000-4000-8000-0000000025a1') ->> 'ok', 'true', '기록 — 이벗 발주 줄 수 없이(기본 0)');
select is((select a.detail from public.myr_admin_actions a where a.target_id = '00000000-0000-4000-8000-0000000025b6' and a.action = 'exception_refund'),
          '{"amount": 1000, "reason": "오배송"}'::jsonb, '이벗 발주 줄이 없으면 기록에 그 칸을 넣지 않는다');
-- 같은 금액 · 사유의 토스 취소가 붙으면 처리 이력에서는 운영 기록 한 줄만(다른 취소는 그대로)
update public.myr_orders set raw_cancel = jsonb_build_object('cancels', jsonb_build_array(
         jsonb_build_object('canceledAt', to_char(now() at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'), 'cancelAmount', 33000, 'cancelReason', '택배 분실', 'cancelStatus', 'DONE'),
         jsonb_build_object('canceledAt', to_char((now() - interval '1 day') at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'), 'cancelAmount', 1000, 'cancelReason', '다른 취소', 'cancelStatus', 'DONE')))
 where code = 'pgtap-oref-a';
select is((select jsonb_agg(jsonb_build_array(e ->> 'by', e ->> 'action') order by e ->> 'action') from jsonb_array_elements(public.myr_admin_order_log(pg_temp.ord('pgtap-oref-a'))) e
            where e ->> 'action' in ('refund', 'exception_refund')),
          '[["operator", "exception_refund"], ["auto", "refund"]]'::jsonb, '처리 이력 — 예외 환불은 운영 기록 한 줄 · 다른 토스 취소는 자동 줄로 남는다');
select is((select e -> 'detail' -> 'amount' from jsonb_array_elements(public.myr_admin_order_log(pg_temp.ord('pgtap-oref-a'))) e where e ->> 'action' = 'refund'), '1000'::jsonb, '남은 자동 줄은 다른 취소(1,000원)');

-- 환불 기록(refundItems 가 부르는 같은 record · actor admin · 줄 비움) 뒤에는 대상 아님
select is(public.myr_app_refund_record('00000000-0000-4000-8000-0000000025b5', '[]'::jsonb, 'admin', null, '택배 분실', 30000) ->> 'ok', 'true', '부분 환불 주문 남은 줄 환불 기록');
select is(jsonb_build_array((pg_temp.ord('pgtap-oref-e')).status, public.myr_admin_order_refund_state(pg_temp.ord('pgtap-oref-e'))), '["REFUNDED", null]'::jsonb, '다 환불되면 REFUNDED · 대상 아님');

-- 환불 기록이 사유를 자르는 길이 = myr_refund_reason_max(0120 의 200 그대로 — 결과 같음)
select is(public.myr_refund_reason_max(), 200, '환불 사유 한도 200');
select is(public.myr_app_refund_record('00000000-0000-4000-8000-0000000025b6', '[]'::jsonb, 'admin', null, repeat('가', 250), 30000) ->> 'status', 'REFUNDED', '250자 사유로 환불 기록');
select is((select jsonb_build_array(char_length(o.refund_reason), (select char_length(i.refund_reason) from public.myr_order_items i where i.order_id = o.id)) from public.myr_orders o where o.code = 'pgtap-oref-f'),
          '[200, 200]'::jsonb, '주문 · 줄 사유는 200자로 잘려 기록된다');

select * from finish();
rollback;
