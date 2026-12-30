-- pgTAP — 0144 교환 재발송: 권한 · 단계(배송 완료 때 끝) · 교환 발송 상태 · 11시 발주 대상 · 발주 시작 잠금(직접 입력과 두 번 나가지 않게) · 발주 성공 · 실패 · 18시 송장 · 배송 완료(91 · 10일) ·
--         [송장 직접 입력](거부 코드 전부 · 운영 기록 · 고치기) · 발송 10일 자동 완료 · 다음 발주 시각 · 운영 콘솔 상태 · 탭 · 배지 · 재고
begin;
select plan(95);

-- ---------- 권한 — 새 RPC 는 service_role 만 · 판정 함수는 아무도 ----------
select function_privs_are('public', 'myr_app_claim_reship_begin', '{}'::text[], 'anon', '{}'::text[], 'anon 은 reship_begin 불가');
select function_privs_are('public', 'myr_app_claim_reship_begin', '{}'::text[], 'authenticated', '{}'::text[], 'authenticated 도 reship_begin 불가');
select function_privs_are('public', 'myr_app_claim_reship_begin', '{}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 reship_begin 가능');
select hasnt_function('public', 'myr_app_claim_reship_candidates', '{}'::text[], '잠그지 않는 발주 대상 읽기는 없다(발주 시작 begin 하나)');
select function_privs_are('public', 'myr_claim_reship_busy', '{myr_refund_requests,"timestamp with time zone"}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 reship_busy 불가');
select function_privs_are('public', 'myr_ebut_lock_wait', '{}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 ebut_lock_wait 불가');
select function_privs_are('public', 'myr_app_claim_reship_registered', '{uuid[]}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 reship_registered 불가');
select function_privs_are('public', 'myr_app_claim_reship_registered', '{uuid[]}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 reship_registered 가능');
select function_privs_are('public', 'myr_app_claim_reship_fail', '{uuid[],text}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 reship_fail 불가');
select function_privs_are('public', 'myr_app_claim_reship_fail', '{uuid[],text}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 reship_fail 가능');
select function_privs_are('public', 'myr_app_claim_reship_sync_candidates', '{}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 reship_sync_candidates 불가');
select function_privs_are('public', 'myr_app_claim_reship_sync_candidates', '{}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 reship_sync_candidates 가능');
select function_privs_are('public', 'myr_app_claim_reship_ship', '{uuid,text,text,boolean}'::text[], 'anon', '{}'::text[], 'anon 은 reship_ship 불가');
select function_privs_are('public', 'myr_app_claim_reship_ship', '{uuid,text,text,boolean}'::text[], 'authenticated', '{}'::text[], 'authenticated 도 reship_ship 불가');
select function_privs_are('public', 'myr_app_claim_reship_ship', '{uuid,text,text,boolean}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 reship_ship 가능');
select function_privs_are('public', 'myr_app_claim_reship_auto_deliver', '{"timestamp with time zone"}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 reship_auto_deliver 불가');
select function_privs_are('public', 'myr_app_claim_reship_auto_deliver', '{"timestamp with time zone"}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 reship_auto_deliver 가능');
select function_privs_are('public', 'myr_app_admin_claim_reship', '{text,text,text,uuid}'::text[], 'anon', '{}'::text[], 'anon 은 admin_claim_reship 불가');
select function_privs_are('public', 'myr_app_admin_claim_reship', '{text,text,text,uuid}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 admin_claim_reship 가능');
select hasnt_function('public', 'myr_app_admin_claim_reship', array['text', 'text', 'text'], '옛 스크립트 시그니처(인자 셋)는 지웠다');
select function_privs_are('public', 'myr_claim_reship_state', '{myr_refund_requests}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 reship_state 불가');
select function_privs_are('public', 'myr_claim_reship_typable', '{myr_refund_requests}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 reship_typable 불가');
select function_privs_are('public', 'myr_product_reship_qty', '{myr_products}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 product_reship_qty 불가');
select function_privs_are('public', 'myr_prepare_next_run', '{"timestamp with time zone"}'::text[], 'anon', '{}'::text[], 'anon 은 prepare_next_run 불가');

