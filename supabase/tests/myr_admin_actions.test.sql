-- pgTAP — 0132 운영 처리 기록: 표 · 함수 권한 · 운영자 표시값 · 쓰기 RPC 가 성공할 때만 한 줄 · 상품 처리 이력(크리에이터 요청 · 다시 요청 · 수정본 요청 · 순서)
begin;
select plan(43);

-- 권한 — 표와 함수는 service_role 만
select table_privs_are('public', 'myr_admin_actions', 'anon', '{}'::text[], 'anon 은 처리 기록 표 불가');
select table_privs_are('public', 'myr_admin_actions', 'authenticated', '{}'::text[], 'authenticated 도 처리 기록 표 불가');
select function_privs_are('public', 'myr_admin_actor', '{uuid}'::text[], 'anon', '{}'::text[], 'anon 은 admin_actor 불가');
select function_privs_are('public', 'myr_admin_log', '{text,uuid,text,jsonb,uuid}'::text[], 'anon', '{}'::text[], 'anon 은 admin_log 불가');
select function_privs_are('public', 'myr_admin_log', '{text,uuid,text,jsonb,uuid}'::text[], 'authenticated', '{}'::text[], 'authenticated 도 admin_log 불가');
select function_privs_are('public', 'myr_admin_product_log', '{myr_products}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 product_log 불가');
select function_privs_are('public', 'myr_app_admin_product', '{uuid,timestamptz}'::text[], 'anon', '{}'::text[], 'anon 은 admin_product 불가');
select function_privs_are('public', 'myr_app_admin_product', '{uuid,timestamptz}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 admin_product 가능');

-- 운영자 표시값
select is(public.myr_admin_actor('00000000-0000-4000-8000-0000000014a1'), 'admin:00000000-0000-4000-8000-0000000014a1', '운영자 — admin:<user id>');
select is(public.myr_admin_actor(null), 'script', '운영자 없음 — script');

select is(public.myr_admin_reject_detail('표현 보완', '[{"step":1,"msg":"a"},{"step":2,"msg":"b"}]'), '{"items": 2, "reason": "표현 보완"}'::jsonb, '반려 기록 내용 — 사유 · 의견 수');
select is(public.myr_admin_reject_detail('표현 보완', null), '{"items": 0, "reason": "표현 보완"}'::jsonb, '의견이 없으면 0개');
select function_privs_are('public', 'myr_admin_reject_detail', '{text,jsonb}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 reject_detail 불가');

-- 픽스처
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values ('00000000-0000-4000-8000-0000000014a1', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'pgtap-adm-log@myr.test', '', now(), '{"provider":"email","providers":["email"]}', '{}', now(), now());
insert into public.sellers (id, name, handle, platform, active)
values ('00000000-0000-4000-8000-0000000014e1', '처리 기록', '@pgtap.admlog', 'instagram', true);
insert into public.myr_products (id, code, seller_id, category, name, price, options, stock, sold_qty, status, ebut_goods_code, submitted_at)
values ('00000000-0000-4000-8000-0000000014f1', 'pgtap-admlog-a', '00000000-0000-4000-8000-0000000014e1', 'diet', '기록 상품', 30000, '[]', 0, 0, 'pending', null, now() - interval '3 days'),
       ('00000000-0000-4000-8000-0000000014f2', 'pgtap-admlog-b', '00000000-0000-4000-8000-0000000014e1', 'diet', '수정본 상품', 30000, '[]', 10, 0, 'listed', null, now() - interval '9 days');

create or replace function pg_temp.n_logs(p uuid) returns bigint language sql as $$ select count(*) from public.myr_admin_actions where target_kind = 'product' and target_id = p $$;

-- 거절된 처리는 기록하지 않는다
select is(public.myr_app_admin_review_product('00000000-0000-4000-8000-0000000014f1', 'pause', null, '00000000-0000-4000-8000-0000000014a1') ->> 'code', 'WRONG_STATUS', '심사 대기 일시중지 — 거절');
select is(public.myr_app_admin_review_product('00000000-0000-4000-8000-0000000014f1', 'reject', '  ', '00000000-0000-4000-8000-0000000014a1', '[]') ->> 'code', 'REASON_REQUIRED', '사유 없는 반려 — 거절');
select is(public.myr_app_admin_set_stock('00000000-0000-4000-8000-0000000014f1', 5, '00000000-0000-4000-8000-0000000014a1') ->> 'code', 'WRONG_STATUS', '심사 대기 재고 수정 — 거절');
select is(pg_temp.n_logs('00000000-0000-4000-8000-0000000014f1'), 0::bigint, '거절은 기록 0줄');

