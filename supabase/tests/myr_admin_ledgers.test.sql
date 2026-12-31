-- pgTAP — 0146 운영 콘솔 제조금액 원장 읽기: 권한 · 원장 화면 대상 · 탭 상태 · 차수 상태 · 보류된 정산 · 상계 이력 · 목록(탭 숫자 · 검색 · 정렬) · 상세 · 홈/메뉴 숫자 · 다음 정산
--         · 다시 정의한 함수(상품 콘솔 show_ledger · 상품 상세 원장 요약 · 원장 대기 보류 목록 · 크리에이터 정산 탭 원장 카드 paid_off)는 결과가 같다.
-- 2034년 회차를 쓴다(로컬 DB 의 실제 회차 · 다른 테스트와 겹치지 않게). 트랜잭션 안에서 돌고 롤백된다.
begin;
select plan(54);

-- 권한 — RPC 는 service_role 만 · 판정 함수는 anon · authenticated 없음
select function_privs_are('public', 'myr_app_admin_ledgers', '{text,text,timestamptz}'::text[], 'anon', '{}'::text[], 'anon 은 ledgers 불가');
select function_privs_are('public', 'myr_app_admin_ledgers', '{text,text,timestamptz}'::text[], 'authenticated', '{}'::text[], 'authenticated 도 ledgers 불가');
select function_privs_are('public', 'myr_app_admin_ledgers', '{text,text,timestamptz}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 ledgers 가능');
select function_privs_are('public', 'myr_app_admin_ledger', '{uuid,timestamptz}'::text[], 'anon', '{}'::text[], 'anon 은 ledger 불가');
select function_privs_are('public', 'myr_app_admin_ledger', '{uuid,timestamptz}'::text[], 'authenticated', '{}'::text[], 'authenticated 도 ledger 불가');
select function_privs_are('public', 'myr_app_admin_ledger', '{uuid,timestamptz}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 ledger 가능');
select function_privs_are('public', 'myr_app_admin_ledger_counts', '{}'::text[], 'anon', '{}'::text[], 'anon 은 ledger_counts 불가');
select function_privs_are('public', 'myr_app_admin_ledger_counts', '{}'::text[], 'authenticated', '{}'::text[], 'authenticated 도 ledger_counts 불가');
select function_privs_are('public', 'myr_app_admin_ledger_counts', '{}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 ledger_counts 가능');
select function_privs_are('public', 'myr_admin_ledger_summary', '{uuid}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 ledger_summary 불가');
select function_privs_are('public', 'myr_settlement_held_of', '{uuid}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 held_of 불가');
select function_privs_are('public', 'myr_mfg_offsets', '{uuid}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 mfg_offsets 불가');
-- 다시 만든(drop → create) 다음 회차 함수 — 권한이 기본값으로 돌아가지 않았다
select function_privs_are('public', 'myr_settlement_next', '{timestamptz}'::text[], 'anon', '{}'::text[], 'anon 은 settlement_next 불가');
select function_privs_are('public', 'myr_settlement_next', '{timestamptz}'::text[], 'authenticated', '{}'::text[], 'authenticated 도 settlement_next 불가');

-- 픽스처를 넣기 전 숫자(로컬 개발 데이터가 있어도 차이만 본다)
create temp table _before as select public.myr_app_admin_ledgers('all') -> 'tabs' as tabs, public.myr_app_admin_ledger_counts() as counts;