-- ---------- 픽스처 ----------
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values ('00000000-0000-4000-8000-0000000024a9', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'pgtap-reship-admin@myr.test', '', now(), '{"provider":"email","providers":["email"]}', '{}', now(), now());
insert into public.sellers (id, name, handle, platform, active) values ('00000000-0000-4000-8000-0000000024e1', '재발송 서아', '@pgtap.rs', 'instagram', true);
-- a = 직접 재고(재고 50) · b = 이벗 재고(코드 pgtap-rs-ebut · 이벗 재고 40)
insert into public.myr_products (id, code, seller_id, category, name, price, stock, status, icon, ebut_goods_code)
values ('00000000-0000-4000-8000-0000000024f1', 'pgtap-rs-a', '00000000-0000-4000-8000-0000000024e1', 'diet', '재발송 젤리', 20000, 50, 'listed', 'grape', null),
       ('00000000-0000-4000-8000-0000000024f2', 'pgtap-rs-b', '00000000-0000-4000-8000-0000000024e1', 'diet', '재발송 차', 20000, 0, 'listed', 'leaf', 'pgtap-rs-ebut');
insert into public.myr_ebut_stock (code, qty) values ('pgtap-rs-ebut', 40) on conflict (code) do update set qty = excluded.qty;
insert into public.myr_orders (id, code, status, paid_at, created_at, buyer_name, shipping, order_name, items_amount)
values ('00000000-0000-4000-8000-0000000024b1', 'pgtap-rs-1', 'PAID', now() - interval '9 days', now() - interval '9 days', '오서윤',
        '{"recipient":"오서윤","phone":"01012345678","postcode":"06000","address1":"서울 강남구 테헤란로 1","address2":"101호","memo":"문 앞"}', 'rs', 200000);
insert into public.myr_order_items (id, order_id, product_id, seller_id, product_name, option_name, qty, unit_price, ship_status, ebut_registered_at, courier, tracking_no, shipped_at, delivered_at)
select ('00000000-0000-4000-8000-0000000024' || lpad(n::text, 2, '0'))::uuid, '00000000-0000-4000-8000-0000000024b1',
       case when n in (1, 2, 3, 4) then '00000000-0000-4000-8000-0000000024f1' else '00000000-0000-4000-8000-0000000024f2' end::uuid,
       '00000000-0000-4000-8000-0000000024e1', case when n in (1, 2, 3, 4) then '재발송 젤리' else '재발송 차' end, case when n = 1 then '포도' else '' end,
       2, 20000, 'DELIVERED', now() - interval '8 days', 'CJ대한통운', '6666000066' || lpad(n::text, 2, '0'), now() - interval '8 days', now() - interval '7 days'
  from generate_series(1, 6) n;
-- 요청: rs1 파손 재발송(회수 없음 · 승인됨 → 발주 예정 · 수량 2) · rs2 오배송 회수 후 재발송(회수 전) · rs3 파손 재발송(직접 입력용) · rs4 부분 환불(재발송 아님)
--       rs5 이벗 재고 상품 파손 재발송(발주 예정) · rs6 이벗 재고 상품 승인 전 교환(재고에서 빼지 않는다)
insert into public.myr_refund_requests (code, order_id, order_item_id, seller_id, product_id, kind, qty, reason, status, resolution, decided_at, decided_role,
                                        needs_collect, needs_refund, needs_reship)
select 'pgrs' || n, '00000000-0000-4000-8000-0000000024b1', ('00000000-0000-4000-8000-0000000024' || lpad(n::text, 2, '0'))::uuid, '00000000-0000-4000-8000-0000000024e1',
       case when n in (1, 2, 3, 4) then '00000000-0000-4000-8000-0000000024f1' else '00000000-0000-4000-8000-0000000024f2' end::uuid,
       case when n = 4 then 'refund' else 'exchange' end, case when n = 1 then 2 else 1 end,
       case when n = 2 then '오배송' when n = 4 then '단순 변심' else '파손 · 누액' end,
       case when n = 6 then 'pending' else 'progress' end,
       case when n = 6 then null when n = 2 then 'reship_collect' when n = 4 then 'partial' else 'reship' end,
       case when n = 6 then null else now() - interval '2 days' - n * interval '1 minute' end,
       case when n = 6 then null else 'seller' end,
       n in (2, 4), n = 4, n in (1, 2, 3, 5)
  from generate_series(1, 6) n;

