-- pgTAP — 0142 교환 · 환불 이벗 회수: 권한 · 회수 상태 · 신청 시작(묶음 · 원 송장별 · 잠금 · 다시 신청) · 결과 기록 · 회수 운송장 · 응답 · 거부 코드 전부
begin;
select plan(55);

-- 권한 — service_role 만
select function_privs_are('public', 'myr_app_claim_pickup_begin', '{text,integer}'::text[], 'anon', '{}'::text[], 'anon 은 pickup_begin 불가');
select function_privs_are('public', 'myr_app_claim_pickup_begin', '{text,integer}'::text[], 'authenticated', '{}'::text[], 'authenticated 도 pickup_begin 불가');
select function_privs_are('public', 'myr_app_claim_pickup_begin', '{text,integer}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 pickup_begin 가능');
select function_privs_are('public', 'myr_app_claim_pickup_record', '{text[],boolean,text,text,uuid}'::text[], 'anon', '{}'::text[], 'anon 은 pickup_record 불가');
select function_privs_are('public', 'myr_app_claim_pickup_record', '{text[],boolean,text,text,uuid}'::text[], 'authenticated', '{}'::text[], 'authenticated 도 pickup_record 불가');
select function_privs_are('public', 'myr_app_claim_pickup_record', '{text[],boolean,text,text,uuid}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 pickup_record 가능');
select function_privs_are('public', 'myr_app_claim_pickup_sync_candidates', '{}'::text[], 'anon', '{}'::text[], 'anon 은 pickup_sync_candidates 불가');
select function_privs_are('public', 'myr_app_claim_pickup_sync_candidates', '{}'::text[], 'authenticated', '{}'::text[], 'authenticated 도 pickup_sync_candidates 불가');
select function_privs_are('public', 'myr_app_claim_pickup_sync_candidates', '{}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 pickup_sync_candidates 가능');
select function_privs_are('public', 'myr_app_claim_pickup_tracking', '{text[],text}'::text[], 'anon', '{}'::text[], 'anon 은 pickup_tracking 불가');
select function_privs_are('public', 'myr_app_claim_pickup_tracking', '{text[],text}'::text[], 'authenticated', '{}'::text[], 'authenticated 도 pickup_tracking 불가');
select function_privs_are('public', 'myr_app_claim_pickup_tracking', '{text[],text}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 pickup_tracking 가능');
select function_privs_are('public', 'myr_claim_pickup_state', '{myr_refund_requests,myr_order_items}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 pickup_state 불가');
select function_privs_are('public', 'myr_claim_pickup_pending', '{myr_refund_requests,myr_order_items}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 pickup_pending 불가');
select function_privs_are('public', 'myr_claim_pickup_recordable', '{myr_refund_requests,myr_order_items}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 pickup_recordable 불가');
select function_privs_are('public', 'myr_claim_pickup_startable', '{myr_refund_requests,myr_order_items,"timestamp with time zone"}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 pickup_startable 불가');

-- 픽스처: 한 주문 · 이벗 줄 다섯(1 · 2 같은 박스 T1 · 3 다른 박스 T2 · 5 송장 전 · 6 · 7) + 운영이 직접 보낸 줄 4
insert into public.sellers (id, name, handle, platform, active) values ('00000000-0000-4000-8000-0000000021e1', '회수 민지', '@pgtap.pk', 'instagram', true);
insert into public.myr_products (id, code, seller_id, category, name, price, stock, status, icon)
values ('00000000-0000-4000-8000-0000000021f1', 'pgtap-pk-a', '00000000-0000-4000-8000-0000000021e1', 'diet', '회수 젤리', 30000, 100, 'listed', 'grape');
insert into public.myr_orders (id, code, status, paid_at, created_at, buyer_name, shipping, order_name, items_amount)
values ('00000000-0000-4000-8000-0000000021b1', 'pgtap-pk-1', 'PAID', now() - interval '6 days', now() - interval '6 days', '강수아', '{}', 'pk', 210000);
insert into public.myr_order_items (id, order_id, product_id, seller_id, product_name, option_name, qty, unit_price, ship_status, ebut_registered_at, courier, tracking_no, shipped_at)
select ('00000000-0000-4000-8000-0000000021c' || n)::uuid, '00000000-0000-4000-8000-0000000021b1', '00000000-0000-4000-8000-0000000021f1', '00000000-0000-4000-8000-0000000021e1',
       '회수 젤리', '', 1, 30000, case when n = 5 then 'PREPARING' else 'DELIVERED' end,
       case when n = 4 then null else now() - interval '5 days' end, case when n = 5 then null else 'CJ대한통운' end,
       case n when 1 then '111100001111' when 2 then '111100001111' when 3 then '222200002222' when 4 then '333300003333' when 5 then null else '4444000044' || n end,
       case when n = 5 then null else now() - interval '4 days' end
  from generate_series(1, 8) n;
