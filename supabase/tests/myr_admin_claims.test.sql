-- pgTAP — 0143 운영 콘솔 교환 · 환불: 권한 · 대행 승인/반려(크리에이터와 같은 본문 · 처리한 쪽 · 운영 기록) · 메시지 한도 300 ·
--         회수 완료 검사(운송장 · 직접 회수 · 운송장 없이) · 환불 실패 3번 · 크론 제외 · 상태 · 탭 · 목록 · 상세 · 숫자 · 거부 코드 전부
begin;
select plan(122);

-- 권한 — 새 RPC 는 service_role 만 · 판정 함수는 아무도
select function_privs_are('public', 'myr_app_admin_claim_decide', '{text,uuid,text,text,text}'::text[], 'anon', '{}'::text[], 'anon 은 admin_claim_decide 불가');
select function_privs_are('public', 'myr_app_admin_claim_decide', '{text,uuid,text,text,text}'::text[], 'authenticated', '{}'::text[], 'authenticated 도 admin_claim_decide 불가');
select function_privs_are('public', 'myr_app_admin_claim_decide', '{text,uuid,text,text,text}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 admin_claim_decide 가능');
select function_privs_are('public', 'myr_app_admin_claim_list', '{text,text,"timestamp with time zone"}'::text[], 'anon', '{}'::text[], 'anon 은 admin_claim_list 불가');
select function_privs_are('public', 'myr_app_admin_claim_list', '{text,text,"timestamp with time zone"}'::text[], 'authenticated', '{}'::text[], 'authenticated 도 admin_claim_list 불가');
select function_privs_are('public', 'myr_app_admin_claim_list', '{text,text,"timestamp with time zone"}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 admin_claim_list 가능');
select function_privs_are('public', 'myr_app_admin_claim', '{text,"timestamp with time zone"}'::text[], 'anon', '{}'::text[], 'anon 은 admin_claim 불가');
select function_privs_are('public', 'myr_app_admin_claim', '{text,"timestamp with time zone"}'::text[], 'authenticated', '{}'::text[], 'authenticated 도 admin_claim 불가');
select function_privs_are('public', 'myr_app_admin_claim', '{text,"timestamp with time zone"}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 admin_claim 가능');
select function_privs_are('public', 'myr_app_claim_refund_fail', '{text,text,uuid}'::text[], 'anon', '{}'::text[], 'anon 은 claim_refund_fail 불가');
select function_privs_are('public', 'myr_app_claim_refund_fail', '{text,text,uuid}'::text[], 'authenticated', '{}'::text[], 'authenticated 도 claim_refund_fail 불가');
select function_privs_are('public', 'myr_app_claim_refund_fail', '{text,text,uuid}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 claim_refund_fail 가능');
select function_privs_are('public', 'myr_app_claim_refunded', '{text,integer,uuid}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 claim_refunded 가능');
select function_privs_are('public', 'myr_app_admin_claim_collected', '{text,uuid,boolean}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 claim_collected 가능');
select function_privs_are('public', 'myr_claim_pickup_busy', '{myr_refund_requests,"timestamp with time zone"}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 pickup_busy 불가');
select function_privs_are('public', 'myr_claim_collect_mode', '{myr_refund_requests,myr_order_items,"timestamp with time zone"}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 collect_mode 불가');
select function_privs_are('public', 'myr_claim_collect_mode', '{myr_refund_requests,myr_order_items,"timestamp with time zone"}'::text[], 'anon', '{}'::text[], 'anon 도 collect_mode 불가');
select function_privs_are('public', 'myr_claim_decide_apply', '{uuid,text,text,text,uuid,text}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 decide_apply 불가');
select function_privs_are('public', 'myr_claim_decide_apply', '{uuid,text,text,text,uuid,text}'::text[], 'anon', '{}'::text[], 'anon 도 decide_apply 불가');
select function_privs_are('public', 'myr_admin_claim_phase', '{myr_refund_requests,myr_order_items}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 claim_phase 불가');
select function_privs_are('public', 'myr_claim_refund_failed', '{myr_refund_requests}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 refund_failed 불가');
select function_privs_are('public', 'myr_claim_collect_ready', '{myr_refund_requests,myr_order_items}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 collect_ready 불가');
select function_privs_are('public', 'myr_claim_pickup_route', '{myr_refund_requests,myr_order_items}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 pickup_route 불가');
select function_privs_are('public', 'myr_claim_approve_next', '{myr_refund_requests,myr_order_items,text}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 approve_next 불가');
select hasnt_function('public', 'myr_app_admin_claim_collected', '{text}'::text[], '옛 collected(text) 는 없다');
select hasnt_function('public', 'myr_app_admin_claim_collected', '{text,uuid}'::text[], '옛 collected(text, uuid) 는 없다');
select hasnt_function('public', 'myr_app_claim_refunded', '{text,integer}'::text[], '옛 claim_refunded(text, integer) 는 없다');
select hasnt_function('public', 'myr_app_claim_pickup_record', '{text[],boolean,text,text}'::text[], '옛 pickup_record(인자 넷) 는 없다');
select is(array[public.myr_claim_message_max(), public.myr_claim_refund_tries()], array[300, 3], '한도 — 메시지 300자 · 환불 실패 3번');