-- 픽스처: A 판매 중 · 상환 중(1차 무효 · 2차 15만 · 3월 상계 10만 · 4월 상계 0) · B 일시중지 · 다 갚음(보증금 환급) · C 판매 중 · 원장 없음 + 보류 줄 둘
--         D 판매 종료 · 원장 있음(보증금 입금 전) · E 판매 종료 · 원장 없음(대상 아님) · F 심사 대기(대상 아님) · G 판매 중 · 삭제됨 · H 판매 중 · 무효 차수뿐(원장 없음)
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values ('00000000-0000-4000-8000-0000000027f1', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'pgtap-ledger@myr.test', '', now(), '{"provider":"email","providers":["email"]}', '{}', now(), now());
insert into public.sellers (id, name, handle, platform, active, user_id) values ('00000000-0000-4000-8000-0000000027e1', '원장 민지', '@pgtap.ledger', 'instagram', true, '00000000-0000-4000-8000-0000000027f1');
insert into public.myr_products (id, code, seller_id, category, name, price, stock, status, icon, deleted_at)
values ('00000000-0000-4000-8000-0000000027a1', 'pgtap-led-a', '00000000-0000-4000-8000-0000000027e1', 'diet', '원장 젤리 A', 10000, 100, 'listed',  'grape', null),
       ('00000000-0000-4000-8000-0000000027a2', 'pgtap-led-b', '00000000-0000-4000-8000-0000000027e1', 'diet', '원장 젤리 B', 10000, 100, 'paused',  'grape', null),
       ('00000000-0000-4000-8000-0000000027a3', 'pgtap-led-c', '00000000-0000-4000-8000-0000000027e1', 'diet', '원장 젤리 C', 10000, 100, 'listed',  'grape', null),
       ('00000000-0000-4000-8000-0000000027a4', 'pgtap-led-d', '00000000-0000-4000-8000-0000000027e1', 'diet', '원장 젤리 D', 10000, 100, 'ended',   'grape', null),
       ('00000000-0000-4000-8000-0000000027a5', 'pgtap-led-e', '00000000-0000-4000-8000-0000000027e1', 'diet', '원장 젤리 E', 10000, 100, 'ended',   'grape', null),
       ('00000000-0000-4000-8000-0000000027a6', 'pgtap-led-f', '00000000-0000-4000-8000-0000000027e1', 'diet', '원장 젤리 F', 10000, 100, 'pending', 'grape', null),
       ('00000000-0000-4000-8000-0000000027a7', 'pgtap-led-g', '00000000-0000-4000-8000-0000000027e1', 'diet', '원장 젤리 G', 10000, 100, 'listed',  'grape', now()),
       ('00000000-0000-4000-8000-0000000027a8', 'pgtap-led-h', '00000000-0000-4000-8000-0000000027e1', 'diet', '원장 젤리 H', 10000, 100, 'listed',  'grape', null);
insert into public.myr_settlement_runs (id, month, cutoff_at, created_by)
values ('00000000-0000-4000-8000-0000000027b1', '2034-03-01', '2034-04-01 13:00+09', 'pgtap'),
       ('00000000-0000-4000-8000-0000000027b2', '2034-04-01', '2034-05-01 13:00+09', 'pgtap');
insert into public.myr_settlement_rows (id, run_id, product_id, seller_id, pct, sales, refund_adj, carry_in, base, carry_out, settle, status, mfg_before, offset_amount, mfg_after, deposit_refund, payout, confirmed_at, confirmed_by)
values ('00000000-0000-4000-8000-0000000027c1', '00000000-0000-4000-8000-0000000027b1', '00000000-0000-4000-8000-0000000027a1', '00000000-0000-4000-8000-0000000027e1', 60, 200000, 0, 0, 200000, 0, 120000, 'confirmed', 150000, 100000, 50000, 0, 20000, now(), 'pgtap'),
       ('00000000-0000-4000-8000-0000000027c2', '00000000-0000-4000-8000-0000000027b2', '00000000-0000-4000-8000-0000000027a1', '00000000-0000-4000-8000-0000000027e1', 60, 0,      0, 0, 0,      0, 0,      'confirmed', 50000,  0,      50000, 0, 0,     now(), 'pgtap'),
       ('00000000-0000-4000-8000-0000000027c3', '00000000-0000-4000-8000-0000000027b1', '00000000-0000-4000-8000-0000000027a2', '00000000-0000-4000-8000-0000000027e1', 60, 200000, 0, 0, 200000, 0, 120000, 'confirmed', 100000, 100000, 0,     25000, 45000, now(), 'pgtap'),
       ('00000000-0000-4000-8000-0000000027c4', '00000000-0000-4000-8000-0000000027b1', '00000000-0000-4000-8000-0000000027a3', '00000000-0000-4000-8000-0000000027e1', 60, 50000,  0, 0, 50000,  0, 30000,  'held', null, null, null, null, null, null, null),
       ('00000000-0000-4000-8000-0000000027c5', '00000000-0000-4000-8000-0000000027b2', '00000000-0000-4000-8000-0000000027a3', '00000000-0000-4000-8000-0000000027e1', 60, 20000,  0, 0, 20000,  0, 12000,  'held', null, null, null, null, null, null, null);