create function pg_temp.rs(p_code text) returns public.myr_refund_requests language sql as $$ select * from public.myr_refund_requests where code = p_code $$;
create function pg_temp.st(p_code text) returns text language sql as $$ select public.myr_claim_reship_state(pg_temp.rs(p_code)) $$;
create function pg_temp.ph(p_code text) returns text language sql as $$
  select public.myr_admin_claim_phase(r, i) from public.myr_refund_requests r join public.myr_order_items i on i.id = r.order_item_id where r.code = p_code $$;
-- 발주 대상 보기 — begin 으로 고른 뒤 픽스처 잠금을 되돌린다(잠금 자체는 아래 "발주 시작 잠금"에서 본다)
create function pg_temp.begin_peek() returns jsonb language plpgsql as $$
declare v jsonb;
begin
  v := public.myr_app_claim_reship_begin();
  update public.myr_refund_requests set reship_started_at = null where code like 'pgrs%';
  return v;
end $$;
create function pg_temp.cand() returns text[] language sql as $$
  select coalesce(array_agg(x ->> 'code' order by x ->> 'code'), '{}') from jsonb_array_elements(pg_temp.begin_peek()) x where x ->> 'code' like 'pgrs%' $$;
create function pg_temp.sync() returns text[] language sql as $$
  select coalesce(array_agg(x ->> 'code' order by x ->> 'code'), '{}') from jsonb_array_elements(public.myr_app_claim_reship_sync_candidates()) x where x ->> 'code' like 'pgrs%' $$;
create function pg_temp.id(p_code text) returns uuid language sql as $$ select id from public.myr_refund_requests where code = p_code $$;

-- ---------- 단계 · 상태 ----------
select is(array[pg_temp.st('pgrs1'), pg_temp.st('pgrs2'), pg_temp.st('pgrs4'), pg_temp.st('pgrs6')], array['due', null, null, null]::text[],
          '교환 발송 상태 — 재발송 단계만(회수 전 · 환불 · 승인 전은 null)');
select is(public.myr_refund_request_step(pg_temp.rs('pgrs2')), 'collect', '회수 후 재발송은 회수가 먼저');
select is(pg_temp.ph('pgrs1'), 'reship', '운영 콘솔 상태 — 발주 예정은 reship');
select is(pg_temp.cand(), array['pgrs1', 'pgrs3', 'pgrs5'], '11시 발주 대상 — 발주 예정인 교환만(회수 전 · 환불 · 승인 전 제외 · 결제 · 11시 마감과 관계없이)');
select is((select x - 'item_id' - 'order_id' - 'ordered_at' - 'seller_id' from jsonb_array_elements(pg_temp.begin_peek()) x where x ->> 'code' = 'pgrs1'),
          jsonb_build_object('code', 'pgrs1', 'order_code', 'pgtap-rs-1', 'paid_at', null, 'goods_code', 'pgtap-rs-a', 'goods_name', '재발송 젤리', 'goods_option', '포도', 'qty', 2,
                             'shipping', (select shipping from public.myr_orders where code = 'pgtap-rs-1')),
          '발주 대상 한 줄 — 원 줄 상품 · 옵션 · 요청 수량 · 원 주문 배송지 · 결제 없음');
select is((select (x ->> 'item_id')::uuid from jsonb_array_elements(pg_temp.begin_peek()) x where x ->> 'code' = 'pgrs1'), pg_temp.id('pgrs1'), '이벗 줄 번호 = 요청 id');

-- ---------- 발주 시작 잠금 — 크론이 이벗에 등록하는 사이 [송장 직접 입력]으로 두 번 나가지 않게 ----------
select is((select coalesce(array_agg(x ->> 'code' order by x ->> 'code'), '{}') from jsonb_array_elements(public.myr_app_claim_reship_begin()) x where x ->> 'code' like 'pgrs%'),
          array['pgrs1', 'pgrs3', 'pgrs5'], '발주 시작 — 고른 교환을 돌려준다');