-- 픽스처: 운영자 · 크리에이터 계정 · 한 주문 · 이벗 줄(4 만 운영이 직접 보낸 줄)
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values ('00000000-0000-4000-8000-0000000023a9', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'pgtap-adm-claims@myr.test', '', now(), '{"provider":"email","providers":["email"]}', '{}', now(), now()),
       ('00000000-0000-4000-8000-0000000023a8', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'pgtap-adm-claims-seller@myr.test', '', now(), '{"provider":"email","providers":["email"]}', '{}', now(), now());
insert into public.sellers (id, name, handle, platform, active, user_id) values ('00000000-0000-4000-8000-0000000023e1', '교환 민지', '@pgtap.ac', 'instagram', true, '00000000-0000-4000-8000-0000000023a8');
insert into public.myr_products (id, code, seller_id, category, name, price, stock, status, icon)
values ('00000000-0000-4000-8000-0000000023f1', 'pgtap-ac-a', '00000000-0000-4000-8000-0000000023e1', 'diet', '교환 젤리', 30000, 100, 'listed', 'grape');
insert into public.myr_orders (id, code, status, paid_at, created_at, buyer_name, shipping, order_name, items_amount)
values ('00000000-0000-4000-8000-0000000023b1', 'pgtap-ac-1', 'PAID', now() - interval '6 days', now() - interval '6 days', '한도윤', '{}', 'ac', 330000);
insert into public.myr_order_items (id, order_id, product_id, seller_id, product_name, option_name, qty, unit_price, ship_status, ebut_registered_at, courier, tracking_no, shipped_at, delivered_at)
select ('00000000-0000-4000-8000-0000000023' || lpad(n::text, 2, '0'))::uuid, '00000000-0000-4000-8000-0000000023b1', '00000000-0000-4000-8000-0000000023f1', '00000000-0000-4000-8000-0000000023e1',
       '교환 젤리', '', 1, 30000, 'DELIVERED', case when n = 4 then null else now() - interval '5 days' end, 'CJ대한통운', '5555000055' || lpad(n::text, 2, '0'),
       now() - interval '4 days', now() - interval '3 days'
  from generate_series(1, 11) n;
-- 요청: 1 승인 전 단순 변심 환불 · 2 승인 전 파손 교환 · 3 승인 전 파손 환불(크리에이터 승인) · 4 반품 직접 보낸 줄(회수 확인 필요 manual) · 5 반품 회수 신청 실패
--       6 반품 회수 접수(운송장 전) · 7 회수 후 재발송 운송장 나옴 · 8 파손 바로 환불(환불할 차례) · 9 완료 · 10 반려 · 11 승인 전(운영 반려)
insert into public.myr_refund_requests (code, order_id, order_item_id, seller_id, product_id, kind, qty, reason, status, resolution, decided_at, decided_role, done_at,
                                        needs_collect, needs_refund, needs_reship, pickup_at, pickup_failed_at, pickup_fail_reason, pickup_tracking_no, refund_amount, refunded_at, message)
select 'pgac' || n, '00000000-0000-4000-8000-0000000023b1', ('00000000-0000-4000-8000-0000000023' || lpad(n::text, 2, '0'))::uuid, '00000000-0000-4000-8000-0000000023e1', '00000000-0000-4000-8000-0000000023f1',
       case when n in (2, 7) then 'exchange' else 'refund' end, 1,
       case when n in (2, 3, 8) then '파손 · 누액' when n = 7 then '오배송' else '단순 변심' end,
       case when n in (1, 2, 3, 11) then 'pending' when n = 9 then 'done' when n = 10 then 'rejected' else 'progress' end,
       case when n in (1, 2, 3, 10, 11) then null when n = 7 then 'reship_collect' when n = 8 then 'refund' else 'partial' end,
       case when n in (1, 2, 3, 11) then null else now() - interval '1 day' - n * interval '1 minute' end,
       case when n in (1, 2, 3, 11) then null else 'seller' end,
       case when n in (9, 10) then now() - interval '1 hour' end,
       n in (4, 5, 6, 7, 9), n in (4, 5, 6, 8, 9), n = 7,
       case when n in (6, 7, 9) then now() - interval '20 hours' end,
       case when n = 5 then now() - interval '20 hours' end, case when n = 5 then '이벗 서버 오류(HTTP 500)' end,
       case when n in (7, 9) then '660011112222' end,
       case when n = 9 then 24000 end, case when n = 9 then now() - interval '1 hour' end,
       case when n = 10 then '사진으로 확인이 어려워요' end
  from generate_series(1, 11) n;
update public.myr_refund_requests set collected_at = now() - interval '2 hours' where code = 'pgac9';
-- 12 — 이벗으로 보내지 않은 줄(운영 [송장 입력])의 승인 전 단순 변심 환불 → 승인하면 운영이 직접 회수
insert into public.myr_order_items (id, order_id, product_id, seller_id, product_name, option_name, qty, unit_price, ship_status, ebut_registered_at, courier, tracking_no, shipped_at, delivered_at)
values ('00000000-0000-4000-8000-000000002312', '00000000-0000-4000-8000-0000000023b1', '00000000-0000-4000-8000-0000000023f1', '00000000-0000-4000-8000-0000000023e1',
        '교환 젤리', '', 1, 30000, 'DELIVERED', null, 'CJ대한통운', '555500005512', now() - interval '4 days', now() - interval '3 days');
insert into public.myr_refund_requests (code, order_id, order_item_id, seller_id, product_id, kind, qty, reason, status)
values ('pgac12', '00000000-0000-4000-8000-0000000023b1', '00000000-0000-4000-8000-000000002312', '00000000-0000-4000-8000-0000000023e1', '00000000-0000-4000-8000-0000000023f1',
        'refund', 1, '단순 변심', 'pending');

