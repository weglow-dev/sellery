-- pgTAP — 0135 운영 콘솔 크리에이터 읽기: 권한 · MYR 크리에이터 판정(셀러리 인플루언서 제외) · 대기 탭 · 버튼 · 목록(탭 · BAD_TAB)
--         · 상세(사업자 정보는 크리에이터 콘솔과 같은 응답 · 가림 · 상품 · 처리 이력) · 원문 [보기] 열람 기록 · 홈 숫자
begin;
select plan(42);

-- 권한 — service_role 만
select function_privs_are('public', 'myr_app_admin_creators', '{text,boolean}'::text[], 'anon', '{}'::text[], 'anon 은 admin_creators 불가');
select function_privs_are('public', 'myr_app_admin_creators', '{text,boolean}'::text[], 'authenticated', '{}'::text[], 'authenticated 도 admin_creators 불가');
select function_privs_are('public', 'myr_app_admin_creators', '{text,boolean}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 admin_creators 가능');
select function_privs_are('public', 'myr_app_admin_creator', '{uuid,timestamptz,boolean}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 admin_creator 불가');
select function_privs_are('public', 'myr_app_admin_creator_reveal', '{uuid,text,uuid}'::text[], 'anon', '{}'::text[], 'anon 은 creator_reveal 불가');
select function_privs_are('public', 'myr_app_admin_creator_reveal', '{uuid,text,uuid}'::text[], 'authenticated', '{}'::text[], 'authenticated 도 creator_reveal 불가');
select function_privs_are('public', 'myr_app_admin_creator_reveal', '{uuid,text,uuid}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 creator_reveal 가능');
select function_privs_are('public', 'myr_app_admin_creator_counts', '{}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 creator_counts 불가');
select function_privs_are('public', 'myr_seller_is_creator', '{sellers}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 is_creator 불가');

-- 픽스처: p 상품만 · i 초대로 가입 · w 확인 대기 · v 확인 완료 + 토스 지급 가능 · t 확인 완료 + 토스 본인인증 전 · x 정지(상품 있음) · s 셀러리 인플루언서
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values ('00000000-0000-4000-8000-0000000017a1', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'pgtap-adm-cr@myr.test', '', now(), '{"provider":"email","providers":["email"]}', '{}', now(), now());
insert into public.sellers (id, name, handle, platform, active, contact_phone, biz_no, tax_info, bank_info, myr_settle_status, myr_settle_submitted_at, myr_settle_checked_at, toss_seller_id, toss_seller_status, created_at)
values ('00000000-0000-4000-8000-0000000017e1', '상품만', '@pgtap.crp', 'instagram', true, '01011112222', null, '{}', '{}', 'none', null, null, null, null, now() - interval '30 days'),
       ('00000000-0000-4000-8000-0000000017e2', '초대가입', '@pgtap.cri', 'youtube', true, null, null, '{}', '{}', 'none', null, null, null, null, now() - interval '20 days'),
       ('00000000-0000-4000-8000-0000000017e3', '확인대기', '@pgtap.crw', 'instagram', true, '01033334444', '1231231207', '{"company":"대기상호","ceo":"김대기"}', '{"bank":"KB국민은행","account":"123456789012","holder":"대기상호"}', 'pending', now() - interval '2 days', null, null, null, now() - interval '10 days'),
       ('00000000-0000-4000-8000-0000000017e4', '확인완료', '@pgtap.crv', 'instagram', true, null, '1231231207', '{"company":"완료상호","ceo":"박완료"}', '{"bank":"신한은행","account":"110222333444","holder":"완료상호"}', 'verified', now() - interval '9 days', now() - interval '8 days', 'ts_v', 'APPROVED', now() - interval '12 days'),
       ('00000000-0000-4000-8000-0000000017e5', '토스대기', '@pgtap.crt', 'instagram', true, null, '1231231207', '{"company":"토스상호","ceo":"이토스"}', '{"bank":"신한은행","account":"110999888777","holder":"토스상호"}', 'verified', now() - interval '5 days', now() - interval '4 days', 'ts_t', 'APPROVAL_REQUIRED', now() - interval '6 days'),
       ('00000000-0000-4000-8000-0000000017e6', '정지됨', '@pgtap.crx', 'instagram', false, null, null, '{}', '{}', 'none', null, null, null, null, now() - interval '40 days'),
       ('00000000-0000-4000-8000-0000000017e7', '셀러리인플', '@pgtap.crs', 'instagram', true, null, null, '{}', '{}', 'none', null, null, null, null, now() - interval '50 days');