-- 1 · 2 같은 묶음(반품 · 환불) · 3 회수 후 재발송 · 4 직접 보낸 줄 반품 · 5 송장 전 · 6 처리 대기 · 7 파손 바로 환불(회수 없음) · 8 운영 대행 승인 직후(바로 신청)
insert into public.myr_refund_requests (code, order_id, order_item_id, seller_id, product_id, batch, kind, qty, reason, status, resolution, decided_at, needs_collect, needs_refund, needs_reship)
select 'pgpk' || n, '00000000-0000-4000-8000-0000000021b1', ('00000000-0000-4000-8000-0000000021c' || n)::uuid, '00000000-0000-4000-8000-0000000021e1', '00000000-0000-4000-8000-0000000021f1',
       case when n in (1, 2) then '00000000-0000-4000-8000-0000000021a1'::uuid else gen_random_uuid() end,
       case when n = 3 then 'exchange' else 'refund' end, 1,
       case when n = 3 then '오배송' when n = 7 then '파손 · 누액' else '단순 변심' end,
       case when n = 6 then 'pending' else 'progress' end,
       case n when 3 then 'reship_collect' when 6 then null when 7 then 'refund' else 'partial' end,
       case when n = 6 then null else now() - interval '1 day' - n * interval '1 minute' end,
       n not in (6, 7), n not in (3, 6), n = 3
  from generate_series(1, 8) n;

create or replace function pg_temp.st(c text) returns text language sql as $$
  select public.myr_claim_pickup_state(r, i) from public.myr_refund_requests r join public.myr_order_items i on i.id = r.order_item_id where r.code = c $$;
create or replace function pg_temp.mine(g jsonb) returns jsonb language sql as $$
  select coalesce(jsonb_agg(x order by x ->> 'tracking_no'), '[]'::jsonb) from jsonb_array_elements(g -> 'groups') x where (x -> 'codes') ?| array['pgpk1','pgpk2','pgpk3','pgpk4','pgpk5','pgpk6','pgpk7'] $$;

-- 회수 상태
select is(array[pg_temp.st('pgpk1'), pg_temp.st('pgpk3'), pg_temp.st('pgpk4'), pg_temp.st('pgpk5'), pg_temp.st('pgpk6'), pg_temp.st('pgpk7')],
          array['due', 'due', 'manual', 'due', null, null], '상태 — 신청할 차례 · 직접 보낸 줄은 manual · 처리 대기 · 회수 없는 환불은 null');
select is((select array_agg(public.myr_claim_pickup_startable(r, i, now()) order by r.code) from public.myr_refund_requests r join public.myr_order_items i on i.id = r.order_item_id where r.code in ('pgpk1', 'pgpk4', 'pgpk5')),
          array[true, false, false], '시작할 수 있나 — 원 송장이 없거나 직접 보낸 줄은 아니다');

-- 다시 신청은 실패한 요청만 · 없는 요청
select is(public.myr_app_claim_pickup_begin(' PGPK8 '), '{"ok": true, "groups": [{"codes": ["pgpk8"], "tracking_no": "44440000448"}]}'::jsonb, '대행 승인 직후(신청할 차례) — 코드로 바로 신청');
select is(public.myr_app_claim_pickup_record('{pgpk8}', true, 'RP8') ->> 'count', '1', '대행 승인 직후 신청 — 접수 기록');
select is(public.myr_app_claim_pickup_begin('pgpk404'), '{"ok": false, "code": "NOT_FOUND"}'::jsonb, '없는 요청 — NOT_FOUND');
select is(public.myr_app_claim_pickup_begin('pgpk4'), '{"ok": false, "code": "NOT_PENDING"}'::jsonb, '직접 보낸 줄 — NOT_PENDING');
select is(public.myr_app_claim_pickup_begin('pgpk6'), '{"ok": false, "code": "NOT_PENDING"}'::jsonb, '처리 대기(회수 단계 아님) — NOT_PENDING');
select is(public.myr_app_claim_pickup_begin('pgpk8'), '{"ok": false, "code": "NOT_PENDING"}'::jsonb, '접수된 요청 — NOT_PENDING');