create or replace function pg_temp.ph(c text) returns text language sql as $$
  select public.myr_admin_claim_phase(r, i) from public.myr_refund_requests r join public.myr_order_items i on i.id = r.order_item_id where r.code = c $$;
create or replace function pg_temp.codes(j jsonb) returns text[] language sql as $$
  select coalesce(array_agg(x ->> 'code' order by x ->> 'code'), '{}') from jsonb_array_elements(j -> 'rows') x where x ->> 'code' like 'pgac%' $$;
create or replace function pg_temp.tabs(c text) returns text[] language sql as $$
  select public.myr_admin_claim_tabs(public.myr_admin_claim_phase(r, i), r.needs_refund) from public.myr_refund_requests r join public.myr_order_items i on i.id = r.order_item_id where r.code = c $$;

-- 상태 하나 — 칩 · 할 일 · 탭이 같이 읽는다
select is(array[pg_temp.ph('pgac1'), pg_temp.ph('pgac4'), pg_temp.ph('pgac5'), pg_temp.ph('pgac6'), pg_temp.ph('pgac7'), pg_temp.ph('pgac8'), pg_temp.ph('pgac9'), pg_temp.ph('pgac10')],
          array['waiting', 'collect', 'pickup_failed', 'pickup', 'collect', 'refund', 'done', 'rejected'],
          '상태 — 승인 전 · 직접 회수(manual)는 회수 확인 필요 · 회수 신청 실패 · 운송장 전 · 운송장 나옴 · 환불할 차례 · 완료 · 반려');
-- 회수 방법 — 이벗 줄 ebut · 이벗 아닌 줄 manual · 회수가 없으면 null(단계와 관계없이 — 완료된 요청도)
select is((select jsonb_agg(public.myr_claim_pickup_route(r, i) order by r.code) from public.myr_refund_requests r join public.myr_order_items i on i.id = r.order_item_id
            where r.code in ('pgac1', 'pgac4', 'pgac5', 'pgac8', 'pgac9')),
          '[null, "manual", "ebut", null, "ebut"]'::jsonb, '회수 방법 — 승인 전 · 직접 회수 · 이벗 회수 · 회수 없는 환불 · 완료(이벗)');
select is((select array_agg(public.myr_claim_collect_ready(r, i) order by r.code) from public.myr_refund_requests r join public.myr_order_items i on i.id = r.order_item_id where r.code in ('pgac4', 'pgac5', 'pgac6', 'pgac7', 'pgac8')),
          array[true, false, false, true, false], '회수 완료를 누를 수 있나 — 운송장 나옴 · 직접 회수만');
select is(jsonb_build_array(pg_temp.tabs('pgac4'), pg_temp.tabs('pgac7'), pg_temp.tabs('pgac5'), pg_temp.tabs('pgac9')),
          '[["refunds", "collect", "all"], ["exchanges", "collect", "all"], ["refunds", "all"], ["done", "all"]]'::jsonb,
          '탭 — 회수 확인 필요는 환불 · 교환 탭에도 · 완료');
select is(jsonb_build_array(pg_temp.tabs('pgac1'), pg_temp.tabs('pgac10')), '[[], []]'::jsonb, '승인 전 · 반려는 이 목록에 없다(고객 문의)');
select is(array[public.myr_admin_claim_home_tab('waiting', true), public.myr_admin_claim_home_tab('rejected', false), public.myr_admin_claim_home_tab('done', true),
                public.myr_admin_claim_home_tab('collect', true), public.myr_admin_claim_home_tab('reship', false)],
          array['inq_claims', 'inq_answered', 'done', 'refunds', 'exchanges'], '속한 곳 — 뒤로가기');

-- 목록
select is(public.myr_app_admin_claim_list('nope'), '{"ok": false, "code": "BAD_TAB"}'::jsonb, '모르는 탭 — BAD_TAB');
select is(pg_temp.codes(public.myr_app_admin_claim_list('refunds')), array['pgac4', 'pgac5', 'pgac6', 'pgac8'], '환불 탭 — 회수 단계 + 환불할 차례');
select is(pg_temp.codes(public.myr_app_admin_claim_list('exchanges')), array['pgac7'], '교환 탭');
select is(pg_temp.codes(public.myr_app_admin_claim_list('collect')), array['pgac4', 'pgac7'], '회수 확인 필요 탭');
select is(pg_temp.codes(public.myr_app_admin_claim_list('done')), array['pgac9'], '완료 탭');
select is(pg_temp.codes(public.myr_app_admin_claim_list('all')), array['pgac4', 'pgac5', 'pgac6', 'pgac7', 'pgac8', 'pgac9'], '전체 — 승인 전 · 반려 빼고');
select is(pg_temp.codes(public.myr_app_admin_claim_list('all', ' PGAC7 ')), array['pgac7'], '검색 — 요청번호');
select is(pg_temp.codes(public.myr_app_admin_claim_list('all', '교환 민')), array['pgac4', 'pgac5', 'pgac6', 'pgac7', 'pgac8', 'pgac9'], '검색 — 크리에이터 이름');
select is(pg_temp.codes(public.myr_app_admin_claim_list('done', 'pgac7')), '{}'::text[], '검색 — 완료 탭에도 같은 검색');
select is((select (j -> 'tabs' ->> 'collect')::int = (j ->> 'collect')::int and (j ->> 'collect_refund')::int <= (j ->> 'collect')::int from (select public.myr_app_admin_claim_list('collect') j) s),
          true, '요약 — 회수 확인 필요 = 탭 숫자 · 그중 환불');
