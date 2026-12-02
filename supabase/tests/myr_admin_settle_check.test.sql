-- pgTAP — 0136 사업자 · 정산 정보 확인 완료 · 다시 입력 요청: 권한(새 인자) · 버튼 판정(확인 대기 · 확인 완료 · 토스 인증 대기는 테스트 키만)
--         · RPC 허용 = 버튼 · 운영 처리 기록(settle_verify · settle_reject — 거절은 기록 없음) · 처리 이력은 운영 기록 한 줄(자동 settle_checked 를 뺀다)
begin;
select plan(27);

-- 권한 — service_role 만
select function_privs_are('public', 'myr_app_admin_settle_info_check', '{uuid,text,timestamptz,text,uuid,boolean}'::text[], 'anon', '{}'::text[], 'anon 은 settle_info_check 불가');
select function_privs_are('public', 'myr_app_admin_settle_info_check', '{uuid,text,timestamptz,text,uuid,boolean}'::text[], 'authenticated', '{}'::text[], 'authenticated 도 settle_info_check 불가');
select function_privs_are('public', 'myr_app_admin_settle_info_check', '{uuid,text,timestamptz,text,uuid,boolean}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 settle_info_check 가능');
select function_privs_are('public', 'myr_admin_creator_can', '{sellers,boolean}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 creator_can 불가');

-- 픽스처: w 확인 대기 · v 확인 완료 · t 토스 인증 대기 · n 미입력 · r 다시 입력 요청 (모두 MYR 크리에이터 — 사업자 정보를 냈거나 상품)
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values ('00000000-0000-4000-8000-0000000018a1', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'pgtap-adm-sc@myr.test', '', now(), '{"provider":"email","providers":["email"]}', '{}', now(), now());
insert into public.sellers (id, name, handle, platform, active, tax_info, bank_info, myr_settle_status, myr_settle_submitted_at, myr_settle_checked_at, myr_settle_note, created_at)
values ('00000000-0000-4000-8000-0000000018e1', '확인대기', '@pgtap.scw', 'instagram', true, '{"company":"대기상호"}', '{"bank":"KB국민은행","account":"123456789012","holder":"대기상호"}', 'pending', now() - interval '2 days', null, null, now() - interval '10 days'),
       ('00000000-0000-4000-8000-0000000018e2', '확인완료', '@pgtap.scv', 'instagram', true, '{"company":"완료상호"}', '{"bank":"신한은행","account":"110222333444","holder":"완료상호"}', 'verified', now() - interval '9 days', now() - interval '8 days', null, now() - interval '12 days'),
       ('00000000-0000-4000-8000-0000000018e3', '토스대기', '@pgtap.sct', 'instagram', true, '{"company":"토스상호"}', '{"bank":"신한은행","account":"110999888777","holder":"토스상호"}', 'toss', now() - interval '5 days', null, null, now() - interval '6 days'),
       ('00000000-0000-4000-8000-0000000018e4', '반려됨', '@pgtap.scr', 'instagram', true, '{"company":"반려상호"}', '{"bank":"신한은행","account":"110111222333","holder":"반려상호"}', 'rejected', now() - interval '4 days', now() - interval '3 days', '예금주가 달라요', now() - interval '7 days');
insert into public.sellers (id, name, handle, platform, active, myr_settle_status, created_at)
values ('00000000-0000-4000-8000-0000000018e5', '미입력', '@pgtap.scn', 'instagram', true, 'none', now() - interval '20 days');

create or replace function pg_temp.sel(h text) returns public.sellers language sql as $$ select * from public.sellers where handle = h $$;
create or replace function pg_temp.chk(h text, d text, note text default null, test boolean default false, admin uuid default '00000000-0000-4000-8000-0000000018a1') returns jsonb language sql as
  $$ select public.myr_app_admin_settle_info_check((pg_temp.sel(h)).id, d, (pg_temp.sel(h)).myr_settle_submitted_at, note, admin, test) $$;
create or replace function pg_temp.acts(h text) returns jsonb language sql as
  $$ select coalesce(jsonb_agg(jsonb_build_array(a.action, a.detail, a.actor) order by a.id), '[]'::jsonb) from public.myr_admin_actions a where a.target_kind = 'seller' and a.target_id = (pg_temp.sel(h)).id $$;

-- 토스 인증 대기 판정
select is((select jsonb_object_agg(handle, public.myr_settle_toss_waiting(s)) from public.sellers s where handle like '@pgtap.sc%'),
          '{"@pgtap.scn": false, "@pgtap.scr": false, "@pgtap.sct": true, "@pgtap.scv": false, "@pgtap.scw": false}'::jsonb, '토스 인증 대기 — 상태 toss 만');

-- 버튼 — 확인 완료 · 다시 입력 요청
select is((select jsonb_object_agg(handle, jsonb_build_array(public.myr_admin_creator_can(s) -> 'verify', public.myr_admin_creator_can(s) -> 'reject')) from public.sellers s where handle like '@pgtap.sc%'),
          '{"@pgtap.scn": [false, false], "@pgtap.scr": [false, false], "@pgtap.sct": [false, false], "@pgtap.scv": [false, true], "@pgtap.scw": [true, true]}'::jsonb,
          '라이브 키 — 확인 대기는 둘 다 · 확인 완료는 다시 입력 요청만 · 토스 인증 대기는 버튼 없음(크리에이터 본인인증으로만)');