update public.sellers set settle_phone = '01077778888' where handle = '@pgtap.crw';  -- 대표자 휴대폰(0121) — 상세 응답에 원문이 실리지 않아야 한다
insert into public.myr_products (id, code, seller_id, category, name, price, stock, status, icon)
values ('00000000-0000-4000-8000-0000000017f1', 'pgtap-cr-a', '00000000-0000-4000-8000-0000000017e1', 'diet', '판매 중 젤리', 30000, 10, 'listed', 'grape'),
       ('00000000-0000-4000-8000-0000000017f2', 'pgtap-cr-b', '00000000-0000-4000-8000-0000000017e1', 'diet', '임시저장 스틱', 30000, 0, 'draft', 'lemon'),
       ('00000000-0000-4000-8000-0000000017f3', 'pgtap-cr-c', '00000000-0000-4000-8000-0000000017e6', 'diet', '정지된 젤리', 30000, 10, 'listed', 'grape');
insert into public.myr_invites (email, token_hash, expires_at, used_at, seller_id, created_at)
values ('pgtap-cri@myr.test', 'pgtap-cr-hash', now() + interval '10 days', now() - interval '19 days', '00000000-0000-4000-8000-0000000017e2', now() - interval '21 days');

create or replace function pg_temp.sel(p_handle text) returns public.sellers language sql as $$ select * from public.sellers where handle = p_handle $$;
create or replace function pg_temp.con(p_handle text) returns jsonb language sql as $$ select public.myr_admin_creator_console(s) from public.sellers s where s.handle = p_handle $$;
create or replace function pg_temp.rows(p_tab text) returns jsonb language sql as $$
  select coalesce(jsonb_agg(e ->> 'handle' order by e ->> 'handle'), '[]'::jsonb) from jsonb_array_elements(public.myr_app_admin_creators(p_tab) -> 'rows') e where e ->> 'handle' like '@pgtap.cr%' $$;

-- 정지
select is((select jsonb_object_agg(handle, public.myr_seller_stopped(s)) from public.sellers s where handle in ('@pgtap.crx', '@pgtap.crp')),
          '{"@pgtap.crp": false, "@pgtap.crx": true}'::jsonb, '정지 — active = false 만');

-- 초대를 쓴 첫 시각
select is((select jsonb_object_agg(handle, public.myr_seller_invited_at(s) is not null) from public.sellers s where handle in ('@pgtap.cri', '@pgtap.crp')),
          '{"@pgtap.cri": true, "@pgtap.crp": false}'::jsonb, '초대를 쓴 시각 — 초대 가입만');

-- MYR 크리에이터 판정
select is((select jsonb_object_agg(handle, public.myr_seller_is_creator(s)) from public.sellers s where handle like '@pgtap.cr%'),
          '{"@pgtap.cri": true, "@pgtap.crp": true, "@pgtap.crs": false, "@pgtap.crt": true, "@pgtap.crv": true, "@pgtap.crw": true, "@pgtap.crx": true}'::jsonb,
          'MYR 크리에이터 — 상품 · 초대 가입 · 사업자 정보 제출 · 셀러리 인플루언서는 아님');

-- 대기 탭 · 버튼
select is((select jsonb_object_agg(handle, public.myr_admin_creator_waiting(s)) from public.sellers s where handle like '@pgtap.cr%' and handle <> '@pgtap.crs'),
          '{"@pgtap.cri": true, "@pgtap.crp": true, "@pgtap.crt": true, "@pgtap.crv": false, "@pgtap.crw": true, "@pgtap.crx": false}'::jsonb,
          '대기 — 확인 전(미입력 · 확인 대기) · 토스 본인인증 전 · 정지와 지급 가능은 아님');
select is(pg_temp.con('@pgtap.crw') -> 'can', '{"stop": true, "reject": true, "verify": true, "restore": false}'::jsonb, '확인 대기 — 확인 완료 · 다시 입력 요청 · 정지');
select is(pg_temp.con('@pgtap.crv') -> 'can', '{"stop": true, "reject": true, "verify": false, "restore": false}'::jsonb, '확인 완료 — 다시 입력 요청(0136) · 정지');
select is(pg_temp.con('@pgtap.crx') -> 'can', '{"stop": false, "reject": false, "verify": false, "restore": true}'::jsonb, '정지 — 복구만');
select is(jsonb_build_array(pg_temp.con('@pgtap.crt') -> 'toss', pg_temp.con('@pgtap.crt') -> 'toss_ask', pg_temp.con('@pgtap.crv') -> 'toss', pg_temp.con('@pgtap.crv') -> 'toss_ready'),
          '["wait", "auth", "approved", true]'::jsonb, '토스 카드 상태 · 크리에이터가 할 일(기존 0124 판정 그대로)');