select is((select jsonb_build_array((j ->> 'collect_refund')::int, (j ->> 'collect_reship')::int) from (select public.myr_app_admin_claim_list('collect') j) s),
          (select jsonb_build_array(count(*) filter (where r.needs_refund), count(*) filter (where not r.needs_refund))
             from public.myr_refund_requests r join public.myr_order_items i on i.id = r.order_item_id where public.myr_admin_claim_phase(r, i) = 'collect'),
          '요약 — 회수 확인 필요 중 환불 · 재발송(서버가 센다 · 픽스처 pgac4 반품 · pgac7 회수 후 재발송이 각각 들어간다)');
select is((select (j -> 'tabs' ->> 'all')::int from (select public.myr_app_admin_claim_list('all') j) s),
          (select count(*)::int from public.myr_refund_requests where status in ('progress', 'done')), '전체 숫자 = 진행 중 + 완료');
select is((select x - 'created_at' - 'decided_at' - 'due' - 'done_at' - 'product' - 'seller' - 'pickup' - 'reship' from jsonb_array_elements(public.myr_app_admin_claim_list('refunds', 'pgac5') -> 'rows') x),
          jsonb_build_object('kind', 'claim', 'code', 'pgac5', 'claim_kind', 'refund', 'status', 'progress', 'reason', '단순 변심', 'qty', 1,
                             'waiting', false, 'overdue', false, 'rejected', false, 'buyer', public.myr_mask_name('한도윤'), 'order_code', 'pgtap-ac-1', 'option', '',
                             'phase', 'pickup_failed', 'home_tab', 'refunds', 'resolution', 'partial', 'needs_refund', true, 'needs_collect', true, 'needs_reship', false,
                             'decided_role', 'seller', 'amount', 30000, 'refund_amount', null, 'courier', 'CJ대한통운',
                             'refund_fail', jsonb_build_object('failed', false, 'count', 0, 'at', null, 'reason', null)),
          '목록 줄 — 상태 · 속한 곳 · 처리 방법 · 금액(서버 값)');
select is((select x -> 'pickup' ->> 'state' from jsonb_array_elements(public.myr_app_admin_claim_list('refunds', 'pgac5') -> 'rows') x), 'failed', '목록 줄 — 회수 상태');

-- 숫자 — 목록과 같은 판정
select is((select array[(c ->> 'claim_collect')::int, (c ->> 'claim_collect_refund')::int]
             from (select public.myr_app_admin_cs_counts() c) s),
          (select array[(j ->> 'collect')::int, (j ->> 'collect_refund')::int] from (select public.myr_app_admin_claim_list('collect') j) s), '숫자 — 회수 확인 필요 · 그중 환불 = 목록 요약');
select is((public.myr_app_admin_cs_counts() ->> 'claim_collect_reship')::int, (public.myr_app_admin_claim_list('collect') ->> 'collect_reship')::int, '숫자 — 그중 재발송 = 목록 요약');
-- 배지 — 화면 두 곳(메뉴 · CS 하위 화면)이 같은 서버 합계를 읽는다
select is((select jsonb_build_array((c ->> 'claims_todo')::int = (c ->> 'claim_collect')::int + (c ->> 'pickup_failed')::int + (c ->> 'refund_failed')::int,
                                    (c ->> 'inquiries_todo')::int = (c ->> 'inquiry_waiting')::int + (c ->> 'claim_waiting')::int,
                                    (c ->> 'todo')::int = (c ->> 'claims_todo')::int + (c ->> 'inquiries_todo')::int)
             from (select public.myr_app_admin_cs_counts() c) s),
          '[true, true, true]'::jsonb, '배지 — 교환 · 환불 할 일 · 고객 문의 할 일 · 메뉴 합계');
select is((select (c ->> 'urgent')::boolean = ((c ->> 'late')::int + (c ->> 'pickup_failed')::int + (c ->> 'refund_failed')::int > 0) from (select public.myr_app_admin_cs_counts() c) s),
          true, '배지 빨강 — 기한 지남 · 회수 신청 실패 · 환불 실패(픽스처에 회수 신청 실패가 있어 true)');
select ok((public.myr_app_admin_cs_counts() ->> 'pickup_failed')::int >= 1, '숫자 — 회수 신청 실패');

-- 상세
select is(public.myr_app_admin_claim('pgac404'), '{"ok": false, "code": "NOT_FOUND"}'::jsonb, '없는 요청 — NOT_FOUND');
select is((select jsonb_build_array(j -> 'row' ->> 'phase', j -> 'request' ->> 'code', j ->> 'message_max', j -> 'log') from (select public.myr_app_admin_claim(' PGAC5 ') j) s),
          jsonb_build_array('pickup_failed', 'pgac5', '300', '[]'::jsonb), '상세 — 줄 · 요청 응답 · 메시지 한도 · 운영 기록');
select is(public.myr_app_admin_claim('pgac5') -> 'request' -> 'refund_fail', jsonb_build_object('failed', false, 'count', 0, 'at', null, 'reason', null), '요청 응답 — 환불 실패');