-- 반려 — 의견 수 · 사유
select is(public.myr_app_admin_review_product('00000000-0000-4000-8000-0000000014f1', 'reject', null, '00000000-0000-4000-8000-0000000014a1',
          '[{"step":2,"msg":"레시피 노트를 더 적어 주세요"},{"step":4,"msg":"성분 함량을 적어 주세요"}]') ->> 'ok', 'true', '반려');
select is((select jsonb_build_array(action, detail ->> 'items', actor) from public.myr_admin_actions where target_id = '00000000-0000-4000-8000-0000000014f1' order by id desc limit 1),
          '["reject", "2", "admin:00000000-0000-4000-8000-0000000014a1"]'::jsonb, '반려 기록 — 의견 2개 · 운영자');
select ok((select detail ? 'reason' from public.myr_admin_actions where target_id = '00000000-0000-4000-8000-0000000014f1' and action = 'reject'), '반려 기록 — 사유');

-- 크리에이터가 고쳐서 다시 요청(상품 submitted_at 이 새로) → 이력은 resubmit.
--   테스트는 한 트랜잭션이라 now() 가 하나 — 반려를 1시간 전 · 다시 요청을 30분 전으로 옮겨 실제 순서를 만든다(뒤 처리는 now())
update public.myr_admin_actions set created_at = now() - interval '1 hour' where target_id = '00000000-0000-4000-8000-0000000014f1' and action = 'reject';
update public.myr_products set status = 'pending', submitted_at = now() - interval '30 minutes' where id = '00000000-0000-4000-8000-0000000014f1';

-- 승인 — 처음 재고 · 제조금액(원장 입력자도 같은 운영자 표시값)
select is(public.myr_app_admin_review_product('00000000-0000-4000-8000-0000000014f1', 'approve', null, '00000000-0000-4000-8000-0000000014a1', null, 30, null, 500000) ->> 'ok', 'true', '승인');
select is((select detail from public.myr_admin_actions where target_id = '00000000-0000-4000-8000-0000000014f1' and action = 'approve'),
          '{"stock_left": 30, "mfg_amount": 500000}'::jsonb, '승인 기록 — 처음 재고 · 제조금액(이벗 코드 없음은 빠진다)');
select is((select created_by from public.myr_mfg_batches where product_id = '00000000-0000-4000-8000-0000000014f1' order by seq desc limit 1),
          public.myr_admin_actor('00000000-0000-4000-8000-0000000014a1'), '원장 입력자 = myr_admin_actor');

-- 재고 · 이벗 코드 — 전후 값
select is(public.myr_app_admin_set_stock('00000000-0000-4000-8000-0000000014f1', 45, '00000000-0000-4000-8000-0000000014a1') ->> 'ok', 'true', '재고 수정');
select is((select detail from public.myr_admin_actions where target_id = '00000000-0000-4000-8000-0000000014f1' and action = 'stock'), '{"after": 45, "before": 30}'::jsonb, '재고 기록 — 30 → 45');
select is(public.myr_app_admin_set_ebut_code('00000000-0000-4000-8000-0000000014f1', ' EB-77 ', '00000000-0000-4000-8000-0000000014a1') ->> 'ok', 'true', '이벗 코드 입력');
select is(public.myr_app_admin_set_ebut_code('00000000-0000-4000-8000-0000000014f1', 'EB-77', '00000000-0000-4000-8000-0000000014a1') ->> 'code', 'NO_CHANGE', '같은 코드 — 거절');
select is(public.myr_app_admin_set_ebut_code('00000000-0000-4000-8000-0000000014f1', '', null) ->> 'ok', 'true', '이벗 코드 지우기(운영자 없음)');
select is((select jsonb_agg(jsonb_build_array(detail, actor) order by id) from public.myr_admin_actions where target_id = '00000000-0000-4000-8000-0000000014f1' and action = 'ebut_code'),
          jsonb_build_array(jsonb_build_array('{"after": "EB-77"}'::jsonb, 'admin:00000000-0000-4000-8000-0000000014a1'), jsonb_build_array('{"before": "EB-77"}'::jsonb, 'script')),
          '이벗 코드 기록 — 입력(정리된 값) · 지우기 · 운영자 없음은 script');

-- 일시중지 · 다시 판매 · 판매 종료
select is(public.myr_app_admin_review_product('00000000-0000-4000-8000-0000000014f1', 'pause', null, '00000000-0000-4000-8000-0000000014a1') ->> 'ok', 'true', '일시중지');
select is(public.myr_app_admin_review_product('00000000-0000-4000-8000-0000000014f1', 'resume', null, '00000000-0000-4000-8000-0000000014a1') ->> 'ok', 'true', '다시 판매');
select is(public.myr_app_admin_review_product('00000000-0000-4000-8000-0000000014f1', 'end', null, '00000000-0000-4000-8000-0000000014a1') ->> 'ok', 'true', '판매 종료');
select is((select jsonb_agg(action order by id) from public.myr_admin_actions where target_id = '00000000-0000-4000-8000-0000000014f1'),
          '["reject", "approve", "stock", "ebut_code", "ebut_code", "pause", "resume", "end"]'::jsonb, '성공한 처리만 순서대로 8줄');