select is((select count(*)::int from public.myr_refund_requests where code in ('pgrs1', 'pgrs3', 'pgrs5') and public.myr_claim_reship_busy(myr_refund_requests, now())), 3, '고른 교환은 잠긴다(발주 중)');
select is((select count(*)::int from jsonb_array_elements(public.myr_app_claim_reship_begin()) x where x ->> 'code' like 'pgrs%'), 0, '잠긴 교환은 다시 고르지 않는다(크론이 겹쳐 돌아도 한 번)');
select is(public.myr_app_admin_claim_reship('pgrs3', '우체국택배', '600011112222') ->> 'code', 'RESHIP_BUSY', '발주 중에는 [송장 직접 입력] RESHIP_BUSY(이벗도 받고 직접 입력도 남는 일을 막는다)');
select is((pg_temp.rs('pgrs3')).reship_tracking_no, null::text, 'RESHIP_BUSY 면 송장을 남기지 않는다');
select ok(not public.myr_claim_reship_busy(pg_temp.rs('pgrs3'), now() + interval '11 minutes'), '잠금은 10분 — 크론이 끝내 기록하지 못해도 다음에 다시 고른다');
select is(public.myr_ebut_lock_wait(), interval '10 minutes', '잠금 시간 하나(10분) — 회수 신청 · 교환 발주가 같은 값');
update public.myr_refund_requests set pickup_started_at = now() - interval '9 minutes' where code = 'pgrs2';
select is(array[public.myr_claim_pickup_busy(pg_temp.rs('pgrs2'), now()), public.myr_claim_pickup_busy(pg_temp.rs('pgrs2'), now() + interval '2 minutes')], array[true, false],
          '회수 신청 잠금도 같은 시간(0143 결과 그대로 — 9분 전 시작은 잠김 · 11분째는 풀림)');