select is(public.myr_admin_creator_can(pg_temp.sel('@pgtap.sct'), true) -> 'verify', 'true'::jsonb, '테스트 키 — 토스 인증 대기도 확인 완료(시범운영)');
select is(public.myr_admin_creator_console(pg_temp.sel('@pgtap.sct'), true) -> 'can' -> 'verify', 'true'::jsonb, '상세 응답 버튼도 같은 판정(p_toss_test 를 넘긴다)');

-- RPC 허용 = 버튼
select is(pg_temp.chk('@pgtap.scn', 'verify') ->> 'code', 'STALE', '미입력 — 제출 시각이 없어 STALE(본 정보가 없다)');
select is(pg_temp.chk('@pgtap.scr', 'verify'), '{"ok": false, "code": "NOT_PENDING", "status": "rejected"}'::jsonb, '다시 입력 요청 상태 확인 완료 — NOT_PENDING');
select is(pg_temp.chk('@pgtap.scr', 'reject', '또'), '{"ok": false, "code": "NOT_PENDING", "status": "rejected"}'::jsonb, '이미 다시 입력 요청 — NOT_PENDING');
select is(pg_temp.chk('@pgtap.sct', 'verify') ->> 'code', 'NOT_PENDING', '라이브 키 — 토스 인증 대기 확인 완료는 NOT_PENDING');
select is(public.myr_app_admin_settle_info_check((pg_temp.sel('@pgtap.scw')).id, 'verify', now() - interval '9 days', null, null, false) ->> 'code', 'STALE', '본 적 없는 제출 시각 — STALE');
select is(pg_temp.chk('@pgtap.scv', 'reject', '   ') ->> 'code', 'NOTE_REQUIRED', '사유 없는 다시 입력 요청 — NOTE_REQUIRED');
select is((select count(*)::int from public.myr_admin_actions a where a.target_kind = 'seller' and a.target_id in (select id from public.sellers where handle like '@pgtap.sc%')), 0, '거절은 기록 없음');

-- 확인 완료(확인 대기) — 기록 · 처리 이력
select is(pg_temp.chk('@pgtap.scw', 'verify'), '{"ok": true, "status": "verified"}'::jsonb, '확인 대기 → 확인 완료');
select is(pg_temp.acts('@pgtap.scw'), '[["settle_verify", {"status": "verified"}, "admin:00000000-0000-4000-8000-0000000018a1"]]'::jsonb, '기록 — settle_verify · 상태 · 운영자');
select is((select a.created_at from public.myr_admin_actions a where a.target_id = (pg_temp.sel('@pgtap.scw')).id), (pg_temp.sel('@pgtap.scw')).myr_settle_checked_at, '기록 시각 = 확인 시각');
select is((select jsonb_agg(e ->> 'by' || ':' || (e ->> 'action')) from jsonb_array_elements(public.myr_app_admin_creator((pg_temp.sel('@pgtap.scw')).id) -> 'log') e),
          '["auto:joined", "auto:settle_submit", "operator:settle_verify"]'::jsonb, '처리 이력 — 운영 기록 한 줄(자동 settle_checked 없음)');
select is((select jsonb_agg(e ->> 'action') from jsonb_array_elements(public.myr_app_admin_creator((pg_temp.sel('@pgtap.scv')).id) -> 'log') e),
          '["joined", "settle_submit", "settle_checked"]'::jsonb, '스크립트로 확인한 예전 줄은 자동 줄 그대로');

-- 다시 입력 요청(확인 완료) — 사유가 기록 · 크리에이터 응답에
select is(pg_temp.chk('@pgtap.scv', 'reject', '계좌 예금주를 사업자 명의로 바꿔 주세요'), '{"ok": true, "status": "rejected"}'::jsonb, '확인 완료 → 다시 입력 요청');
select is(pg_temp.acts('@pgtap.scv') -> 0 -> 1, '{"note": "계좌 예금주를 사업자 명의로 바꿔 주세요"}'::jsonb, '기록 — 사유');
select is(public.myr_settle_info_json(pg_temp.sel('@pgtap.scv')) ->> 'note', '계좌 예금주를 사업자 명의로 바꿔 주세요', '크리에이터 콘솔 응답에도 사유');

-- 토스 인증 대기 — 테스트 키면 확인 완료
select is(pg_temp.chk('@pgtap.sct', 'verify', null, true), '{"ok": true, "status": "verified"}'::jsonb, '테스트 키 — 토스 인증 대기 → 확인 완료');
select is(pg_temp.acts('@pgtap.sct') -> 0 ->> 0, 'settle_verify', '기록 — settle_verify');

-- 운영자 없음(스크립트 · 예전 코드) — script
select is(pg_temp.chk('@pgtap.scw', 'reject', '다시', false, null) ->> 'ok', 'true', '운영자 없이도 된다(예전 코드 · 인자 다섯)');
select is(pg_temp.acts('@pgtap.scw') -> 1 ->> 2, 'script', '운영자 없음은 script');

select * from finish();
rollback;
