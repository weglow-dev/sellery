-- pgTAP — 0137 운영 콘솔 크리에이터 정지 · 복구: 권한 · 거부 코드 전부(셀러리 인플루언서 보호) · 허용 = 버튼(myr_admin_creator_can)
--         · 효과(샵 노출 myr_product_visible) · 운영 처리 기록(stop 사유 · restore) · 정지 안내(언제 · 사유 · 기록 없는 예전 정지)
begin;
select plan(35);

-- 권한 — service_role 만
select function_privs_are('public', 'myr_app_admin_creator_stop', '{uuid,text,text,uuid}'::text[], 'anon', '{}'::text[], 'anon 은 creator_stop 불가');
select function_privs_are('public', 'myr_app_admin_creator_stop', '{uuid,text,text,uuid}'::text[], 'authenticated', '{}'::text[], 'authenticated 도 creator_stop 불가');
select function_privs_are('public', 'myr_app_admin_creator_stop', '{uuid,text,text,uuid}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 creator_stop 가능');
select function_privs_are('public', 'myr_admin_creator_stop_info', '{sellers}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 stop_info 불가');

-- 픽스처: a 판매 중 상품이 있는 MYR 크리에이터 · o 예전에 스크립트로 정지(기록 없음) · c 셀러리 인플루언서(MYR 크리에이터가 아님)
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values ('00000000-0000-4000-8000-0000000019a1', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'pgtap-adm-stop@myr.test', '', now(), '{"provider":"email","providers":["email"]}', '{}', now(), now());
insert into public.sellers (id, name, handle, platform, active, created_at)
values ('00000000-0000-4000-8000-0000000019e1', '정지대상', '@pgtap.sta', 'instagram', true, now() - interval '10 days'),
       ('00000000-0000-4000-8000-0000000019e2', '예전정지', '@pgtap.sto', 'instagram', false, now() - interval '10 days'),
       ('00000000-0000-4000-8000-0000000019e3', '셀러리인플', '@pgtap.stc', 'instagram', true, now() - interval '10 days');
-- w 사업자 정보 확인 대기인 MYR 크리에이터(정지 중 버튼 · 확인 대기 숫자)
insert into public.sellers (id, name, handle, platform, active, tax_info, bank_info, myr_settle_status, myr_settle_submitted_at, created_at)
values ('00000000-0000-4000-8000-0000000019e4', '확인대기정지', '@pgtap.stw', 'instagram', true, '{"company":"대기상호"}', '{"bank":"신한은행","account":"110999888777","holder":"대기상호"}', 'pending', now() - interval '1 day', now() - interval '10 days');
insert into public.myr_products (id, code, seller_id, category, name, price, stock, status, icon)
values ('00000000-0000-4000-8000-0000000019f1', 'pgtap-st-a', '00000000-0000-4000-8000-0000000019e1', 'diet', '판매 중 젤리', 30000, 10, 'listed', 'grape'),
       ('00000000-0000-4000-8000-0000000019f2', 'pgtap-st-o', '00000000-0000-4000-8000-0000000019e2', 'diet', '예전 젤리', 30000, 10, 'listed', 'grape');

create or replace function pg_temp.sel(h text) returns public.sellers language sql as $$ select * from public.sellers where handle = h $$;
create or replace function pg_temp.act(h text, a text, note text default null, admin uuid default '00000000-0000-4000-8000-0000000019a1') returns jsonb language sql as
  $$ select public.myr_app_admin_creator_stop((pg_temp.sel(h)).id, a, note, admin) $$;
create or replace function pg_temp.acts(h text) returns jsonb language sql as
  $$ select coalesce(jsonb_agg(jsonb_build_array(a.action, a.detail, a.actor) order by a.id), '[]'::jsonb) from public.myr_admin_actions a where a.target_kind = 'seller' and a.target_id = (pg_temp.sel(h)).id $$;
create or replace function pg_temp.visible(h text) returns boolean language sql as
  $$ select public.myr_product_visible(p, pg_temp.sel(h)) from public.myr_products p where p.seller_id = (pg_temp.sel(h)).id $$;

-- 운영 사유 판정(다시 입력 요청 · 정지가 같이 쓴다)
select is(array[public.myr_admin_note_ok(null), public.myr_admin_note_ok('  '), public.myr_admin_note_ok('가'), public.myr_admin_note_ok(repeat('가', 300)), public.myr_admin_note_ok(repeat('가', 301)), public.myr_admin_note_ok('  ' || repeat('가', 300) || ' ')],
          array[false, false, true, true, false, true], '운영 사유 — 있음 · 300자(앞뒤 공백 제외)');

-- 거부 코드
select is(pg_temp.act('@pgtap.sta', 'pause', '왜'), '{"ok": false, "code": "BAD_ACTION"}'::jsonb, '모르는 동작 — BAD_ACTION');
select is(public.myr_app_admin_creator_stop('00000000-0000-4000-8000-0000000019ff', 'stop', '왜', null), '{"ok": false, "code": "NOT_FOUND"}'::jsonb, '없는 크리에이터 — NOT_FOUND');
select is(pg_temp.act('@pgtap.stc', 'stop', '왜'), '{"ok": false, "code": "NOT_FOUND"}'::jsonb, '셀러리 인플루언서 — NOT_FOUND');
select is((pg_temp.sel('@pgtap.stc')).active, true, '셀러리 인플루언서는 그대로 활성');
select is(pg_temp.act('@pgtap.sta', 'stop', '   ') ->> 'code', 'NOTE_REQUIRED', '사유 없는 정지 — NOTE_REQUIRED');
select is(pg_temp.act('@pgtap.sta', 'stop', repeat('가', 301)) ->> 'code', 'NOTE_REQUIRED', '300자를 넘는 사유 — NOTE_REQUIRED');
select is(pg_temp.act('@pgtap.sta', 'restore'), '{"ok": false, "code": "WRONG_STATUS", "stopped": false}'::jsonb, '활성 크리에이터 복구 — WRONG_STATUS');
select is((select count(*)::int from public.myr_admin_actions a where a.target_kind = 'seller' and a.target_id in (select id from public.sellers where handle like '@pgtap.st%')), 0, '거절은 기록 없음');
select is(public.myr_admin_creator_stop_info(pg_temp.sel('@pgtap.sta')), null, '정지가 아니면 정지 안내 없음');