-- 승인하면 일어나는 일 — 회수가 필요하면 원 줄이 이벗 발송이면 이벗 회수 신청 · 아니면 운영이 직접 회수 · 회수 없는 환불은 바로 환불 · 나머지는 교환 발송
create or replace function pg_temp.nx(c text, res text) returns text language sql as $$
  select public.myr_claim_approve_next(r, i, res) from public.myr_refund_requests r join public.myr_order_items i on i.id = r.order_item_id where r.code = c $$;
select is(array[pg_temp.nx('pgac1', 'partial'), pg_temp.nx('pgac1', 'refund'), pg_temp.nx('pgac12', 'partial'), pg_temp.nx('pgac12', 'refund'),
                pg_temp.nx('pgac3', 'refund'), pg_temp.nx('pgac3', 'reship'), pg_temp.nx('pgac2', 'reship'), pg_temp.nx('pgac1', null)],
          array['pickup', 'pickup', 'manual', 'manual', 'refund', 'reship', 'reship', null],
          '승인 뒤 일 — 이벗 줄 반품 · 이벗 아닌 줄 반품(직접 회수) · 파손 바로 환불 · 재발송');
select is(jsonb_build_array(public.myr_app_admin_claim('pgac12') -> 'option_next', public.myr_app_admin_claim('pgac1') -> 'option_next', public.myr_app_admin_claim('pgac5') -> 'option_next'),
          '[{"partial": "manual", "refund": "manual"}, {"partial": "pickup", "refund": "pickup"}, {}]'::jsonb,
          '상세 — 승인 창 처리 방법마다 승인 뒤 일(승인 전 요청만)');

-- 운영 대행 승인 · 반려 — 거부 코드
select is(public.myr_app_admin_claim_decide('pgac404', '00000000-0000-4000-8000-0000000023a9', 'approve', 'partial', null), '{"ok": false, "code": "NOT_FOUND"}'::jsonb, '대행 — 없는 요청 NOT_FOUND');
select is(public.myr_app_admin_claim_decide('pgac1', '00000000-0000-4000-8000-0000000023a9', 'maybe', null, null), '{"ok": false, "code": "BAD_DECISION"}'::jsonb, '대행 — BAD_DECISION');
select is(public.myr_app_admin_claim_decide('pgac11', '00000000-0000-4000-8000-0000000023a9', 'reject', null, '  '), '{"ok": false, "code": "BAD_MESSAGE", "max": 300}'::jsonb, '대행 반려 — 메시지 없음 BAD_MESSAGE');
select is(public.myr_app_admin_claim_decide('pgac11', '00000000-0000-4000-8000-0000000023a9', 'reject', null, repeat('가', 301)), '{"ok": false, "code": "BAD_MESSAGE", "max": 300}'::jsonb, '대행 반려 — 301자 BAD_MESSAGE');
select is(public.myr_app_admin_claim_decide('pgac1', '00000000-0000-4000-8000-0000000023a9', 'approve', 'reship', null), '{"ok": false, "code": "BAD_RESOLUTION"}'::jsonb, '대행 — 선택지에 없는 처리 BAD_RESOLUTION');
select is(public.myr_app_admin_claim_decide('pgac4', '00000000-0000-4000-8000-0000000023a9', 'approve', 'partial', null) ->> 'code', 'NOT_PENDING', '대행 — 진행 중 요청 NOT_PENDING');
select is((select count(*)::int from public.myr_admin_actions where target_kind = 'claim' and actor = 'admin:00000000-0000-4000-8000-0000000023a9'), 0, '거절된 처리는 기록이 없다');

-- 대행 승인 — 반품(회수 필요) → 바로 회수 신청할 차례
create temp table _d1 as select public.myr_app_admin_claim_decide(' PGAC1 ', '00000000-0000-4000-8000-0000000023a9', 'approve', 'partial', repeat('나', 300)) j;
select is((select jsonb_build_array(j -> 'ok', j ->> 'next', j -> 'refund_now', j -> 'pickup_now', j -> 'request' ->> 'decided_role') from _d1),
          jsonb_build_array(true, 'pickup', false, true, 'admin'), '대행 승인(반품) — 300자 메시지 · 승인 뒤 이벗 회수 신청 · 처리한 쪽 admin');
select is((select array[decided_by::text, decided_role, resolution] from public.myr_refund_requests where code = 'pgac1'),
          array['00000000-0000-4000-8000-0000000023a9', 'admin', 'partial'], '승인 기록 — 처리한 사람 = 세션 운영자');
select is(pg_temp.ph('pgac1'), 'pickup', '승인 뒤 — 회수 접수 전');
select is((select jsonb_agg(jsonb_build_array(a.action, a.detail, a.actor)) from public.myr_admin_actions a join public.myr_refund_requests r on r.id = a.target_id where a.target_kind = 'claim' and r.code = 'pgac1'),
          '[["approve", {"resolution": "partial"}, "admin:00000000-0000-4000-8000-0000000023a9"]]'::jsonb, '운영 기록 — 승인 · 처리 방법');
select is(public.myr_app_admin_claim_decide('pgac1', '00000000-0000-4000-8000-0000000023a9', 'approve', 'partial', null) ->> 'code', 'NOT_PENDING', '두 번 승인 — NOT_PENDING');

-- 대행 승인 — 회수 없는 재발송(파손 교환)
select is((select jsonb_build_array(j ->> 'next', j -> 'refund_now', j -> 'pickup_now') from (select public.myr_app_admin_claim_decide('pgac2', '00000000-0000-4000-8000-0000000023a9', 'approve', 'reship', null) j) s),
          '["reship", false, false]'::jsonb, '대행 승인(재발송) — 회수 · 환불 없음');