select is(jsonb_build_array(pg_temp.con('@pgtap.crp') -> 'live', pg_temp.con('@pgtap.crp') -> 'total'), '[1, 2]'::jsonb, '상품 수 — 판매 중 1 · 전체 2');
select is(jsonb_build_array(pg_temp.con('@pgtap.crx') -> 'live', pg_temp.con('@pgtap.crx') -> 'total'), '[0, 1]'::jsonb, '정지한 크리에이터 — 판매 중 0(샵에 안 보임 · myr_product_visible) · 전체 1');

-- 목록
select is(public.myr_app_admin_creators('bogus'), '{"ok": false, "code": "BAD_TAB"}'::jsonb, '모르는 탭 BAD_TAB');
select is(pg_temp.rows('all'), '["@pgtap.cri", "@pgtap.crp", "@pgtap.crt", "@pgtap.crv", "@pgtap.crw", "@pgtap.crx"]'::jsonb, '전체 — 셀러리 인플루언서 제외');
select is(pg_temp.rows('wait'), '["@pgtap.cri", "@pgtap.crp", "@pgtap.crt", "@pgtap.crw"]'::jsonb, '대기 탭');
select is(pg_temp.rows('stopped'), '["@pgtap.crx"]'::jsonb, '정지 탭');
select ok((select (t ->> 'all')::int >= 6 and (t ->> 'wait')::int >= 4 and (t ->> 'stopped')::int >= 1 from (select public.myr_app_admin_creators('all') -> 'tabs' as t) x), '탭 숫자');
select is((select e ->> 'joined_at' from jsonb_array_elements(public.myr_app_admin_creators('all') -> 'rows') e where e ->> 'handle' = '@pgtap.cri')::timestamptz,
          (select used_at from public.myr_invites where seller_id = '00000000-0000-4000-8000-0000000017e2'), '초대 가입 — 가입일은 초대를 쓴 날');

-- 정렬 — 대기 먼저, 같은 묶음 안에서는 화면 가입일(joined_at) 최근 순. i 는 행을 일찍 만들었지만(30일 전) 초대를 쓴 날(19일 전)이 가입일
update public.sellers set created_at = now() - interval '35 days' where id = '00000000-0000-4000-8000-0000000017e2';
select is((select jsonb_agg(e ->> 'handle') from jsonb_array_elements(public.myr_app_admin_creators('wait') -> 'rows') e where e ->> 'handle' like '@pgtap.cr%'),
          '["@pgtap.crt", "@pgtap.crw", "@pgtap.cri", "@pgtap.crp"]'::jsonb, '대기 탭 순서 — 가입일(초대를 쓴 날) 최근 순 · 행 만든 시각이 아니다');

-- 상세
select is(public.myr_app_admin_creator('00000000-0000-4000-8000-0000000017e7'), '{"ok": false, "code": "NOT_FOUND"}'::jsonb, '셀러리 인플루언서 — NOT_FOUND');
select is(public.myr_app_admin_creator('00000000-0000-4000-8000-0000000017ff'), '{"ok": false, "code": "NOT_FOUND"}'::jsonb, '없는 크리에이터 NOT_FOUND');
select is(public.myr_app_admin_creator('00000000-0000-4000-8000-0000000017e3') -> 'settle', (select public.myr_settle_info_json(s) - 'ceo_phone' from public.sellers s where s.handle = '@pgtap.crw'),
          '사업자 정보 — 크리에이터 콘솔과 같은 응답(myr_settle_info_json) · 대표자 휴대폰 원문만 뺀다(0136)');
select is((select jsonb_build_array(d -> 'settle' ->> 'biz_no_masked', d -> 'settle' ->> 'account_masked', d ->> 'phone') from (select public.myr_app_admin_creator('00000000-0000-4000-8000-0000000017e3') as d) x),
          '["***-**-31207", "****9012", "010-****-4444"]'::jsonb, '상세는 가린 값만');
select ok(not (public.myr_app_admin_creator('00000000-0000-4000-8000-0000000017e3')::text ~ '123456789012|1231231207|01033334444|01077778888'), '원문은 상세 응답 어디에도 없다(대표자 휴대폰 포함 · 0136)');
select is((select jsonb_agg(p ->> 'name' order by p ->> 'name') from jsonb_array_elements(public.myr_app_admin_creator('00000000-0000-4000-8000-0000000017e1') -> 'products') p),
          '["임시저장 스틱", "판매 중 젤리"]'::jsonb, '상품 — 0129 상품 행');