-- 정지
select is(pg_temp.act('@pgtap.sta', 'stop', '허위 광고 신고 확인 중'), '{"ok": true, "stopped": true}'::jsonb, '정지');
select is(public.myr_seller_stopped(pg_temp.sel('@pgtap.sta')), true, '정지 판정(myr_seller_stopped)');
select is(pg_temp.visible('@pgtap.sta'), false, '샵 노출 판정(myr_product_visible) — 상품이 내려간다');
select is(public.myr_admin_creator_can(pg_temp.sel('@pgtap.sta')) -> 'restore', 'true'::jsonb, '버튼 — 복구');
select is(pg_temp.acts('@pgtap.sta'), '[["stop", {"note": "허위 광고 신고 확인 중"}, "admin:00000000-0000-4000-8000-0000000019a1"]]'::jsonb, '기록 — stop · 사유 · 운영자');
select is(public.myr_admin_creator_stop_info(pg_temp.sel('@pgtap.sta')) ->> 'note', '허위 광고 신고 확인 중', '정지 안내 — 사유');
select is((public.myr_admin_creator_stop_info(pg_temp.sel('@pgtap.sta')) ->> 'at')::timestamptz, (select a.created_at from public.myr_admin_actions a where a.target_id = (pg_temp.sel('@pgtap.sta')).id), '정지 안내 — 언제(기록 시각)');
select is(public.myr_app_admin_creator((pg_temp.sel('@pgtap.sta')).id) -> 'stop' ->> 'note', '허위 광고 신고 확인 중', '상세 응답에 정지 안내');
select is((select e ->> 'by' || ':' || (e ->> 'action') from jsonb_array_elements(public.myr_app_admin_creator((pg_temp.sel('@pgtap.sta')).id) -> 'log') e order by e ->> 'at' desc limit 1), 'operator:stop', '처리 이력 — 운영 정지 줄');
select is(pg_temp.act('@pgtap.sta', 'stop', '또'), '{"ok": false, "code": "WRONG_STATUS", "stopped": true}'::jsonb, '이미 정지 — WRONG_STATUS');

-- 복구 — 사유 없음(넘겨도 남기지 않는다)
select is(pg_temp.act('@pgtap.sta', 'restore', '메모'), '{"ok": true, "stopped": false}'::jsonb, '복구');
select is(pg_temp.visible('@pgtap.sta'), true, '판매 중이던 상품이 그대로 다시 보인다');
select is(pg_temp.acts('@pgtap.sta') -> 1, '["restore", {}, "admin:00000000-0000-4000-8000-0000000019a1"]'::jsonb, '기록 — restore(사유 없음)');
select is(public.myr_admin_creator_stop_info(pg_temp.sel('@pgtap.sta')), null, '복구하면 정지 안내 없음');
select is(public.myr_app_admin_creator((pg_temp.sel('@pgtap.sta')).id) -> 'stop', 'null'::jsonb, '상세 응답 — 정지 안내 null');

-- 확인 대기인 채 정지 — 홈 숫자 · 대기 탭처럼 버튼도 빠진다(결정 A) · RPC 도 막힌다 · 복구하면 다시
select is(pg_temp.act('@pgtap.stw', 'stop', '조사 중') ->> 'ok', 'true', '확인 대기 크리에이터 정지');
select is(jsonb_build_array(public.myr_admin_creator_can(pg_temp.sel('@pgtap.stw'), true) -> 'verify', public.myr_admin_creator_can(pg_temp.sel('@pgtap.stw'), true) -> 'reject',
                            public.myr_admin_creator_waiting(pg_temp.sel('@pgtap.stw'))),
          '[false, false, false]'::jsonb, '정지 중 — 확인 완료 · 다시 입력 요청 없음(대기에서도 빠짐 · 테스트 키여도)');
select is(public.myr_app_admin_settle_info_check((pg_temp.sel('@pgtap.stw')).id, 'verify', (pg_temp.sel('@pgtap.stw')).myr_settle_submitted_at, null, null, true),
          '{"ok": false, "code": "NOT_PENDING", "status": "pending"}'::jsonb, '정지 중 확인 RPC — NOT_PENDING(버튼과 같은 판정)');
select pg_temp.act('@pgtap.stw', 'restore');
select is(public.myr_admin_creator_can(pg_temp.sel('@pgtap.stw')) -> 'verify', 'true'::jsonb, '복구하면 확인 완료 버튼이 다시');

-- 예전 스크립트 정지(기록 없음) — 안내는 시각 · 사유 없이 · 복구는 된다
select is(public.myr_admin_creator_stop_info(pg_temp.sel('@pgtap.sto')), '{"at": null, "note": null}'::jsonb, '기록 없는 예전 정지 — 시각 · 사유 없음');
select is(pg_temp.act('@pgtap.sto', 'restore', null, null), '{"ok": true, "stopped": false}'::jsonb, '예전 정지도 복구(운영자 없음 · script)');

select * from finish();
rollback;