select is(pg_temp.ph('pgac2'), 'reship', '승인 뒤 — 재발송');

-- 대행 승인 — 이벗 아닌 줄의 반품 → 이벗을 부르지 않고 운영이 직접 회수(승인 뒤 회수 상태 manual · 회수 확인 필요)
select is((select jsonb_build_array(j ->> 'next', j -> 'refund_now', j -> 'pickup_now') from (select public.myr_app_admin_claim_decide('pgac12', '00000000-0000-4000-8000-0000000023a9', 'approve', 'partial', null) j) s),
          '["manual", false, false]'::jsonb, '대행 승인(직접 회수) — 이벗 회수 신청 없음');
select is((select jsonb_build_array(public.myr_claim_pickup_state(r, i), public.myr_admin_claim_phase(r, i)) from public.myr_refund_requests r join public.myr_order_items i on i.id = r.order_item_id where r.code = 'pgac12'),
          '["manual", "collect"]'::jsonb, '승인 뒤 — 승인 응답 next 와 같은 회수 상태(직접 회수 · 회수 확인 필요)');

-- 대행 반려
select is((select jsonb_build_array(j -> 'ok', j -> 'next', j -> 'pickup_now', j -> 'request' ->> 'status') from (select public.myr_app_admin_claim_decide('pgac11', '00000000-0000-4000-8000-0000000023a9', 'reject', null, '사진이 흐려요') j) s),
          '[true, null, false, "rejected"]'::jsonb, '대행 반려');
select is((select a.detail from public.myr_admin_actions a join public.myr_refund_requests r on r.id = a.target_id where r.code = 'pgac11' and a.action = 'reject'), '{}'::jsonb, '반려 기록 — 처리 방법 없음');

-- 크리에이터 승인 — 같은 본문 · 처리한 쪽 seller · 한도도 같다 · 남의 요청은 NOT_FOUND
select is(public.myr_app_claim_decide('pgac3', '00000000-0000-4000-8000-0000000023a9', 'approve', 'refund', null) ->> 'code', 'NOT_FOUND', '크리에이터 — 남의 요청 NOT_FOUND');
select is(public.myr_app_claim_decide('pgac3', '00000000-0000-4000-8000-0000000023a8', 'approve', 'refund', repeat('다', 301)) ->> 'code', 'BAD_MESSAGE', '크리에이터 — 301자 BAD_MESSAGE');
select is((select jsonb_build_array(j ->> 'next', j -> 'refund_now', j -> 'pickup_now', j -> 'request' ->> 'decided_role', j -> 'request' ->> 'step') from (select public.myr_app_claim_decide('pgac3', '00000000-0000-4000-8000-0000000023a8', 'approve', 'refund', null) j) s),
          jsonb_build_array('refund', true, false, 'seller', 'refund'), '크리에이터 승인(파손 환불) — 바로 환불할 차례(승인 뒤 단계와 같다) · 처리한 쪽 seller');

-- 회수 완료 — 거부 코드 · 직접 회수 · 운송장 나옴
select is(public.myr_app_admin_claim_collected('pgac5', '00000000-0000-4000-8000-0000000023a9'), '{"ok": false, "code": "PICKUP_FAILED"}'::jsonb, '회수 신청 실패 — PICKUP_FAILED');
select is(public.myr_app_admin_claim_collected('pgac6', '00000000-0000-4000-8000-0000000023a9'), '{"ok": false, "code": "NO_TRACKING"}'::jsonb, '회수 운송장 전 — NO_TRACKING');
select is(public.myr_app_admin_claim_collected('pgac1', '00000000-0000-4000-8000-0000000023a9'), '{"ok": false, "code": "NO_TRACKING"}'::jsonb, '회수 접수 전 — NO_TRACKING');
select is(public.myr_app_admin_claim_collected('pgac8', '00000000-0000-4000-8000-0000000023a9') ->> 'code', 'NOT_READY', '회수 없는 요청 — NOT_READY');
select is((select jsonb_build_array(j -> 'ok', j -> 'refund_now') from (select public.myr_app_admin_claim_collected('pgac4', '00000000-0000-4000-8000-0000000023a9') j) s),
          '[true, true]'::jsonb, '직접 회수(manual) — 회수 완료 → 환불할 차례');
select is((select jsonb_build_array(j -> 'pickup' -> 'state', j -> 'pickup' ->> 'route') from (select public.myr_app_admin_claim('pgac4') -> 'request' j) s),
          '[null, "manual"]'::jsonb, '회수가 끝나면 회수 상태는 비지만 회수 방법은 남는다(물류 칸 · 타임라인)');
select is((select jsonb_build_array(j -> 'ok', j -> 'refund_now', j -> 'request' ->> 'step') from (select public.myr_app_admin_claim_collected('pgac7', '00000000-0000-4000-8000-0000000023a9') j) s),
          '[true, false, "reship"]'::jsonb, '운송장 나옴 — 회수 완료 → 재발송');
select is((select count(*)::int from public.myr_admin_actions a join public.myr_refund_requests r on r.id = a.target_id where r.code in ('pgac4', 'pgac7') and a.action = 'collected'), 2, '운영 기록 — 회수 완료');
select is(public.myr_app_admin_claim_collected('pgac7', '00000000-0000-4000-8000-0000000023a9') ->> 'already', 'true', '회수 완료 다시 — already');

