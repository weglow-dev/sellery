-- pgTAP — 0140 운영 콘솔 고객 문의: 권한 · 답변 기한(교환 · 환불 요청 · 문의 같은 설정) · 48시간 넘은 미답변 · 반려 요청
--         · 목록 탭(문의 · 교환 · 환불 · 48시간 넘은 미답변 · 답변 완료) · 가림 · 상세 · 답변은 한 번(크리에이터 · 운영 — ANSWERED) · 숫자
begin;
select plan(38);

-- 권한 — service_role 만
select function_privs_are('public', 'myr_app_admin_inquiries', '{text,text,timestamptz}'::text[], 'anon', '{}'::text[], 'anon 은 inquiries 불가');
select function_privs_are('public', 'myr_app_admin_inquiries', '{text,text,timestamptz}'::text[], 'authenticated', '{}'::text[], 'authenticated 도 inquiries 불가');
select function_privs_are('public', 'myr_app_admin_inquiries', '{text,text,timestamptz}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 inquiries 가능');
select function_privs_are('public', 'myr_app_admin_inquiry', '{text,timestamptz}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 inquiry 불가');
select function_privs_are('public', 'myr_app_admin_cs_counts', '{timestamptz}'::text[], 'anon', '{}'::text[], 'anon 은 cs_counts 불가');
select function_privs_are('public', 'myr_cs_overdue', '{myr_cs_conversations,timestamptz}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 cs_overdue 불가');

create temp table _c0 as select public.myr_app_admin_cs_counts() as c;

-- 픽스처: 문의 w 답변 대기(1시간 전) · l 답변 대기(50시간 전) · a 답변 완료 · x 종료 / 요청 p 승인 전(오늘) · o 승인 전(3일 전) · r 반려 · g 진행 중
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values ('00000000-0000-4000-8000-0000000022a9', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'pgtap-adm-cs@myr.test', '', now(), '{"provider":"email","providers":["email"]}', '{}', now(), now());
insert into public.sellers (id, name, handle, platform, active) values ('00000000-0000-4000-8000-0000000022e1', '문의 민지', '@pgtap.cs', 'instagram', true);
insert into public.myr_products (id, code, seller_id, category, name, price, stock, status, icon)
values ('00000000-0000-4000-8000-0000000022f1', 'pgtap-cs-a', '00000000-0000-4000-8000-0000000022e1', 'diet', '문의 젤리', 30000, 10, 'listed', 'grape');
insert into public.myr_cs_conversations (id, code, product_id, seller_id, buyer_name, type, status, last_message_at, replied_at, closed_at, created_at)
values ('00000000-0000-4000-8000-0000000022c1', 'cs990001', '00000000-0000-4000-8000-0000000022f1', '00000000-0000-4000-8000-0000000022e1', '피지탭일', '상품 문의', 'OPEN', now() - interval '1 hour', null, null, now() - interval '1 hour'),
       ('00000000-0000-4000-8000-0000000022c2', 'cs990002', '00000000-0000-4000-8000-0000000022f1', '00000000-0000-4000-8000-0000000022e1', '피지탭이', '배송 문의', 'OPEN', now() - interval '50 hours', null, null, now() - interval '50 hours'),
       ('00000000-0000-4000-8000-0000000022c3', 'cs990003', '00000000-0000-4000-8000-0000000022f1', '00000000-0000-4000-8000-0000000022e1', '피지탭삼', '기타', 'ANSWERED', now() - interval '3 hours', now() - interval '3 hours', null, now() - interval '5 hours'),
       ('00000000-0000-4000-8000-0000000022c4', 'cs990004', '00000000-0000-4000-8000-0000000022f1', '00000000-0000-4000-8000-0000000022e1', '피지탭사', '기타', 'CLOSED', now() - interval '9 hours', null, now() - interval '9 hours', now() - interval '10 hours');
