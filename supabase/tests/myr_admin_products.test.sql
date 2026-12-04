-- pgTAP — 0129 운영 콘솔 상품 읽기: 권한 · 거부 코드 · 탭 · 탭 숫자 · 줄 종류 · 정렬 · 상세(본문 · 열린 수정본 · 지난 수정 · 원장) · 홈 숫자 · 새 판정 함수
--   로컬 DB 에 다른 상품이 있어도 맞게 — 탭 숫자 · 홈 숫자는 픽스처를 넣기 전 값과의 차이로 본다
begin;
select plan(68);

-- 권한 — service_role 만
select function_privs_are('public', 'myr_app_admin_products', '{text,timestamptz}'::text[], 'anon', '{}'::text[], 'anon 은 admin_products 불가');
select function_privs_are('public', 'myr_app_admin_products', '{text,timestamptz}'::text[], 'authenticated', '{}'::text[], 'authenticated 도 admin_products 불가');
select function_privs_are('public', 'myr_app_admin_products', '{text,timestamptz}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 admin_products 가능');
select function_privs_are('public', 'myr_app_admin_product', '{uuid,timestamptz}'::text[], 'anon', '{}'::text[], 'anon 은 admin_product 불가');
select function_privs_are('public', 'myr_app_admin_product', '{uuid,timestamptz}'::text[], 'authenticated', '{}'::text[], 'authenticated 도 admin_product 불가');
select function_privs_are('public', 'myr_app_admin_product', '{uuid,timestamptz}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 admin_product 가능');
select function_privs_are('public', 'myr_app_admin_product_counts', '{timestamptz}'::text[], 'anon', '{}'::text[], 'anon 은 admin_product_counts 불가');
select function_privs_are('public', 'myr_app_admin_product_counts', '{timestamptz}'::text[], 'authenticated', '{}'::text[], 'authenticated 도 admin_product_counts 불가');
select function_privs_are('public', 'myr_app_admin_product_counts', '{timestamptz}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 admin_product_counts 가능');

-- 거부 코드
select is(public.myr_app_admin_products('nope'), '{"ok": false, "code": "BAD_TAB"}'::jsonb, '모르는 탭은 BAD_TAB');
select is(public.myr_app_admin_product('00000000-0000-4000-8000-0000000000ff'), '{"ok": false, "code": "NOT_FOUND"}'::jsonb, '없는 상품은 NOT_FOUND');

-- 새 판정 함수
select is(public.myr_days_since('2026-12-01 23:30+09', '2026-12-02 00:10+09'), 1, '날 수는 한국 날짜 차이(40분이어도 날이 바뀌면 1)');
select is(public.myr_days_since('2026-12-01 09:00+09', '2026-12-01 23:00+09'), 0, '같은 날은 0');
select is(public.myr_days_since(null, now()), null, '시각이 없으면 null');
select is(public.myr_review_day('2026-12-01 23:30+09', '2026-12-01 23:50+09'), 1, '심사 N일차 — 제출한 날이 1일차');
select is(public.myr_review_day('2026-12-01 23:30+09', '2026-12-02 00:10+09'), 2, '심사 N일차 — 한국 날짜가 바뀌면 2일차');

-- 픽스처 전 숫자
create temp table _before as
  select public.myr_app_admin_product_counts('2026-12-10 12:00+09') as c,
         (public.myr_app_admin_products('review', '2026-12-10 12:00+09') -> 'tabs') as t;