-- 환불 실패 — 3번째부터 환불 실패 · 크론 제외 · 운영 기록은 운영자일 때만
select is(public.myr_app_claim_refund_fail('pgac404', 'x'), '{"ok": false, "code": "NOT_FOUND"}'::jsonb, '환불 실패 — 없는 요청 NOT_FOUND');
select is(public.myr_app_claim_refund_fail('pgac7', 'x') ->> 'code', 'NOT_READY', '환불 실패 — 환불할 차례가 아니면 NOT_READY');
select is(public.myr_app_claim_refund_fail('pgac8', '토스 환불 실패(PROVIDER_ERROR)'), '{"ok": true, "count": 1, "failed": false}'::jsonb, '환불 실패 1번 — 아직 실패 아님(크론이 다시)');
select ok(public.myr_app_claims_refund_due(interval '-1 minute', 1000) @> '[{"code": "pgac8"}]', '1번 실패 — 크론이 다시 잡는다');
select is(public.myr_app_claim_refund_fail('pgac8', '  ') ->> 'count', '2', '환불 실패 2번');
select is(public.myr_app_claim_refund_fail('pgac8', '토스 환불 실패(NOT_ENOUGH_BALANCE)', '00000000-0000-4000-8000-0000000023a9'), '{"ok": true, "count": 3, "failed": true}'::jsonb, '환불 실패 3번 — 환불 실패');
select ok(not public.myr_app_claims_refund_due(interval '-1 minute', 1000) @> '[{"code": "pgac8"}]', '3번 실패 — 크론은 더 잡지 않는다');
select is(pg_temp.ph('pgac8'), 'refund_failed', '상태 — 환불 실패');
select is((select jsonb_build_array(j -> 'failed', j -> 'count', j ->> 'reason') from (select public.myr_app_admin_claim('pgac8') -> 'row' -> 'refund_fail' j) s),
          '[true, 3, "토스 환불 실패(NOT_ENOUGH_BALANCE)"]'::jsonb, '목록 줄 — 환불 실패 · 횟수 · 마지막 이유');
select ok((public.myr_app_admin_cs_counts() ->> 'refund_failed')::int >= 1, '숫자 — 환불 실패');
select is((select jsonb_agg(a.action order by a.id) from public.myr_admin_actions a join public.myr_refund_requests r on r.id = a.target_id where r.code = 'pgac8'), '["refund_fail"]'::jsonb, '운영 기록 — 운영자가 부른 실패만');
select is(public.myr_app_claim_refunded('pgac8', 30000, '00000000-0000-4000-8000-0000000023a9'), '{"ok": true, "already": false, "status": "done"}'::jsonb, '[환불 다시] 성공 — 완료');
select is((select array[refund_fail_count::text, coalesce(refund_fail_reason, 'null'), coalesce(refund_failed_at::text, 'null')] from public.myr_refund_requests where code = 'pgac8'),
          array['0', 'null', 'null'], '환불되면 실패 횟수 · 이유가 풀린다');
select is((select a.detail from public.myr_admin_actions a join public.myr_refund_requests r on r.id = a.target_id where r.code = 'pgac8' and a.action = 'refund'), '{"amount": 30000}'::jsonb, '운영 기록 — 환불 금액');

-- 이벗 회수 신청 결과 — 운영 콘솔이 신청했으면(대행 승인 직후 · [회수 다시 신청]) 운영 기록 · 크론(운영자 없음)은 기록하지 않는다
select public.myr_app_claim_pickup_begin('pgac5', 1);
select is(public.myr_app_claim_pickup_record('{pgac5}', false, null, '이벗 서버 오류(HTTP 500)') ->> 'count', '1', '크론 — 실패 기록');
select is((select count(*)::int from public.myr_admin_actions a join public.myr_refund_requests r on r.id = a.target_id where r.code = 'pgac5'), 0, '크론이 기록한 회수 결과는 운영 기록이 없다');
select public.myr_app_claim_pickup_begin('pgac5', 1);
select public.myr_app_claim_pickup_record('{pgac5}', false, null, '  주소 오류 ', '00000000-0000-4000-8000-0000000023a9');
select public.myr_app_claim_pickup_begin('pgac5', 1);
select public.myr_app_claim_pickup_record('{pgac5}', true, ' RPX1 ', null, '00000000-0000-4000-8000-0000000023a9');
select is((select jsonb_agg(jsonb_build_array(a.action, a.detail, a.actor) order by a.id) from public.myr_admin_actions a join public.myr_refund_requests r on r.id = a.target_id where r.code = 'pgac5'),
          '[["pickup_fail", {"reason": "주소 오류"}, "admin:00000000-0000-4000-8000-0000000023a9"], ["pickup", {"code": "RPX1"}, "admin:00000000-0000-4000-8000-0000000023a9"]]'::jsonb,
          '[회수 다시 신청] — 실패(이유) · 접수(접수 코드) 운영 기록 · 처리한 운영자');
select is(pg_temp.ph('pgac5'), 'pickup', '다시 신청이 접수되면 회수 접수 단계로');

-- 운송장 없이 [회수 완료](2026-12-29 결정) — 회수 신청 실패 · 운송장 대기에서 운영이 실물을 확인하고 넘긴다 · 신청 중이면 BUSY · 회수 확인 필요(탭)는 그대로
create or replace function pg_temp.cm(c text) returns text language sql as $$
  select public.myr_claim_collect_mode(r, i, now()) from public.myr_refund_requests r join public.myr_order_items i on i.id = r.order_item_id where r.code = c $$;