-- 상품 처리 이력(상세 RPC log) — 크리에이터 요청이 반려 뒤라 resubmit · 오래된 것부터
select is((select jsonb_agg(jsonb_build_array(e ->> 'by', e ->> 'action')) from jsonb_array_elements(public.myr_app_admin_product('00000000-0000-4000-8000-0000000014f1') -> 'log') e),
          '[["operator","reject"],["creator","resubmit"],["operator","approve"],["operator","stock"],["operator","ebut_code"],["operator","ebut_code"],["operator","pause"],["operator","resume"],["operator","end"]]'::jsonb,
          '상세 log — 반려 → 다시 요청 → 승인 … 판매 종료');
select ok(not ((public.myr_app_admin_product('00000000-0000-4000-8000-0000000014f1') -> 'log' -> 0) ? 'actor'), 'log 에 운영자 id 는 싣지 않는다');

-- 수정본 — 요청 · 반려 · 다시 요청 · 승인
insert into public.myr_product_revisions (product_id, seller_id, fields, status, submitted_at, created_at)
select p.id, p.seller_id, public.myr_seller_product_json(p) || '{"name":"고친 이름"}', 'pending', now() - interval '2 days', now() - interval '2 days'
  from public.myr_products p where p.id = '00000000-0000-4000-8000-0000000014f2';
select is(public.myr_app_admin_review_revision('00000000-0000-4000-8000-0000000014f2', 'reject', null, '00000000-0000-4000-8000-0000000014a1', '[{"step":1,"msg":"이름이 너무 길어요"}]') ->> 'ok', 'true', '수정본 반려');
select is(public.myr_app_admin_review_revision('00000000-0000-4000-8000-0000000014f2', 'approve', null, '00000000-0000-4000-8000-0000000014a1') ->> 'code', 'NOT_FOUND', '열린 수정본 없음 — 거절(기록 없음)');
update public.myr_admin_actions set created_at = now() - interval '1 day' where target_id = '00000000-0000-4000-8000-0000000014f2' and action = 'revision_reject';
insert into public.myr_product_revisions (product_id, seller_id, fields, status, submitted_at, created_at)
select p.id, p.seller_id, public.myr_seller_product_json(p) || '{"name":"다시 고친 이름"}', 'pending', now() - interval '1 hour', now() - interval '1 hour'
  from public.myr_products p where p.id = '00000000-0000-4000-8000-0000000014f2';
select is(public.myr_app_admin_review_revision('00000000-0000-4000-8000-0000000014f2', 'approve', null, '00000000-0000-4000-8000-0000000014a1') ->> 'ok', 'true', '수정본 승인');
select is((select jsonb_agg(jsonb_build_array(action, detail) order by id) from public.myr_admin_actions where target_id = '00000000-0000-4000-8000-0000000014f2'),
          jsonb_build_array(jsonb_build_array('revision_reject', jsonb_build_object('items', 1, 'reason', (select reject_reason from public.myr_product_revisions where product_id = '00000000-0000-4000-8000-0000000014f2' and status = 'rejected'))),
                            jsonb_build_array('revision_approve', '{}'::jsonb)),
          '수정본 기록 — 반려(의견 1개 · 사유) · 승인');
select is((select jsonb_agg(jsonb_build_array(e ->> 'by', e ->> 'action')) from jsonb_array_elements(public.myr_app_admin_product('00000000-0000-4000-8000-0000000014f2') -> 'log') e),
          '[["creator","submit"],["creator","revision_submit"],["operator","revision_reject"],["creator","revision_submit"],["operator","revision_approve"]]'::jsonb,
          '상세 log — 처음 요청 · 수정본 요청 · 반려 · 다시 수정본 요청 · 승인');

-- 표 제약 — 대상 종류 · 동작 형식 · 내용은 객체
select throws_ok($$ insert into public.myr_admin_actions (target_kind, target_id, action, actor) values ('bogus', gen_random_uuid(), 'x', 'script') $$, '23514', null, '모르는 대상 종류는 넣을 수 없다');
select throws_ok($$ insert into public.myr_admin_actions (target_kind, target_id, action, actor) values ('product', gen_random_uuid(), 'Bad Action', 'script') $$, '23514', null, '동작은 영문 소문자 · _ 만');
select throws_ok($$ insert into public.myr_admin_actions (target_kind, target_id, action, detail, actor) values ('product', gen_random_uuid(), 'x', '[]', 'script') $$, '23514', null, '내용은 객체만');

select * from finish();
rollback;