insert into public.myr_cs_messages (conversation_id, sender, actor_role, body, created_at)
values ('00000000-0000-4000-8000-0000000022c1', 'customer', 'customer', '언제 오나요', now() - interval '1 hour'),
       ('00000000-0000-4000-8000-0000000022c2', 'customer', 'customer', '아직 안 왔어요', now() - interval '50 hours'),
       ('00000000-0000-4000-8000-0000000022c3', 'customer', 'customer', '성분이 궁금해요', now() - interval '5 hours'),
       ('00000000-0000-4000-8000-0000000022c3', 'seller', 'seller', '알려 드릴게요', now() - interval '3 hours');
insert into public.myr_orders (id, code, status, paid_at, created_at, buyer_name, shipping, order_name, items_amount)
values ('00000000-0000-4000-8000-0000000022b1', 'pgtap-cs-o', 'PAID', now() - interval '6 days', now() - interval '6 days', '피지탭오', '{}', 'o', 120000);
insert into public.myr_order_items (id, order_id, product_id, seller_id, product_name, option_name, qty, unit_price, ship_status)
values ('00000000-0000-4000-8000-0000000022d1', '00000000-0000-4000-8000-0000000022b1', '00000000-0000-4000-8000-0000000022f1', '00000000-0000-4000-8000-0000000022e1', '문의 젤리', '', 1, 30000, 'DELIVERED'),
       ('00000000-0000-4000-8000-0000000022d2', '00000000-0000-4000-8000-0000000022b1', '00000000-0000-4000-8000-0000000022f1', '00000000-0000-4000-8000-0000000022e1', '문의 젤리', '맛2', 1, 30000, 'DELIVERED'),
       ('00000000-0000-4000-8000-0000000022d3', '00000000-0000-4000-8000-0000000022b1', '00000000-0000-4000-8000-0000000022f1', '00000000-0000-4000-8000-0000000022e1', '문의 젤리', '맛3', 1, 30000, 'DELIVERED'),
       ('00000000-0000-4000-8000-0000000022d4', '00000000-0000-4000-8000-0000000022b1', '00000000-0000-4000-8000-0000000022f1', '00000000-0000-4000-8000-0000000022e1', '문의 젤리', '맛4', 1, 30000, 'DELIVERED');
insert into public.myr_refund_requests (id, code, order_id, order_item_id, seller_id, product_id, kind, qty, reason, status, resolution, decided_at, created_at)
values ('00000000-0000-4000-8000-0000000022a1', 'rq990001', '00000000-0000-4000-8000-0000000022b1', '00000000-0000-4000-8000-0000000022d1', '00000000-0000-4000-8000-0000000022e1', '00000000-0000-4000-8000-0000000022f1', 'refund', 1, '단순 변심', 'pending', null, null, now() - interval '2 hours'),
       ('00000000-0000-4000-8000-0000000022a2', 'rq990002', '00000000-0000-4000-8000-0000000022b1', '00000000-0000-4000-8000-0000000022d2', '00000000-0000-4000-8000-0000000022e1', '00000000-0000-4000-8000-0000000022f1', 'exchange', 1, '파손 · 누액', 'pending', null, null, now() - interval '3 days'),
       ('00000000-0000-4000-8000-0000000022a3', 'rq990003', '00000000-0000-4000-8000-0000000022b1', '00000000-0000-4000-8000-0000000022d3', '00000000-0000-4000-8000-0000000022e1', '00000000-0000-4000-8000-0000000022f1', 'refund', 1, '단순 변심', 'rejected', null, now() - interval '1 day', now() - interval '4 days'),
       ('00000000-0000-4000-8000-0000000022a4', 'rq990004', '00000000-0000-4000-8000-0000000022b1', '00000000-0000-4000-8000-0000000022d4', '00000000-0000-4000-8000-0000000022e1', '00000000-0000-4000-8000-0000000022f1', 'refund', 1, '오배송', 'progress', 'refund', now() - interval '1 day', now() - interval '4 days');