update public.myr_refund_requests set pickup_started_at = null where code = 'pgrs2';
update public.myr_refund_requests set reship_started_at = now() - interval '11 minutes' where code in ('pgrs1', 'pgrs3', 'pgrs5');
select is((public.myr_refund_request_json(pg_temp.rs('pgrs1')) #>> '{reship,next_run}')::timestamptz, public.myr_prepare_next_run(now()), '응답 reship.next_run — 발주 전이면 다음 평일 11시');
select is(array[public.myr_prepare_next_run('2026-12-30 01:59+00'), public.myr_prepare_next_run('2026-12-30 02:00+00'), public.myr_prepare_next_run('2027-01-01 03:00+00')],
          array['2026-12-30 02:00+00', '2026-12-31 02:00+00', '2027-01-04 02:00+00']::timestamptz[], '다음 발주 시각 — 오늘 11시 전이면 오늘 · 지나면 다음 날 · 금요일 뒤는 월요일');

-- ---------- 재고 ----------
-- a: 재고 50 − 판매(줄 4개 × 2) 8 − 교환(rs1 2 · rs2 1 · rs3 1) 4 = 38 · b: 이벗 40 − 안 나간 줄 0(배송 완료) − 안 나간 교환(rs5 1 · rs6 승인 전 제외) 1 = 39
select is((select array_agg(public.myr_product_reship_qty(p) order by p.code) from public.myr_products p where p.code like 'pgtap-rs-%'), array[4, 1], '재고에서 뺄 교환 수량 — 직접 재고 4 · 이벗 재고 1');
select is((select array_agg(public.myr_product_left(p) order by p.code) from public.myr_products p where p.code like 'pgtap-rs-%'), array[38, 39], '판매 가능 재고에서 교환 수량을 뺀다');
select is((select public.myr_product_stock_for_left(p, 38) from public.myr_products p where p.code = 'pgtap-rs-a'), 50, '재고 수정 — 남은 재고 38 → 처음 재고 50(교환 수량도 더한다 · 수정한 값이 그대로 보인다)');

-- ---------- 11시 발주 실패 · 성공 ----------
select is(public.myr_app_claim_reship_fail(array[pg_temp.id('pgrs5'), pg_temp.id('pgrs2')], '이벗 서버 오류(HTTP 500)'), '{"ok": true, "count": 1}'::jsonb, '발주 실패 기록 — 발주 전인 교환만(회수 전 rs2 는 빼고)');
select is((pg_temp.rs('pgrs5')).reship_started_at, null::timestamptz, '발주 실패 기록이 잠금을 푼다');
select is(array[pg_temp.st('pgrs5'), pg_temp.ph('pgrs5')], array['failed', 'reship_failed'], '발주 실패 → 상태 failed · 운영 콘솔 reship_failed');
select is((public.myr_refund_request_json(pg_temp.rs('pgrs5')) -> 'reship') - 'failed_at' - 'next_run',
          '{"state": "failed", "route": null, "ebut_at": null, "fail_reason": "이벗 서버 오류(HTTP 500)", "delivered_at": null}'::jsonb, '응답 reship — 실패 이유');
select ok('pgrs5' = any (pg_temp.cand()), '발주 실패는 다음 11시에 다시 대상');
select ok('exchanges' = any (public.myr_admin_claim_tabs('reship_failed', false)), '발주 실패는 교환 탭');
select is((select jsonb_build_object('failed', (c ->> 'reship_failed')::int >= 1, 'urgent', (c ->> 'urgent')::boolean,
                                     'todo', (c ->> 'claims_todo')::int = (c ->> 'claim_collect')::int + (c ->> 'pickup_failed')::int + (c ->> 'refund_failed')::int + (c ->> 'reship_failed')::int)
             from (select public.myr_app_admin_cs_counts() as c) s),
          '{"failed": true, "urgent": true, "todo": true}'::jsonb, '배지 — 교환 발주 실패를 claims_todo · urgent(빨강)에 넣는다');
select is(public.myr_app_claim_reship_registered(array[pg_temp.id('pgrs1'), pg_temp.id('pgrs5'), pg_temp.id('pgrs4')]),
          jsonb_build_object('ok', true, 'count', 2, 'ids', (select to_jsonb(array_agg(id order by id)) from public.myr_refund_requests where code in ('pgrs1', 'pgrs5'))),
          '발주 성공 기록 — 발주 전인 교환만(환불 rs4 빼고) · 기록한 요청 ids(크론이 이벗이 받은 수와 맞춰 본다)');
select is((pg_temp.rs('pgrs1')).reship_started_at, null::timestamptz, '발주 성공 기록이 잠금을 푼다');
select is((select jsonb_build_object('state', public.myr_claim_reship_state(r), 'route', public.myr_claim_reship_route(r), 'failed', r.reship_failed_at, 'reason', r.reship_fail_reason)
             from public.myr_refund_requests r where r.code = 'pgrs5'),
          '{"state": "registered", "route": "ebut", "failed": null, "reason": null}'::jsonb, '발주 성공 → 이벗 발주됨 · 실패 지움');
select is(public.myr_app_claim_reship_registered(array[pg_temp.id('pgrs1')]), '{"ok": true, "count": 0, "ids": []}'::jsonb, '이미 발주된 교환은 다시 기록하지 않는다(ids 비어 있음 → 크론 CRITICAL)');
select is(pg_temp.cand(), array['pgrs3'], '발주된 교환은 발주 대상에서 빠진다');
select is(pg_temp.sync(), array['pgrs1', 'pgrs5'], '18시 송장 수집 대상 — 이벗 발주됨');
select ok(public.myr_refund_request_json(pg_temp.rs('pgrs1')) #> '{reship,next_run}' = 'null'::jsonb, '발주된 교환은 다음 발주 시각 없음');
-- 이벗 재고 상품 — 아직 송장 전이라 그대로 뺀다
select is((select public.myr_product_left(p) from public.myr_products p where p.code = 'pgtap-rs-b'), 39, '이벗 발주됨(송장 전) — 이벗 재고에서 계속 뺀다');

-- ---------- 18시 재발송 운송장 · 배송 완료 ----------
select is(public.myr_app_claim_reship_ship(pg_temp.id('pgrs1'), '택배', '123456789012') ->> 'code', 'BAD_COURIER', 'BAD_COURIER');
select is(public.myr_app_claim_reship_ship(pg_temp.id('pgrs1'), null, '12') ->> 'code', 'BAD_TRACKING', 'BAD_TRACKING');
select is(public.myr_app_claim_reship_ship('00000000-0000-4000-8000-000000000000', null, '123456789012') ->> 'code', 'NOT_FOUND', 'NOT_FOUND');
select is(public.myr_app_claim_reship_ship(pg_temp.id('pgrs3'), null, '123456789012') ->> 'code', 'WRONG_STATUS', '이벗에 발주되지 않은 교환 WRONG_STATUS');
select is((select jsonb_build_object('new', (j ->> 'newly_shipped')::boolean, 'delivered', (j ->> 'delivered')::boolean, 'status', j #>> '{request,status}', 'state', j #>> '{request,reship,state}',
                                     'tracking', j #>> '{request,reship_tracking_no}', 'step', j #>> '{request,step}')
             from (select public.myr_app_claim_reship_ship(pg_temp.id('pgrs1'), 'CJ대한통운', '7777-0000-1111') as j) s),
          '{"new": true, "delivered": false, "status": "progress", "state": "shipping", "tracking": "777700001111", "step": "reship"}'::jsonb, '재발송 운송장 → 배송 중(완료 아님 · 새 송장)');
select is((public.myr_app_claim_reship_ship(pg_temp.id('pgrs1'), 'CJ대한통운', '777700001111') ->> 'newly_shipped')::boolean, false, '같은 송장 다시 → 새 송장 아님(메일 한 번)');
select is(pg_temp.ph('pgrs1'), 'reship', '배송 중도 운영 콘솔 reship(운영 할 일 아님)');
select ok(not public.myr_claim_reship_typable(pg_temp.rs('pgrs1')), '이벗이 보낸 교환은 송장 직접 입력 불가');
select is((select jsonb_build_object('delivered', (j ->> 'delivered')::boolean, 'status', j #>> '{request,status}', 'at', j #>> '{request,reship,delivered_at}' is not null)
             from (select public.myr_app_claim_reship_ship(pg_temp.id('pgrs1'), 'CJ대한통운', '777700001111', true) as j) s),
          '{"delivered": true, "status": "done", "at": true}'::jsonb, '택배사 배송 완료(91) → 교환 완료');
select is(public.myr_app_claim_reship_ship(pg_temp.id('pgrs1'), null, '777700001111') ->> 'code', 'WRONG_STATUS', '완료된 교환은 더 받지 않는다');
select ok(not ('pgrs1' = any (pg_temp.sync())), '완료된 교환은 송장 수집 대상에서 빠진다');
-- 발송 10일: rs5 를 이벗 송장으로 배송 중 → 발송 시각을 11일 전으로 → 다음 송장 수집에서 완료
select is(public.myr_app_claim_reship_ship(pg_temp.id('pgrs5'), null, '888800001111') ->> 'delivered', 'false', '이벗 재고 상품 재발송 운송장');
select is((select public.myr_product_left(p) from public.myr_products p where p.code = 'pgtap-rs-b'), 40, '재발송 운송장이 붙으면 이벗 재고에서 더 빼지 않는다(이벗 재고가 줄어든다)');
update public.myr_refund_requests set reshipped_at = now() - interval '11 days' where code = 'pgrs5';
select ok(public.myr_claim_reship_auto_delivered(pg_temp.rs('pgrs5'), now()), '발송 10일 지남');
select is((select jsonb_build_object('delivered', (j ->> 'delivered')::boolean, 'status', j #>> '{request,status}')
             from (select public.myr_app_claim_reship_ship(pg_temp.id('pgrs5'), null, '888800001111') as j) s),
          '{"delivered": true, "status": "done"}'::jsonb, '택배사 배송 완료가 없어도 발송 10일이면 교환 완료');
select is(public.myr_line_auto_delivered((select i from public.myr_order_items i where i.id = '00000000-0000-4000-8000-000000002401'), now()), false,
          '주문 줄 10일 판정 그대로(배송 완료 줄은 false)');

-- ---------- [송장 직접 입력] ----------
select is(public.myr_app_admin_claim_reship('pgrs3', '택배', '123456789012', '00000000-0000-4000-8000-0000000024a9') ->> 'code', 'BAD_COURIER', '직접 입력 BAD_COURIER');
select is(public.myr_app_admin_claim_reship('pgrs3', 'CJ대한통운', '12', '00000000-0000-4000-8000-0000000024a9') ->> 'code', 'BAD_TRACKING', '직접 입력 BAD_TRACKING');
select is(public.myr_app_admin_claim_reship('pgrs0', 'CJ대한통운', '123456789012', '00000000-0000-4000-8000-0000000024a9') ->> 'code', 'NOT_FOUND', '직접 입력 NOT_FOUND');
select is(public.myr_app_admin_claim_reship('pgrs2', 'CJ대한통운', '123456789012', '00000000-0000-4000-8000-0000000024a9') ->> 'code', 'NOT_READY', '회수 전 교환 NOT_READY');
select is(public.myr_app_admin_claim_reship('pgrs4', 'CJ대한통운', '123456789012', '00000000-0000-4000-8000-0000000024a9') ->> 'code', 'NOT_READY', '재발송이 없는 요청 NOT_READY');
-- rs2 를 회수 완료 → 발주 예정 → 이벗 발주 → 직접 입력은 EBUT_REGISTERED
update public.myr_refund_requests set collected_at = now() where code = 'pgrs2';
select is(pg_temp.st('pgrs2'), 'due', '회수 완료 뒤 교환 발주 예정');
select is(public.myr_app_claim_reship_registered(array[pg_temp.id('pgrs2')]) ->> 'count', '1', 'rs2 이벗 발주');
select is(public.myr_app_admin_claim_reship('pgrs2', 'CJ대한통운', '123456789012', '00000000-0000-4000-8000-0000000024a9') ->> 'code', 'EBUT_REGISTERED', '이벗에 발주된 교환 EBUT_REGISTERED');
select is((select jsonb_build_object('typable', (j ->> 'reship_typable')::boolean, 'state', j #>> '{row,reship,state}') from (select public.myr_app_admin_claim('pgrs3') as j) s),
          '{"typable": true, "state": "due"}'::jsonb, '상세 reship_typable — 발주 전이면 [송장 직접 입력]');
select is((select jsonb_build_object('already', (j ->> 'already')::boolean, 'status', j #>> '{request,status}', 'state', j #>> '{request,reship,state}', 'route', j #>> '{request,reship,route}',
                                     'tracking', j #>> '{request,reship_tracking_no}')
             from (select public.myr_app_admin_claim_reship('pgrs3', '한진택배', '4400-2222-3333', '00000000-0000-4000-8000-0000000024a9') as j) s),
          '{"already": false, "status": "progress", "state": "shipping", "route": "manual", "tracking": "440022223333"}'::jsonb, '직접 입력 → 배송 중(바로 완료하지 않는다)');
select is((select jsonb_build_object('action', a.action, 'detail', a.detail) from public.myr_admin_actions a where a.target_kind = 'claim' and a.target_id = pg_temp.id('pgrs3')),
          '{"action": "reship", "detail": {"courier": "한진택배", "tracking_no": "440022223333"}}'::jsonb, '운영 처리 기록 reship');
select is((public.myr_app_admin_claim_reship('pgrs3', '한진택배', '440022223333', '00000000-0000-4000-8000-0000000024a9') ->> 'already')::boolean, true, '같은 송장 다시 → already');
select ok(not ('pgrs3' = any (pg_temp.cand())), '직접 입력한 교환은 이벗 발주 대상에서 빠진다(예약 취소)');
select ok(not ('pgrs3' = any (pg_temp.sync())), '직접 입력한 교환은 이벗 송장 수집 대상도 아니다');
select ok(public.myr_claim_reship_typable(pg_temp.rs('pgrs3')), '직접 입력한 송장은 고칠 수 있다');
select is(public.myr_app_admin_claim_reship('pgrs3', '롯데택배', '550033334444', '00000000-0000-4000-8000-0000000024a9') #>> '{request,reship_tracking_no}', '550033334444', '직접 입력 송장 고치기');
select is((select public.myr_product_reship_qty(p) from public.myr_products p where p.code = 'pgtap-rs-a'), 4, '직접 재고 상품 — 보낸 교환도 계속 뺀다(직접 재고는 우리가 센다)');

-- ---------- 발송 10일 자동 완료(18시 크론) ----------
select ok((public.myr_app_claim_reship_auto_deliver(now() + interval '9 days') ->> 'ok')::boolean, '9일 뒤 — 자동 완료 실행');
select is(pg_temp.st('pgrs3'), 'shipping', '발송 10일 전이면 그대로 배송 중');
select ok((public.myr_app_claim_reship_auto_deliver(now() + interval '11 days') ->> 'ok')::boolean, '11일 뒤 — 자동 완료 실행');
select is((select jsonb_build_object('status', r.status, 'delivered', r.reship_delivered_at is not null, 'phase', pg_temp.ph('pgrs3')) from public.myr_refund_requests r where r.code = 'pgrs3'),
          '{"status": "done", "delivered": true, "phase": "done"}'::jsonb, '직접 입력 송장도 발송 10일이면 교환 완료');

select * from finish();
rollback;