select is((select jsonb_agg(e ->> 'action') from jsonb_array_elements(public.myr_app_admin_creator('00000000-0000-4000-8000-0000000017e4') -> 'log') e),
          '["joined", "settle_submit", "settle_checked"]'::jsonb, '처리 이력 — 가입 · 제출 · 확인');
select is((select e ->> 'action' from jsonb_array_elements(public.myr_app_admin_creator('00000000-0000-4000-8000-0000000017e2') -> 'log') e limit 1), 'joined_invite', '초대로 가입');

-- 원문 [보기] — 한 칸씩 · 열람 기록
select is(public.myr_app_admin_creator_reveal('00000000-0000-4000-8000-0000000017e3', 'bogus', null), '{"ok": false, "code": "BAD_KIND"}'::jsonb, '모르는 칸 BAD_KIND');
select is(public.myr_app_admin_creator_reveal('00000000-0000-4000-8000-0000000017e7', 'phone', null), '{"ok": false, "code": "NOT_FOUND"}'::jsonb, '셀러리 인플루언서 원문 — NOT_FOUND');
select is(jsonb_build_array(public.myr_app_admin_creator_reveal('00000000-0000-4000-8000-0000000017e3', 'biz_no', '00000000-0000-4000-8000-0000000017a1') ->> 'value',
                            public.myr_app_admin_creator_reveal('00000000-0000-4000-8000-0000000017e3', 'account', '00000000-0000-4000-8000-0000000017a1') ->> 'value',
                            public.myr_app_admin_creator_reveal('00000000-0000-4000-8000-0000000017e3', 'phone', '00000000-0000-4000-8000-0000000017a1') ->> 'value'),
          '["1231231207", "123456789012", "01033334444"]'::jsonb, '원문 — 사업자등록번호 · 정산 계좌번호(은행 · 예금주는 가린 값에도 보인다) · 연락처');
select is((select jsonb_agg(jsonb_build_array(action, actor) order by id) from public.myr_admin_actions where target_kind = 'seller' and target_id = '00000000-0000-4000-8000-0000000017e3'),
          '[["view_biz_no", "admin:00000000-0000-4000-8000-0000000017a1"], ["view_account", "admin:00000000-0000-4000-8000-0000000017a1"], ["view_phone", "admin:00000000-0000-4000-8000-0000000017a1"]]'::jsonb,
          '열람 기록 — 칸마다 한 줄 · 운영자');
select is((select jsonb_agg(e ->> 'by' || ':' || (e ->> 'action')) from jsonb_array_elements(public.myr_app_admin_creator('00000000-0000-4000-8000-0000000017e3') -> 'log') e),
          '["auto:joined", "auto:settle_submit", "operator:view_biz_no", "operator:view_account", "operator:view_phone"]'::jsonb, '처리 이력에 열람이 보인다');

-- 새 초대 요청 — 목록(requested)과 숫자가 같은 함수 · 다시 초대하면 빠진다
-- ask2 는 요청 뒤 같은 이메일로 다시 초대(0070 처럼 이전 링크는 취소)
insert into public.myr_invites (email, token_hash, expires_at, requested_at, revoked_at, created_at)
values ('pgtap-ask1@myr.test', 'pgtap-ask-1', now() - interval '1 day', now() - interval '2 hours', null, now() - interval '31 days'),
       ('pgtap-ask2@myr.test', 'pgtap-ask-2', now() - interval '1 day', now() - interval '2 hours', now() - interval '1 hour', now() - interval '31 days'),
       ('pgtap-ask2@myr.test', 'pgtap-ask-2b', now() + interval '29 days', null, null, now() - interval '1 hour');
select is((select jsonb_object_agg(token_hash, public.myr_invite_requested(i)) from public.myr_invites i where token_hash like 'pgtap-ask-%'),
          '{"pgtap-ask-1": true, "pgtap-ask-2": false, "pgtap-ask-2b": false}'::jsonb, '새 초대 요청 — 요청 뒤 다시 초대한 이메일은 아님');
select is((select public.myr_app_admin_creator_counts() -> 'invite_ask'),
          (select to_jsonb(jsonb_array_length(public.myr_app_admin_invite_list('requested', 100000)))), '홈 숫자 = 목록 requested 길이(같은 함수)');

-- 홈 숫자 — 확인 대기(w) · 토스 인증 대기(t) 가 들어간다 · 정지 · 셀러리는 빠진다
select ok((select (c ->> 'settle_wait')::int >= 1 and (c ->> 'toss_wait')::int >= 1 from (select public.myr_app_admin_creator_counts() as c) x), '홈 숫자 — 확인 대기 · 토스 인증 대기');

select * from finish();
rollback;