create or replace function pg_temp.cv(c text) returns public.myr_cs_conversations language sql as $$ select * from public.myr_cs_conversations where code = c $$;
create or replace function pg_temp.rq(c text) returns public.myr_refund_requests language sql as $$ select * from public.myr_refund_requests where code = c $$;
create or replace function pg_temp.codes(t text) returns jsonb language sql as
  $$ select coalesce(jsonb_agg(e ->> 'code' order by e ->> 'code'), '[]'::jsonb) from jsonb_array_elements(public.myr_app_admin_inquiries(t, '피지탭') -> 'rows') e $$;

-- 답변 기한 — 교환 · 환불 요청과 문의가 같은 설정(기본 2일)
select is(public.myr_answer_window(), interval '2 days', '답변 기한 — 설정 2일(48시간)');
select is((select jsonb_object_agg(c, public.myr_cs_overdue(pg_temp.cv(c), now())) from unnest(array['cs990001','cs990002','cs990003','cs990004']) c),
          '{"cs990001": false, "cs990002": true, "cs990003": false, "cs990004": false}'::jsonb, '48시간 넘은 미답변 — 답변 대기 + 마지막 고객 메시지 50시간 전만');
select is((select jsonb_object_agg(c, jsonb_build_array(public.myr_claim_overdue(pg_temp.rq(c), now()), public.myr_claim_rejected(pg_temp.rq(c)))) from unnest(array['rq990001','rq990002','rq990003','rq990004']) c),
          '{"rq990001": [false, false], "rq990002": [true, false], "rq990003": [false, true], "rq990004": [false, false]}'::jsonb, '요청 — 기한 지남(승인 전 3일 전) · 반려');
select is(public.myr_claim_due_json(pg_temp.rq('rq990002'), now()) -> 'overdue', 'true'::jsonb, '요청 기한 칸도 같은 판정(myr_claim_overdue)');

-- 목록 탭 — 우리 픽스처만(검색 "피지탭")
select is(public.myr_app_admin_inquiries('bogus'), '{"ok": false, "code": "BAD_TAB"}'::jsonb, '모르는 탭 — BAD_TAB');
select is(pg_temp.codes('open'), '["cs990001", "cs990002"]'::jsonb, '문의 탭 — 답변 대기 문의');
select is(pg_temp.codes('claims'), '["rq990001", "rq990002"]'::jsonb, '교환 · 환불 탭 — 승인 전 요청');
select is(pg_temp.codes('late'), '["cs990002", "rq990002"]'::jsonb, '48시간 넘은 미답변 — 문의 + 기한 지난 요청');
select is(pg_temp.codes('answered'), '["cs990003", "cs990004", "rq990003"]'::jsonb, '답변 완료 — 답변 · 종료 문의 + 반려 요청');
select is((select jsonb_agg(e ->> 'code') from jsonb_array_elements(public.myr_app_admin_inquiries('open', '피지탭') -> 'rows') e), '["cs990002", "cs990001"]'::jsonb, '답변 대기는 오래 기다린 것부터');
select is(public.myr_app_admin_inquiries('open', 'cs990002') -> 'rows' -> 0 -> 'buyer', '"피**이"'::jsonb, '고객 이름은 가림');
select is((public.myr_app_admin_inquiries('open', 'cs990002') -> 'rows' -> 0 ->> 'mins')::int >= 50 * 60, true, '기다린 분 — 마지막 고객 메시지부터');
select is(public.myr_app_admin_inquiries('open', '아직 안 왔') -> 'rows' -> 0 ->> 'code', 'cs990002', '문의 내용으로도 찾는다');
select is(public.myr_app_admin_inquiries('claims', 'pgtap-cs-o') -> 'rows' -> 0 ->> 'kind', 'claim', '요청은 주문번호로도 찾는다');
select ok(public.myr_app_admin_inquiries('answered', '피지탭')::text !~ '피지탭', '목록 응답에 고객 이름 원문 없음');