insert into public.myr_mfg_batches (product_id, seller_id, seq, amount, deposit_amount, deposit_paid_at, deposit_refund_row_id, note, created_by, created_at, voided_at, voided_by, void_reason)
values ('00000000-0000-4000-8000-0000000027a1', '00000000-0000-4000-8000-0000000027e1', 1, 200000, 50000, now(), null, '잘못 넣음', 'pgtap', '2034-02-10 10:00+09', now(), 'pgtap', '금액 오입력'),
       ('00000000-0000-4000-8000-0000000027a1', '00000000-0000-4000-8000-0000000027e1', 2, 150000, 37500, now(), null, '초도 2,000포', 'pgtap', '2034-02-11 10:00+09', null, null, null),
       ('00000000-0000-4000-8000-0000000027a2', '00000000-0000-4000-8000-0000000027e1', 1, 100000, 25000, now(), '00000000-0000-4000-8000-0000000027c3', null, 'pgtap', '2034-02-12 10:00+09', null, null, null),
       ('00000000-0000-4000-8000-0000000027a4', '00000000-0000-4000-8000-0000000027e1', 1, 80000,  20000, null,  null, null, 'pgtap', '2034-02-13 10:00+09', null, null, null),
       ('00000000-0000-4000-8000-0000000027a8', '00000000-0000-4000-8000-0000000027e1', 1, 60000,  15000, now(), null, null, 'pgtap', '2034-02-14 10:00+09', now(), 'pgtap', '무효');

create function pg_temp.prod(p_code text) returns public.myr_products language sql as $$ select p from public.myr_products p where p.code = p_code $$;
create function pg_temp.codes(p_tab text, p_q text) returns jsonb language sql as $$
  select coalesce(jsonb_agg(e ->> 'code'), '[]'::jsonb) from jsonb_array_elements(public.myr_app_admin_ledgers(p_tab, p_q) -> 'rows') e $$;
create function pg_temp.row_of(p_code text) returns jsonb language sql as $$
  select e from jsonb_array_elements(public.myr_app_admin_ledgers('all', '@pgtap.ledger') -> 'rows') e where e ->> 'code' = p_code $$;

-- 판정 — 원장 화면 대상 · 탭 상태 · 상환 상태
select is((select jsonb_object_agg(right(p.code, 1), public.myr_product_ledger_shown(p)) from public.myr_products p where p.code like 'pgtap-led-%'),
          '{"a": true, "b": true, "c": true, "d": true, "e": false, "f": false, "g": true, "h": true}'::jsonb, '대상 — 판매 중 · 일시중지 · 원장 있는 판매 종료(판매 종료 E · 심사 대기 F 는 아님)');
select is((select jsonb_object_agg(right(p.code, 1), public.myr_admin_ledger_state(p)) from public.myr_products p where p.code like 'pgtap-led-%'),
          '{"a": "repay", "b": "done", "c": "none", "d": "repay", "e": null, "f": null, "g": "none", "h": "none"}'::jsonb, '탭 상태 — 상환 중 · 상환 완료 · 제조금액 없음 · 대상 아님 null');