insert into public.sellers (id, name, handle, platform, active)
values ('00000000-0000-4000-8000-000000000e01', '운영 테스트', '@pgtap.adm', 'instagram', true);
insert into public.myr_products (id, code, seller_id, category, name, price, options, stock, sold_qty, status, ebut_goods_code, submitted_at, reviewed_at, updated_at, deleted_at)
values ('00000000-0000-4000-8000-000000000f01', 'pgtap-adm-new-old', '00000000-0000-4000-8000-000000000e01', 'diet', '오래 기다린 신규', 30000, '[]', 0, 0, 'pending', null, '2026-12-01 10:00+09', null, '2026-12-01 10:00+09', null),
       ('00000000-0000-4000-8000-000000000f02', 'pgtap-adm-new',     '00000000-0000-4000-8000-000000000e01', 'diet', '신규', 30000, '[]', 0, 0, 'pending', null, '2026-12-08 10:00+09', null, '2026-12-08 10:00+09', null),
       ('00000000-0000-4000-8000-000000000f03', 'pgtap-adm-rev',     '00000000-0000-4000-8000-000000000e01', 'diet', '수정 심사', 32000, '[]', 100, 10, 'listed', 'EB-1', '2026-11-01 10:00+09', '2026-11-02 10:00+09', '2026-11-02 10:00+09', null),
       ('00000000-0000-4000-8000-000000000f04', 'pgtap-adm-live',    '00000000-0000-4000-8000-000000000e01', 'diet', '판매 중', 20000, '[]', 5, 5, 'listed', null, '2026-11-01 10:00+09', '2026-11-03 10:00+09', '2026-11-03 10:00+09', null),
       ('00000000-0000-4000-8000-000000000f05', 'pgtap-adm-paused',  '00000000-0000-4000-8000-000000000e01', 'diet', '일시중지', 20000, '[]', 5, 0, 'paused', null, '2026-11-01 10:00+09', '2026-11-09 10:00+09', '2026-11-09 10:00+09', null),
       ('00000000-0000-4000-8000-000000000f07', 'pgtap-adm-ended',   '00000000-0000-4000-8000-000000000e01', 'diet', '종료', 20000, '[]', 5, 5, 'ended', null, '2026-10-01 10:00+09', '2026-11-20 10:00+09', '2026-11-20 10:00+09', null),
       ('00000000-0000-4000-8000-000000000f08', 'pgtap-adm-draft',   '00000000-0000-4000-8000-000000000e01', 'diet', '임시저장', 0, '[]', 0, 0, 'draft', null, '2026-12-09 10:00+09', null, '2026-12-09 10:00+09', null),
       ('00000000-0000-4000-8000-000000000f09', 'pgtap-adm-deleted', '00000000-0000-4000-8000-000000000e01', 'diet', '삭제', 20000, '[]', 5, 0, 'pending', null, '2026-11-01 10:00+09', null, '2026-11-01 10:00+09', now());
insert into public.myr_products (id, code, seller_id, category, name, price, options, stock, sold_qty, status, reject_reason, submitted_at, reviewed_at, updated_at)
values ('00000000-0000-4000-8000-000000000f06', 'pgtap-adm-rejected', '00000000-0000-4000-8000-000000000e01', 'diet', '반려', 20000, '[]', 0, 0, 'rejected', '성분 표기 보완', '2026-11-01 10:00+09', '2026-11-05 10:00+09', '2026-11-05 10:00+09');
-- 판매 중 상품의 수정본 — 지난 반려 1개 + 지금 심사 중 1개
insert into public.myr_product_revisions (product_id, seller_id, fields, status, reject_reason, submitted_at, reviewed_at, created_at)
values ('00000000-0000-4000-8000-000000000f03', '00000000-0000-4000-8000-000000000e01', '{"name":"옛 수정"}', 'rejected', '문구 보완', '2026-11-20 10:00+09', '2026-11-21 10:00+09', '2026-11-20 10:00+09'),
       ('00000000-0000-4000-8000-000000000f03', '00000000-0000-4000-8000-000000000e01', '{"name":"새 이름"}', 'pending', null, '2026-12-07 10:00+09', null, '2026-12-07 10:00+09');
-- 판매 중 상품의 진행 중 공구
insert into public.myr_groupbuys (code, product_id, seller_id, discount_pct, starts_at, ends_at)
values ('pgtapadm1', '00000000-0000-4000-8000-000000000f04', '00000000-0000-4000-8000-000000000e01', 15, '2026-12-01 00:00+09', '2026-12-31 00:00+09'),
       ('pgtapadm2', '00000000-0000-4000-8000-000000000f05', '00000000-0000-4000-8000-000000000e01', 20, '2026-12-01 00:00+09', '2026-12-31 00:00+09');