-- 크론 신청 시작 — 같은 묶음 · 같은 원 송장은 한 번 · 원 송장 없는 줄 · 직접 보낸 줄 · 처리 대기는 없다
create temp table _b1 as select public.myr_app_claim_pickup_begin(null, 1000) g;
select is(pg_temp.mine((select g from _b1)),
          '[{"codes": ["pgpk1", "pgpk2"], "tracking_no": "111100001111"}, {"codes": ["pgpk3"], "tracking_no": "222200002222"}]'::jsonb,
          '크론 — 묶음 · 원 송장별(1 · 2 한 번 · 3 따로)');
select is((select count(*)::int from public.myr_refund_requests where code like 'pgpk%' and pickup_started_at is not null), 3, '시작 시각 — 잡은 요청만');
select is(pg_temp.mine(public.myr_app_claim_pickup_begin(null, 1000)), '[]'::jsonb, '10분 안에는 다시 잡지 않는다');
select is((select public.myr_claim_pickup_startable(r, i, now() + interval '11 minutes') from public.myr_refund_requests r join public.myr_order_items i on i.id = r.order_item_id where r.code = 'pgpk1'),
          true, '10분이 지나면 끝나지 않은 신청을 다시 잡는다');

-- 결과를 기록할 수 있나 — 시작한 신청(1 · 2 · 3)만 · 시작 안 한 요청(4 직접 보낸 줄 · 5 송장 전) · 처리 대기(6)는 아니다
select is((select array_agg(public.myr_claim_pickup_recordable(r, i) order by r.code) from public.myr_refund_requests r join public.myr_order_items i on i.id = r.order_item_id
            where r.code in ('pgpk1', 'pgpk3', 'pgpk4', 'pgpk5', 'pgpk6')), array[true, true, false, false, false], '기록할 수 있나 — 시작한 신청만');

-- 결과 기록 — 거부 코드
select is(public.myr_app_claim_pickup_record('{pgpk1}', null), '{"ok": false, "code": "BAD_RESULT"}'::jsonb, '결과 없음 — BAD_RESULT');
select is(public.myr_app_claim_pickup_record('{pgpk4,pgpk6}', true, 'RP1'), '{"ok": false, "code": "NOT_STARTED"}'::jsonb, '시작하지 않은 요청 — NOT_STARTED');

-- 실패 — 두 요청 같이 · 이유는 이벗 실패 이유 규칙(앞뒤 공백 · 300자)
select is(public.myr_app_claim_pickup_record('{PGPK1, pgpk2 }', false, null, '  이벗 서버 오류(HTTP 500) ') ->> 'count', '2', '실패 기록 — 묶음 두 요청');
select is(array[pg_temp.st('pgpk1'), pg_temp.st('pgpk2')], array['failed', 'failed'], '상태 — 실패');
select is((select array[pickup_fail_reason, (pickup_started_at is null)::text, (pickup_failed_at is not null)::text] from public.myr_refund_requests where code = 'pgpk1'),
          array['이벗 서버 오류(HTTP 500)', 'true', 'true'], '실패 이유 · 시작 시각 지움 · 실패 시각');
update public.myr_refund_requests set pickup_failed_at = now() - interval '1 hour' where code in ('pgpk1', 'pgpk2');
select is(pg_temp.mine(public.myr_app_claim_pickup_begin(null, 1000)), '[]'::jsonb, '크론은 실패한 요청을 다시 신청하지 않는다');

-- 운영 [회수 다시 신청] — 그 요청의 묶음 · 원 송장 전부 · 잡혀 있으면 BUSY
select is(public.myr_app_claim_pickup_begin(' PGPK2 '), '{"ok": true, "groups": [{"codes": ["pgpk1", "pgpk2"], "tracking_no": "111100001111"}]}'::jsonb, '다시 신청 — 같은 묶음 두 요청');
select is(public.myr_app_claim_pickup_begin('pgpk1'), '{"ok": false, "code": "BUSY"}'::jsonb, '이미 신청 중 — BUSY');