select is(public.myr_mfg_repay_state('00000000-0000-4000-8000-0000000027a8'), 'none', '무효 차수뿐이면 원장 없음');
-- 다시 정의한 크리에이터 정산 탭(0116) — 원장 카드 paid_off 는 같은 함수 · 예전 식과 같은 결과("다 갚음" 판정의 주인 하나)
select is((select jsonb_object_agg(right(e #>> '{product,code}', 1), e -> 'paid_off') from jsonb_array_elements(public.myr_app_seller_settlements_of_user('00000000-0000-4000-8000-0000000027f1') -> 'ledgers') e),
          '{"a": false, "b": true, "c": false, "d": false}'::jsonb, '크리에이터 원장 카드 paid_off — 다 갚은 B 만 true(원장 없는 C 는 false)');
select is((select jsonb_object_agg(e #>> '{product,code}', e -> 'paid_off') from jsonb_array_elements(public.myr_app_seller_settlements_of_user('00000000-0000-4000-8000-0000000027f1') -> 'ledgers') e),
          (select jsonb_object_agg(e #>> '{product,code}', public.myr_mfg_has_ledger((e #>> '{product,id}')::uuid) and public.myr_mfg_paid_off(public.myr_mfg_remaining((e #>> '{product,id}')::uuid)))
             from jsonb_array_elements(public.myr_app_seller_settlements_of_user('00000000-0000-4000-8000-0000000027f1') -> 'ledgers') e),
          '크리에이터 원장 카드 paid_off — 0116 식과 같은 결과');
-- 다시 정의한 상품 콘솔 — show_ledger 는 같은 함수 · 예전 식과 같은 결과
select is((select jsonb_object_agg(right(p.code, 1), public.myr_admin_product_console(p, null::public.myr_product_revisions) -> 'show_ledger') from public.myr_products p where p.code like 'pgtap-led-%'),
          (select jsonb_object_agg(right(p.code, 1), public.myr_product_status_approved(p.status) or (p.status = 'ended' and public.myr_mfg_has_ledger(p.id))) from public.myr_products p where p.code like 'pgtap-led-%'),
          '상품 콘솔 show_ledger — 0130 식과 같은 결과');

-- 목록 — 거부 · 탭 숫자(검색과 관계없이 전체) · 정렬 · 검색
select is(public.myr_app_admin_ledgers('nope') ->> 'code', 'BAD_TAB', '없는 탭 BAD_TAB');
select is((select jsonb_object_agg(k, (public.myr_app_admin_ledgers('all') -> 'tabs' ->> k)::int - (b.tabs ->> k)::int) from _before b, unnest(array['repay','done','none','all']) k),
          '{"repay": 2, "done": 1, "none": 2, "all": 5}'::jsonb, '탭 숫자 — 상환 중 2(A · D) · 상환 완료 1(B) · 제조금액 없음 2(C · H) · 전체 5(삭제 · 대상 아님 제외)');
select is(public.myr_app_admin_ledgers('none', '아무것도 안 걸리는 말') -> 'tabs', public.myr_app_admin_ledgers('all') -> 'tabs', '탭 숫자는 검색 · 탭과 관계없이 전체');
select is(pg_temp.codes('all', '@pgtap.ledger'), '["pgtap-led-c", "pgtap-led-h", "pgtap-led-d", "pgtap-led-a", "pgtap-led-b"]'::jsonb,
          '정렬 — 제조금액 없음 → 상환 중(남은 금액 큰 순) → 상환 완료 · 크리에이터 핸들 검색');
select is(pg_temp.codes('none', '원장 민지'), '["pgtap-led-c", "pgtap-led-h"]'::jsonb, '제조금액 없음 탭 · 크리에이터 이름 검색');
select is(pg_temp.codes('repay', '원장 젤리 A'), '["pgtap-led-a"]'::jsonb, '상환 중 탭 · 상품 이름 검색');
select is(pg_temp.codes('done', '  원장 젤리  '), '["pgtap-led-b"]'::jsonb, '검색어 앞뒤 공백 무시');
select is(pg_temp.codes('all', '아무것도 안 걸리는 말'), '[]'::jsonb, '안 걸리면 빈 목록');

-- 줄 — 원장 요약 · 보류된 정산
select is(pg_temp.row_of('pgtap-led-a') -> 'ledger',
          '{"total": 150000, "offset": 100000, "remaining": 50000, "pct": 66, "paid_off": false, "deposit": {"total": 37500, "held": 37500, "refunded": 0, "state": "held"}}'::jsonb,
          'A — 무효 차수 빼고 합 15만 · 상계 10만 · 남은 5만 · 66% · 보증금 보관 중');
select is(pg_temp.row_of('pgtap-led-a') -> 'ledger', public.myr_app_admin_product('00000000-0000-4000-8000-0000000027a1') -> 'ledger', '상품 상세 원장 칸과 같은 값(같은 함수)');
select is(jsonb_build_array(pg_temp.row_of('pgtap-led-b') -> 'ledger' -> 'paid_off', pg_temp.row_of('pgtap-led-b') -> 'ledger' -> 'remaining', pg_temp.row_of('pgtap-led-b') -> 'ledger' #> '{deposit,state}'),
          '[true, 0, "refunded"]'::jsonb, 'B — 다 갚음 · 남은 0 · 보증금 환급 완료');
select is(jsonb_build_array(pg_temp.row_of('pgtap-led-c') -> 'ledger', pg_temp.row_of('pgtap-led-c') -> 'held'),
          '[null, {"months": ["2034-03", "2034-04"], "settle": 42000}]'::jsonb, 'C — 원장 없음 · 보류된 정산 3월 · 4월 4.2만');
select is(pg_temp.row_of('pgtap-led-h') -> 'held', 'null'::jsonb, 'H — 보류된 정산 없음 null');
select is(pg_temp.row_of('pgtap-led-a') -> 'seller', '{"id": "00000000-0000-4000-8000-0000000027e1", "name": "원장 민지", "handle": "@pgtap.ledger"}'::jsonb, '줄의 크리에이터');
-- 다시 정의한 원장 대기 보류 목록 — 같은 모양(상품마다 정산월 · 정산금 합)
select is((select jsonb_object_agg(e #>> '{product,code}', jsonb_build_array(e -> 'months', e -> 'settle')) from jsonb_array_elements(public.myr_mfg_pending() -> 'held') e where e #>> '{product,code}' like 'pgtap-led-%'),
          '{"pgtap-led-c": [["2034-03", "2034-04"], 42000]}'::jsonb, 'myr_mfg_pending 보류 목록 — C 만 · 0129 와 같은 모양');

-- 상세 — 거부 · 차수 상태 · 상계 이력 · 보증금 비율
select is(public.myr_app_admin_ledger('00000000-0000-4000-8000-0000000027ff') ->> 'code', 'NOT_FOUND', '없는 상품 NOT_FOUND');
select is(public.myr_app_admin_ledger('00000000-0000-4000-8000-0000000027a7') ->> 'code', 'NOT_FOUND', '삭제된 상품 NOT_FOUND');
select is((select jsonb_agg(jsonb_build_array(b -> 'seq', b ->> 'state', b -> 'amount', b -> 'deposit_amount', b ->> 'note') order by (b ->> 'seq')::int)
             from jsonb_array_elements(public.myr_app_admin_ledger('00000000-0000-4000-8000-0000000027a1') -> 'batches') b),
          '[[1, "void", 200000, 50000, "잘못 넣음"], [2, "held", 150000, 37500, "초도 2,000포"]]'::jsonb, 'A 차수 — 1차 무효 · 2차 보관 중');
select is(public.myr_app_admin_ledger('00000000-0000-4000-8000-0000000027a1') -> 'offsets', '[{"month": "2034-03", "offset": 100000, "after": 50000}]'::jsonb, 'A 상계 이력 — 상계가 있는 회차만(4월 0원은 빠진다)');
select is(public.myr_app_admin_ledger('00000000-0000-4000-8000-0000000027a2') #>> '{batches,0,state}', 'refunded', 'B 차수 — 환급 완료');
select is(public.myr_app_admin_ledger('00000000-0000-4000-8000-0000000027a4') #>> '{batches,0,state}', 'unpaid', 'D 차수 — 보증금 입금 전');
select is(public.myr_app_admin_ledger('00000000-0000-4000-8000-0000000027a3') -> 'offsets', '[]'::jsonb, 'C 상계 이력 없음(보류 줄은 상계가 아니다)');
select is((public.myr_app_admin_ledger('00000000-0000-4000-8000-0000000027a1') ->> 'deposit_pct')::int, public.myr_deposit_pct(), '보증금 비율은 운영 설정 함수 값');
select is(public.myr_app_admin_ledger('00000000-0000-4000-8000-0000000027a1') -> 'row', pg_temp.row_of('pgtap-led-a'), '상세의 줄 = 목록의 줄');
select is(jsonb_build_array(public.myr_app_admin_ledger('00000000-0000-4000-8000-0000000027a5') -> 'ok', public.myr_app_admin_ledger('00000000-0000-4000-8000-0000000027a5') #> '{row,state}', public.myr_app_admin_ledger('00000000-0000-4000-8000-0000000027a5') #> '{row,ledger}'),
          '[true, null, null]'::jsonb, '대상 아닌 상품(판매 종료 · 원장 없음) — 줄은 주되 state · ledger 없음');

-- 홈 칩 · 메뉴 배지 = 제조금액 없음 탭 건수
select is((public.myr_app_admin_ledger_counts() ->> 'none')::int - (select (b.counts ->> 'none')::int from _before b), 2, '제조금액 미입력 +2(C · H)');
select is(public.myr_app_admin_ledger_counts() -> 'none', public.myr_app_admin_ledgers('all') -> 'tabs' -> 'none', '배지 숫자 = 제조금액 없음 탭 숫자');

-- 다음 정산 — 마지막 회차 4월 다음(5월분) · 6월 1일 오후 1시 · 남은 날 수(한국 날짜 차이)
select is(public.myr_admin_settle_next('2034-05-20 10:00+09') - 'at', '{"month": "2034-05", "days": 12}'::jsonb, '5월 20일 — 5월분 · D-12');
select is((public.myr_admin_settle_next('2034-05-20 10:00+09') ->> 'at')::timestamptz, '2034-06-01 13:00+09'::timestamptz, '정산 시각 6월 1일 오후 1시');
select is((public.myr_admin_settle_next('2034-05-20 10:00+09') ->> 'at')::timestamptz, public.myr_settlement_settle_at('2034-05-01', '2034-05-20 10:00+09'), '정산 시각 함수 값 그대로');
-- 다음 회차 하나가 정산월 · 정산 시각을 갖는다 — 크리에이터 정산 미리보기와 운영 콘솔이 같은 값(정산일 전 · 정산 시각 1시간 뒤 따라잡는 중)
select is((select jsonb_agg(jsonb_build_array(public.myr_admin_settle_next(t.now) ->> 'month', (public.myr_admin_settle_next(t.now) ->> 'at')::timestamptz) order by t.now)
             from (values ('2034-05-20 10:00+09'::timestamptz), ('2034-06-01 14:30+09')) t(now)),
          (select jsonb_agg(jsonb_build_array(public.myr_settlement_preview('00000000-0000-4000-8000-0000000027e1', t.now) ->> 'month', (public.myr_settlement_preview('00000000-0000-4000-8000-0000000027e1', t.now) ->> 'settle_at')::timestamptz) order by t.now)
             from (values ('2034-05-20 10:00+09'::timestamptz), ('2034-06-01 14:30+09')) t(now)),
          '운영 콘솔 다음 정산 = 크리에이터 정산 미리보기(정산월 · 정산 시각)');
select is((select jsonb_agg(n.settle_at = public.myr_settlement_settle_at(n.month, t.now) order by t.now) from (values ('2034-05-20 10:00+09'::timestamptz), ('2034-06-01 14:30+09')) t(now), public.myr_settlement_next(t.now) n),
          '[true, true]'::jsonb, 'myr_settlement_next 의 settle_at — 그 정산월의 정산 시각(따라잡는 중이면 다음 크론 시각)');
select is(public.myr_admin_settle_next('2034-06-01 09:00+09') - 'at', '{"month": "2034-05", "days": 0}'::jsonb, '정산일 아침 — 남은 날 0');
select is(public.myr_app_admin_ledgers('all', null, '2034-05-20 10:00+09') -> 'next', public.myr_admin_settle_next('2034-05-20 10:00+09'), '목록 응답의 next');

select * from finish();
rollback;