-- 0139: 이벗 상품코드(EB-1)가 있는 상품은 이벗 재고 − 아직 안 나간 수량 — 이벗 재고 90 을 넣어 둔다
insert into public.myr_ebut_stock (code, qty) values ('EB-1', 90);
create temp table _l as select public.myr_app_admin_products('live', '2026-12-10 12:00+09') as r;
create temp table _r as select public.myr_app_admin_products('review', '2026-12-10 12:00+09') as r;
create temp table _e as select public.myr_app_admin_products('ended', '2026-12-10 12:00+09') as r;
create function pg_temp.row_of(res jsonb, code text) returns jsonb language sql as $$ select e from jsonb_array_elements(res -> 'rows') e where e ->> 'code' = code $$;
create function pg_temp.codes(res jsonb) returns jsonb language sql as $$
  select coalesce(jsonb_agg(e ->> 'code' order by n), '[]'::jsonb) from jsonb_array_elements(res -> 'rows') with ordinality x(e, n) where e ->> 'code' like 'pgtap-adm-%' $$;

-- 탭 · 정렬
select is(pg_temp.codes((select r from _r)), '["pgtap-adm-new-old", "pgtap-adm-rev", "pgtap-adm-new", "pgtap-adm-rejected"]'::jsonb,
          '심사 탭 — 기다리는 것 먼저 · 오래 기다린 순(신규 · 수정 같이) · 반려는 아래 · 판매 중 · 임시저장 · 삭제 없음');
select is(pg_temp.codes((select r from _l)), '["pgtap-adm-live", "pgtap-adm-rev", "pgtap-adm-paused"]'::jsonb,
          '판매 중 탭 — 승인된 상품(수정 심사 중 포함) · 최근 처리순 · 일시중지는 아래');
select is(pg_temp.codes((select r from _e)), '["pgtap-adm-ended"]'::jsonb, '판매 종료 탭');

-- 탭 숫자 — 심사는 기다리는 것만(반려 제외) · 판매 중은 판매 중만(일시중지 제외)
select is(((select r from _r) -> 'tabs' ->> 'review')::int - ((select t from _before) ->> 'review')::int, 3, '심사 숫자 +3(신규 2 · 수정 1 · 반려 제외)');
select is(((select r from _r) -> 'tabs' ->> 'live')::int - ((select t from _before) ->> 'live')::int, 2, '판매 중 숫자 +2(일시중지 제외)');
select is(((select r from _r) -> 'tabs' ->> 'ended')::int - ((select t from _before) ->> 'ended')::int, 1, '판매 종료 숫자 +1');
select is((select r -> 'tabs' from _l), (select r -> 'tabs' from _r), '탭 숫자는 어느 탭을 열어도 같다');

-- 줄 종류 · 기다린 날
select is(pg_temp.row_of((select r from _r), 'pgtap-adm-new-old') -> 'console' ->> 'kind', 'new', '심사 요청 = 신규 심사');
select is((pg_temp.row_of((select r from _r), 'pgtap-adm-new-old') -> 'console' ->> 'wait_days')::int, 9, '신규 심사 기다린 날 = 제출일부터(12/1 → 12/10)');
select is(pg_temp.row_of((select r from _r), 'pgtap-adm-rev') -> 'console' ->> 'kind', 'rev', '판매 중 + 심사 중 수정본 = 수정 심사');
select is((pg_temp.row_of((select r from _r), 'pgtap-adm-rev') -> 'console' ->> 'wait_days')::int, 3, '수정 심사 기다린 날 = 수정본 제출일부터');
select is(pg_temp.row_of((select r from _r), 'pgtap-adm-rev') -> 'revision' ->> 'status', 'pending', '줄에 열린 수정본 요약');
select is(pg_temp.row_of((select r from _r), 'pgtap-adm-rejected') -> 'console' ->> 'kind', 'etc', '반려는 기다리는 줄이 아니다');
select is(pg_temp.row_of((select r from _r), 'pgtap-adm-rev') -> 'console' -> 'tabs' ->> 0, 'live', '기본 탭(tabs 첫 칸) — 수정 심사 중인 판매 상품은 판매 중');
select is(pg_temp.row_of((select r from _r), 'pgtap-adm-new') -> 'console' -> 'tabs' ->> 0, 'review', '기본 탭 — 심사 요청은 심사');
select is(pg_temp.row_of((select r from _e), 'pgtap-adm-ended') -> 'console' -> 'tabs' ->> 0, 'ended', '기본 탭 — 판매 종료');
select is((pg_temp.row_of((select r from _e), 'pgtap-adm-ended') -> 'console' ->> 'was_approved')::boolean, true, '판매 종료도 승인된 적 있는 상품(이벗 줄 읽기 전용)');
select is((pg_temp.row_of((select r from _r), 'pgtap-adm-new') -> 'console' ->> 'was_approved')::boolean, false, '심사 요청 상품은 승인된 적 없음');