-- 상세
select is(public.myr_app_admin_inquiry('cs999999'), '{"ok": false, "code": "NOT_FOUND"}'::jsonb, '없는 문의 — NOT_FOUND');
select is(public.myr_app_admin_inquiry('CS990001') ->> 'can_answer', 'true', '답변 대기 — 답변할 수 있다(대문자 문의번호도)');
select is(public.myr_app_admin_inquiry('cs990003') ->> 'can_answer', 'false', '답변 완료 — 입력칸 없음');
select is(jsonb_array_length(public.myr_app_admin_inquiry('cs990003') -> 'messages'), 2, '대화 — 메시지 전부');
select is((public.myr_app_admin_inquiry('cs990001') ->> 'body_max')::int, public.myr_cs_body_max(), '대행 답변 한도 = 문의 답변 한도(2000자)');

-- 답변은 한 번 — 운영 대행 · 크리에이터 모두
select is(public.myr_app_cs_reply('cs990001', 'admin', null, null, '00000000-0000-4000-8000-0000000022a9', repeat('가', 2001)) ->> 'code', 'BAD_BODY', '2000자를 넘으면 BAD_BODY');
select is(public.myr_app_cs_reply('cs990001', 'admin', null, null, '00000000-0000-4000-8000-0000000022a9', '내일 출발해요') ->> 'status', 'ANSWERED', '운영 대행 답변 → 답변 완료');
select is((select jsonb_build_array(sender, actor_role, actor_user_id) from public.myr_cs_messages where conversation_id = '00000000-0000-4000-8000-0000000022c1' order by created_at desc, id desc limit 1),
          '["seller", "admin", "00000000-0000-4000-8000-0000000022a9"]'::jsonb, '고객에게는 크리에이터로 · 운영 대행 · 운영자 남김');
select is(public.myr_app_cs_reply('cs990001', 'admin', null, null, null, '한 번 더') ->> 'code', 'ANSWERED', '답변 완료 뒤 운영 답변 — ANSWERED');
select is(public.myr_app_cs_reply('cs990001', 'seller', '00000000-0000-4000-8000-0000000022e1', null, null, '한 번 더') ->> 'code', 'ANSWERED', '답변 완료 뒤 크리에이터 답변 — ANSWERED');
select is(public.myr_app_cs_reply('cs990001', 'customer', null, (pg_temp.cv('cs990001')).client_token, null, '하나 더 궁금해요') ->> 'status', 'OPEN', '고객이 다시 물으면 답변 대기');
select is(public.myr_app_cs_reply('cs990001', 'seller', '00000000-0000-4000-8000-0000000022e1', null, null, '답할게요') ->> 'status', 'ANSWERED', '그러면 다시 답변할 수 있다');
select is(public.myr_app_cs_reply('cs990004', 'admin', null, null, null, '닫힌 문의') ->> 'code', 'CLOSED', '종료된 문의 — CLOSED');

-- 숫자 — 열린 것만
select is((public.myr_app_admin_cs_counts() ->> 'inquiry_waiting')::int - ((select c from _c0) ->> 'inquiry_waiting')::int, 1, '답변 대기 문의 — 픽스처 중 1개(cs990002 · cs990001 은 답변함)');
select is((public.myr_app_admin_cs_counts() ->> 'claim_waiting')::int - ((select c from _c0) ->> 'claim_waiting')::int, 2, '승인 전 요청 2개');
select is((public.myr_app_admin_cs_counts() ->> 'late')::int - ((select c from _c0) ->> 'late')::int, 2, '48시간 넘은 미답변 — 문의 1 + 요청 1');
select is(public.myr_app_admin_inquiries('late') -> 'late', public.myr_app_admin_cs_counts() -> 'late', '목록 요약과 숫자 RPC 가 같다');

select * from finish();
rollback;