-- 성공 — 접수 코드 · 실패 기록 지움 · 같은 신청을 두 번 기록하지 않는다
select is(public.myr_app_claim_pickup_record('{pgpk1,pgpk2}', true, ' RP2612040001 ') ->> 'count', '2', '성공 기록 — 묶음 두 요청');
select is(array[pg_temp.st('pgpk1'), pg_temp.st('pgpk2')], array['requested', 'requested'], '상태 — 접수됨');
select is((select array[pickup_code, (pickup_at is not null)::text, coalesce(pickup_fail_reason, 'null'), (pickup_failed_at is null)::text] from public.myr_refund_requests where code = 'pgpk2'),
          array['RP2612040001', 'true', 'null', 'true'], '접수 코드 · 접수 시각 · 실패 기록 지움');
select is(public.myr_app_claim_pickup_record('{pgpk1}', true, 'RP2'), '{"ok": false, "code": "NOT_STARTED"}'::jsonb, '이미 기록한 신청 — NOT_STARTED');
select is(public.myr_app_claim_pickup_begin('pgpk1'), '{"ok": false, "code": "NOT_PENDING"}'::jsonb, '접수된 요청 다시 신청 — NOT_PENDING');
select is(public.myr_app_claim_pickup_record('{pgpk3}', true, null) ->> 'count', '1', '접수 코드 없는 성공(바인허브 rpickCode ?? null 과 같음)');
select is((select array[coalesce(pickup_code, 'null'), pg_temp.st('pgpk3')] from public.myr_refund_requests where code = 'pgpk3'), array['null', 'requested'], '코드 없이도 접수됨');

-- 회수 운송장 받을 요청 — 원 송장별 · 접수됨만
select is((select coalesce(jsonb_agg(x order by x ->> 'tracking_no'), '[]'::jsonb) from jsonb_array_elements(public.myr_app_claim_pickup_sync_candidates()) x where (x -> 'codes') ?| array['pgpk1','pgpk2','pgpk3','pgpk4','pgpk5','pgpk6','pgpk7']),
          '[{"codes": ["pgpk1", "pgpk2"], "tracking_no": "111100001111"}, {"codes": ["pgpk3"], "tracking_no": "222200002222"}]'::jsonb, '운송장 받을 요청 — 원 송장별');

-- 회수 운송장 기록
select is(public.myr_app_claim_pickup_tracking('{pgpk1}', '12-ab'), '{"ok": false, "code": "BAD_TRACKING"}'::jsonb, '운송장 형식 — BAD_TRACKING');
select is(public.myr_app_claim_pickup_tracking('{pgpk4,pgpk5}', '987600009876'), '{"ok": false, "code": "NOT_READY"}'::jsonb, '접수되지 않은 요청 — NOT_READY');
select is(public.myr_app_claim_pickup_tracking('{pgpk1,pgpk2}', '5612-3377 0941') ->> 'count', '2', '회수 운송장 — 묶음 두 요청');
select is((select array[pickup_tracking_no, (pickup_tracking_at is not null)::text, pg_temp.st(code)] from public.myr_refund_requests where code = 'pgpk1'),
          array['561233770941', 'true', 'tracking'], '운송장(공백 · - 없앰) · 받은 시각 · 상태 운송장 나옴');
select is(public.myr_app_claim_pickup_tracking('{pgpk1}', '111122223333'), '{"ok": false, "code": "NOT_READY"}'::jsonb, '이미 받은 운송장은 덮지 않는다 — NOT_READY');
select is((select count(*)::int from jsonb_array_elements(public.myr_app_claim_pickup_sync_candidates()) x where (x -> 'codes') ? 'pgpk1'), 0, '운송장이 나오면 받을 요청에서 빠진다');
select is((select array[(c -> 'pickup' ->> 'state'), (c -> 'pickup' ->> 'code'), (c -> 'pickup' ->> 'tracking_no')]
             from (select public.myr_refund_request_json(r) c from public.myr_refund_requests r where code = 'pgpk1') x),
          array['tracking', 'RP2612040001', '561233770941'], '응답 pickup — 상태 · 접수 코드 · 회수 운송장');
select is((select public.myr_refund_request_json(r) -> 'pickup' ->> 'state' from public.myr_refund_requests r where code = 'pgpk4'), 'manual', '응답 — 직접 보낸 줄 manual');

-- 회수 완료 뒤에는 회수 단계가 아니다(상태 null) · 기록은 남는다
select is(public.myr_app_admin_claim_collected('pgpk1') ->> 'ok', 'true', '회수 완료');
select is((select array[coalesce(pg_temp.st('pgpk1'), 'null'), pickup_tracking_no] from public.myr_refund_requests where code = 'pgpk1'), array['null', '561233770941'], '회수 완료 뒤 상태 null · 회수 운송장 기록은 남는다');

select * from finish();
rollback;