-- 판매 중 줄 — 버튼 · 재고 · 공구 · 재고 잠금
select is(pg_temp.row_of((select r from _l), 'pgtap-adm-live') -> 'console' -> 'can', '{"end": true, "pause": true, "stock": true, "resume": false, "review": false}'::jsonb, '판매 중 버튼 — 일시중지 · 재고 · 종료');
select is(pg_temp.row_of((select r from _l), 'pgtap-adm-paused') -> 'console' -> 'can', '{"end": true, "pause": false, "stock": true, "resume": true, "review": false}'::jsonb, '일시중지 버튼 — 다시 판매 · 재고 · 종료');
select is((pg_temp.row_of((select r from _l), 'pgtap-adm-live') ->> 'sold_out')::boolean, true, '입고 5 · 판매 5 → 품절(myr_product_sold_out)');
select is((pg_temp.row_of((select r from _l), 'pgtap-adm-live') ->> 'groupbuy_pct')::int, 15, '진행 중 공구 할인율');
select is(pg_temp.row_of((select r from _l), 'pgtap-adm-paused') -> 'groupbuy_pct', 'null'::jsonb, '일시중지 상품은 진행 중 공구가 있어도 할인율을 보내지 않는다');
select is((pg_temp.row_of((select r from _l), 'pgtap-adm-live') -> 'console' ->> 'sold_out_live')::boolean, true, '판매 중 + 품절 → 품절 표시');
select is((pg_temp.row_of((select r from _l), 'pgtap-adm-rev') -> 'console' ->> 'sold_out_live')::boolean, false, '판매 중이지만 재고 남음 → 품절 아님');
select is((pg_temp.row_of((select r from _r), 'pgtap-adm-new') -> 'console' ->> 'sold_out_live')::boolean, false, '심사 중(재고 0)은 품절로 표시하지 않는다');
select is((pg_temp.row_of((select r from _l), 'pgtap-adm-rev') ->> 'stock_left')::int, 90, '남은 재고 — 이벗 코드가 있으면 이벗 재고 − 안 나간 수량(myr_product_left · 0139)');
select is((pg_temp.row_of((select r from _l), 'pgtap-adm-rev') -> 'console' ->> 'stock_locked')::boolean, true, '이벗 상품코드가 있으면 재고 수정 잠금');
select is((pg_temp.row_of((select r from _l), 'pgtap-adm-rev') -> 'console' ->> 'rev_open')::boolean, true, '판매 중 상품의 수정 심사 중 표시');
select is(pg_temp.row_of((select r from _r), 'pgtap-adm-new') -> 'stock_left', 'null'::jsonb, '심사 전 상품은 남은 재고 null(표의 0 은 아직 안 넣음 · myr_product_was_approved)');

-- 이벗 상품코드 — 앞뒤 공백 제거 · 비면 null(myr_product_ebut_code 하나를 행 · 재고 잠금이 같이 쓴다)
update public.myr_products set ebut_goods_code = '  EB-1  ' where id = '00000000-0000-4000-8000-000000000f03';
update public.myr_products set ebut_goods_code = '   ' where id = '00000000-0000-4000-8000-000000000f04';
select is((select public.myr_product_ebut_code(p) from public.myr_products p where p.id = '00000000-0000-4000-8000-000000000f03'), 'EB-1', '이벗 상품코드 — 앞뒤 공백 제거');
select is((select public.myr_product_ebut_code(p) from public.myr_products p where p.id = '00000000-0000-4000-8000-000000000f04'), null, '이벗 상품코드 — 공백만 있으면 null');
select is(public.myr_app_admin_product('00000000-0000-4000-8000-000000000f04') -> 'row' -> 'console' ->> 'stock_locked', 'false', '공백만 있는 이벗 코드는 재고 잠금 아님');
select is(public.myr_app_admin_product('00000000-0000-4000-8000-000000000f03') -> 'row' ->> 'ebut_goods_code', 'EB-1', '상품 행의 이벗 코드도 같은 함수 값');