select is(jsonb_build_array(pg_temp.cm('pgac1'), pg_temp.cm('pgac5'), pg_temp.cm('pgac6'), pg_temp.cm('pgac8')),
          '[null, "no_tracking", "no_tracking", null]'::jsonb, '회수 완료 방법 — 승인 전 · 회수 접수(운송장 전) · 운송장 대기 · 회수 없는 환불');
select is(public.myr_app_admin_claim('pgac6') ->> 'collect_mode', 'no_tracking', '상세 — 회수 완료 방법(버튼과 같은 함수)');
select is('collect' = any (pg_temp.tabs('pgac6')), false, '운송장 없이 넘길 수 있어도 회수 확인 필요 탭에는 안 든다(운송장이 나온 것만)');
select is(public.myr_app_admin_claim_collected('pgac6', '00000000-0000-4000-8000-0000000023a9', false), '{"ok": false, "code": "NO_TRACKING"}'::jsonb, '운송장 대기 — 확인 없이는 NO_TRACKING');
select is((select public.myr_app_admin_claim_collected('pgac6', '00000000-0000-4000-8000-0000000023a9', true) - 'request'), '{"ok": true, "already": false, "refund_now": true}'::jsonb,
          '운송장 대기 — 운송장 없이 회수 완료 · 반품이면 바로 환불할 차례');
select is((select a.detail from public.myr_admin_actions a join public.myr_refund_requests r on r.id = a.target_id where r.code = 'pgac6' and a.action = 'collected'), '{"no_tracking": true}'::jsonb,
          '운영 기록 — 운송장 없이');
select is(jsonb_build_array(pg_temp.ph('pgac6'), pg_temp.cm('pgac6')), '["refund", null]'::jsonb, '회수 완료 뒤 — 환불 단계 · 회수 완료 방법 없음');
select is(public.myr_app_admin_claim_collected('pgac6', '00000000-0000-4000-8000-0000000023a9', true) ->> 'already', 'true', '두 번 누르면 already');
-- 회수 후 재발송(교환) — 이벗 회수 신청이 계속 실패해도 빠져나간다
insert into public.myr_order_items (id, order_id, product_id, seller_id, product_name, option_name, qty, unit_price, ship_status, ebut_registered_at, courier, tracking_no, shipped_at, delivered_at)
values ('00000000-0000-4000-8000-000000002313', '00000000-0000-4000-8000-0000000023b1', '00000000-0000-4000-8000-0000000023f1', '00000000-0000-4000-8000-0000000023e1',
        '교환 젤리', '', 1, 30000, 'DELIVERED', now() - interval '5 days', 'CJ대한통운', '555500005513', now() - interval '4 days', now() - interval '3 days');
insert into public.myr_refund_requests (code, order_id, order_item_id, seller_id, product_id, kind, qty, reason, status, resolution, decided_at, decided_role,
                                        needs_collect, needs_refund, needs_reship, pickup_failed_at, pickup_fail_reason)
values ('pgac13', '00000000-0000-4000-8000-0000000023b1', '00000000-0000-4000-8000-000000002313', '00000000-0000-4000-8000-0000000023e1', '00000000-0000-4000-8000-0000000023f1',
        'exchange', 1, '오배송', 'progress', 'reship_collect', now() - interval '1 day', 'seller', true, false, true, now() - interval '3 hours', '이벗 서버 오류(HTTP 500)');
select is(jsonb_build_array(pg_temp.ph('pgac13'), pg_temp.cm('pgac13')), '["pickup_failed", "no_tracking"]'::jsonb, '교환 회수 신청 실패 — 운송장 없이 넘길 수 있다');
select is(public.myr_app_admin_claim_collected('pgac13', '00000000-0000-4000-8000-0000000023a9'), '{"ok": false, "code": "PICKUP_FAILED"}'::jsonb, '회수 신청 실패 — 확인 없이는 PICKUP_FAILED');
-- 다시 신청 중(10분 잠금)이면 운송장 없이도 막는다 — 이벗이 받은 뒤 결과를 기록할 수 없게 되지 않게
select public.myr_app_claim_pickup_begin('pgac13', 1);
select is(jsonb_build_array(pg_temp.cm('pgac13'), public.myr_app_admin_claim('pgac13') -> 'collect_mode'), '[null, null]'::jsonb, '신청 중 — 회수 완료 방법 없음');
select is(public.myr_app_admin_claim_collected('pgac13', '00000000-0000-4000-8000-0000000023a9', true), '{"ok": false, "code": "BUSY"}'::jsonb, '신청 중 — BUSY');
select is((select public.myr_claim_pickup_busy(r, now() + interval '11 minutes') from public.myr_refund_requests r where code = 'pgac13'), false, '10분이 지나면 신청 중이 풀린다');
select public.myr_app_claim_pickup_record('{pgac13}', false, null, '이벗 서버 오류(HTTP 500)');
select is((select public.myr_app_admin_claim_collected('pgac13', '00000000-0000-4000-8000-0000000023a9', true) - 'request'), '{"ok": true, "already": false, "refund_now": false}'::jsonb,
          '교환 — 운송장 없이 회수 완료 · 환불 없음');
select is(pg_temp.ph('pgac13'), 'reship', '회수 완료 뒤 — 교환 발송 단계');

select * from finish();
rollback;