-- 크리에이터 콘솔 — 같은 판정 함수(myr_product_sold_out_live · myr_review_day)를 응답으로
create temp table _s as select public.myr_app_seller_products('00000000-0000-4000-8000-000000000e01') as r;
create function pg_temp.srow(code text) returns jsonb language sql as $$ select e from jsonb_array_elements((select r from _s)) e where e ->> 'code' = code $$;
select is((pg_temp.srow('pgtap-adm-live') -> 'console' ->> 'sold_out_live')::boolean, true, '크리에이터 콘솔 — 판매 중 + 품절은 품절 표시');
select is((pg_temp.srow('pgtap-adm-paused') -> 'console' ->> 'sold_out_live')::boolean, false, '크리에이터 콘솔 — 일시중지는 품절로 표시하지 않는다');
select is(pg_temp.srow('pgtap-adm-live') -> 'console' -> 'sold_out_live', pg_temp.row_of((select r from _l), 'pgtap-adm-live') -> 'console' -> 'sold_out_live', '품절 표시 — 크리에이터 콘솔 = 운영 콘솔');
select is((pg_temp.srow('pgtap-adm-new') ->> 'review_day')::int, public.myr_review_day('2026-12-08 10:00+09'), '심사 중 상품 — 심사 N일차(myr_review_day)');
select is(pg_temp.srow('pgtap-adm-live') -> 'review_day', 'null'::jsonb, '심사 중이 아닌 상품은 심사 N일차 없음');
select is((pg_temp.srow('pgtap-adm-rev') -> 'revision' ->> 'review_day')::int, public.myr_review_day('2026-12-07 10:00+09'), '심사 중 수정본 — 수정 심사 N일차');

-- 상세
select is((public.myr_app_admin_product('00000000-0000-4000-8000-000000000f03', '2026-12-10 12:00+09') -> 'revision' -> 'fields' ->> 'name'), '새 이름', '상세 — 열린 수정본 본문(fields)');
select is(jsonb_array_length(public.myr_app_admin_product('00000000-0000-4000-8000-000000000f03') -> 'revisions'), 1, '상세 — 지난 수정 심사는 열린 수정본을 뺀 것');
select is(public.myr_app_admin_product('00000000-0000-4000-8000-000000000f03') -> 'revisions' -> 0 ->> 'reject_reason', '문구 보완', '지난 수정 심사 반려 사유');
select is(public.myr_app_admin_product('00000000-0000-4000-8000-000000000f03') -> 'product' ->> 'name', '수정 심사', '상세 본문은 지금 샵 내용(myr_seller_product_json)');
select is(public.myr_app_admin_product('00000000-0000-4000-8000-000000000f04') -> 'ledger', 'null'::jsonb, '원장이 없으면 ledger null');
select is((public.myr_app_admin_product('00000000-0000-4000-8000-000000000f04') -> 'row' -> 'console' ->> 'was_approved')::boolean, true, '판매 중 상품은 승인된 적 있는 상품(원장 필요 · 이벗 줄)');
select is(public.myr_app_admin_product('00000000-0000-4000-8000-000000000f09'), '{"ok": false, "code": "NOT_FOUND"}'::jsonb, '삭제한 상품은 NOT_FOUND');
select is((public.myr_mfg_add('00000000-0000-4000-8000-000000000f04', 600000, '초도', 'pgtap') ->> 'ok')::boolean, true, '원장 입력');
select is((public.myr_app_admin_product('00000000-0000-4000-8000-000000000f04') -> 'ledger') - 'deposit'::text, '{"pct": 0, "total": 600000, "offset": 0, "paid_off": false, "remaining": 600000}'::jsonb, '원장 요약 — 합 · 상계 · 남은 금액 · 비율');

-- 홈 숫자
select is((public.myr_app_admin_product_counts('2026-12-10 12:00+09') ->> 'new_review')::int - ((select c from _before) ->> 'new_review')::int, 2, '홈 신규 심사 +2');
select is((public.myr_app_admin_product_counts('2026-12-10 12:00+09') ->> 'rev_review')::int - ((select c from _before) ->> 'rev_review')::int, 1, '홈 수정 심사 +1');
select is((public.myr_app_admin_product_counts('2026-12-10 12:00+09') ->> 'live')::int - ((select c from _before) ->> 'live')::int, 2, '홈 판매 중 +2');

select * from finish();
rollback;
