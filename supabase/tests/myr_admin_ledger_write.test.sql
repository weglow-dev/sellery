-- pgTAP — 0147 운영 콘솔 제조금액 원장 쓰기: 권한 · 금액 · 메모 한도 · 다음 차수 · 버튼(can) · 입력 창 값(form) · [제조금액 입력] · [제조 차수 추가](보증금 보관 중 · 보류 확정)
--         · [정정](금액 → 잘못된 차수 무효 + 새 차수 · 메모만 · 바뀐 게 없음) · 거절 코드 전부 · 운영 처리 기록 · 상품 승인의 원장 1차 · 지운 함수.
-- 2040년 회차를 쓴다(로컬 DB 의 실제 회차 · 다른 테스트와 겹치지 않게). 트랜잭션 안에서 돌고 롤백된다.
begin;
select plan(101);

-- ---------- 권한 ----------
select function_privs_are('public', 'myr_app_admin_ledger_add', '{uuid,integer,text,uuid}'::text[], 'anon', '{}'::text[], 'anon 은 ledger_add 불가');
select function_privs_are('public', 'myr_app_admin_ledger_add', '{uuid,integer,text,uuid}'::text[], 'authenticated', '{}'::text[], 'authenticated 도 ledger_add 불가');
select function_privs_are('public', 'myr_app_admin_ledger_add', '{uuid,integer,text,uuid}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 ledger_add 가능');
select function_privs_are('public', 'myr_app_admin_ledger_fix', '{uuid,integer,integer,text,uuid}'::text[], 'anon', '{}'::text[], 'anon 은 ledger_fix 불가');
select function_privs_are('public', 'myr_app_admin_ledger_fix', '{uuid,integer,integer,text,uuid}'::text[], 'authenticated', '{}'::text[], 'authenticated 도 ledger_fix 불가');
select function_privs_are('public', 'myr_app_admin_ledger_fix', '{uuid,integer,integer,text,uuid}'::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 ledger_fix 가능');
select function_privs_are('public', 'myr_admin_mfg_add', '{uuid,integer,text,uuid}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 admin_mfg_add 불가');
select function_privs_are('public', 'myr_mfg_fix', '{uuid,integer,integer,text,text}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 mfg_fix 불가(다시 만든 뒤에도)');
select function_privs_are('public', 'myr_mfg_add', '{uuid,integer,text,text}'::text[], 'anon', '{}'::text[], 'anon 은 mfg_add 불가(다시 정의한 뒤에도)');
select function_privs_are('public', 'myr_admin_ledger_can', '{myr_products}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 ledger_can 불가');
select function_privs_are('public', 'myr_admin_ledger_writable', '{myr_products}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 ledger_writable 불가');
select function_privs_are('public', 'myr_admin_ledger_form', '{myr_products,timestamptz}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 ledger_form 불가');
select function_privs_are('public', 'myr_mfg_batch_fixable', '{myr_mfg_batches}'::text[], 'authenticated', '{}'::text[], 'authenticated 는 batch_fixable 불가');
select function_privs_are('public', 'myr_mfg_amount_ok', '{integer}'::text[], 'anon', '{}'::text[], 'anon 은 amount_ok 불가');
-- 스크립트 전용이던 읽기 함수 — 화면이 대신한다
select hasnt_function('public', 'myr_mfg_pending', 'myr_mfg_pending 을 지웠다');
select hasnt_function('public', 'myr_mfg_ledger', 'myr_mfg_ledger 를 지웠다');

-- ---------- 금액 · 메모 한도 ----------
select is(array[public.myr_mfg_amount_ok(9999), public.myr_mfg_amount_ok(10000), public.myr_mfg_amount_ok(500000000), public.myr_mfg_amount_ok(500000001), public.myr_mfg_amount_ok(null), public.myr_mfg_amount_ok(0)],
          array[false, true, true, false, false, false], '제조금액 — 1만 이상 5억 이하(비면 · 0 은 거절)');
select is(array[public.myr_mfg_note_ok(null), public.myr_mfg_note_ok(''), public.myr_mfg_note_ok(repeat('가', 40)), public.myr_mfg_note_ok('  ' || repeat('가', 40) || '  '), public.myr_mfg_note_ok(repeat('가', 41))],
          array[true, true, true, true, false], '메모 — 선택 · 앞뒤 공백 빼고 40자까지');

-- ---------- 픽스처 ----------
-- A 판매 중 · 원장 없음 · 보류 줄 둘(3만 · 1.2만) / B 판매 중 · 원장 없음 / C 심사 대기 / D 판매 중 · 삭제됨
-- R 일시중지 · 1차 10만(보증금 환급됨) / U 판매 중 · 1차 10만 · 이미 6만 상계
-- E 판매 종료 · 원장 없음 · 보류 줄 하나(1.8만) / F 판매 종료 · 원장 없음 · 보류 없음
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values ('00000000-0000-4000-8000-0000000040f1', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'pgtap-lw@myr.test', '', now(), '{"provider":"email","providers":["email"]}', '{}', now(), now()),
       ('00000000-0000-4000-8000-0000000040f2', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'pgtap-lw-op@myr.test', '', now(), '{"provider":"email","providers":["email"]}', '{}', now(), now());
insert into public.sellers (id, name, handle, platform, active, user_id) values ('00000000-0000-4000-8000-0000000040e1', '쓰기 민지', '@pgtap.lw', 'instagram', true, '00000000-0000-4000-8000-0000000040f1');
insert into public.myr_products (id, code, seller_id, category, name, price, stock, status, icon, deleted_at)
values ('00000000-0000-4000-8000-0000000040a1', 'pgtap-lw-a', '00000000-0000-4000-8000-0000000040e1', 'diet', '쓰기 젤리 A', 10000, 100, 'listed',  'grape', null),
       ('00000000-0000-4000-8000-0000000040a2', 'pgtap-lw-b', '00000000-0000-4000-8000-0000000040e1', 'diet', '쓰기 젤리 B', 10000, 100, 'listed',  'grape', null),
       ('00000000-0000-4000-8000-0000000040a3', 'pgtap-lw-c', '00000000-0000-4000-8000-0000000040e1', 'diet', '쓰기 젤리 C', 10000, 100, 'pending', 'grape', null),
       ('00000000-0000-4000-8000-0000000040a4', 'pgtap-lw-d', '00000000-0000-4000-8000-0000000040e1', 'diet', '쓰기 젤리 D', 10000, 100, 'listed',  'grape', now()),
       ('00000000-0000-4000-8000-0000000040a5', 'pgtap-lw-r', '00000000-0000-4000-8000-0000000040e1', 'diet', '쓰기 젤리 R', 10000, 100, 'paused',  'grape', null),
       ('00000000-0000-4000-8000-0000000040a6', 'pgtap-lw-u', '00000000-0000-4000-8000-0000000040e1', 'diet', '쓰기 젤리 U', 10000, 100, 'listed',  'grape', null),
       ('00000000-0000-4000-8000-0000000040a7', 'pgtap-lw-e', '00000000-0000-4000-8000-0000000040e1', 'diet', '쓰기 젤리 E', 10000, 100, 'ended',   'grape', null),
       ('00000000-0000-4000-8000-0000000040a8', 'pgtap-lw-f', '00000000-0000-4000-8000-0000000040e1', 'diet', '쓰기 젤리 F', 10000, 100, 'ended',   'grape', null);
insert into public.myr_settlement_runs (id, month, cutoff_at, created_by)
values ('00000000-0000-4000-8000-0000000040b1', '2040-03-01', '2040-04-01 13:00+09', 'pgtap'),
       ('00000000-0000-4000-8000-0000000040b2', '2040-04-01', '2040-05-01 13:00+09', 'pgtap');
insert into public.myr_settlement_rows (id, run_id, product_id, seller_id, pct, sales, refund_adj, carry_in, base, carry_out, settle, status, mfg_before, offset_amount, mfg_after, deposit_refund, payout, confirmed_at, confirmed_by)
values ('00000000-0000-4000-8000-0000000040c1', '00000000-0000-4000-8000-0000000040b1', '00000000-0000-4000-8000-0000000040a1', '00000000-0000-4000-8000-0000000040e1', 60, 50000,  0, 0, 50000,  0, 30000,  'held', null, null, null, null, null, null, null),
       ('00000000-0000-4000-8000-0000000040c2', '00000000-0000-4000-8000-0000000040b2', '00000000-0000-4000-8000-0000000040a1', '00000000-0000-4000-8000-0000000040e1', 60, 20000,  0, 0, 20000,  0, 12000,  'held', null, null, null, null, null, null, null),
       ('00000000-0000-4000-8000-0000000040c3', '00000000-0000-4000-8000-0000000040b1', '00000000-0000-4000-8000-0000000040a5', '00000000-0000-4000-8000-0000000040e1', 60, 200000, 0, 0, 200000, 0, 120000, 'confirmed', 100000, 100000, 0, 25000, 45000, now(), 'pgtap'),
       ('00000000-0000-4000-8000-0000000040c4', '00000000-0000-4000-8000-0000000040b1', '00000000-0000-4000-8000-0000000040a6', '00000000-0000-4000-8000-0000000040e1', 60, 100000, 0, 0, 100000, 0, 60000,  'confirmed', 100000, 60000, 40000, 0, 0, now(), 'pgtap'),
       ('00000000-0000-4000-8000-0000000040c5', '00000000-0000-4000-8000-0000000040b2', '00000000-0000-4000-8000-0000000040a7', '00000000-0000-4000-8000-0000000040e1', 60, 30000,  0, 0, 30000,  0, 18000,  'held', null, null, null, null, null, null, null);
insert into public.myr_mfg_batches (product_id, seller_id, seq, amount, deposit_amount, deposit_paid_at, deposit_refund_row_id, note, created_by)
values ('00000000-0000-4000-8000-0000000040a5', '00000000-0000-4000-8000-0000000040e1', 1, 100000, 25000, now(), '00000000-0000-4000-8000-0000000040c3', null, 'pgtap'),
       ('00000000-0000-4000-8000-0000000040a6', '00000000-0000-4000-8000-0000000040e1', 1, 100000, 25000, now(), null, '초도', 'pgtap');

create function pg_temp.prod(p_code text) returns public.myr_products language sql as $$ select p from public.myr_products p where p.code = p_code $$;
create function pg_temp.add(p_code text, p_amount integer, p_note text) returns jsonb language sql as $$
  select public.myr_app_admin_ledger_add((pg_temp.prod(p_code)).id, p_amount, p_note, '00000000-0000-4000-8000-0000000040f2') $$;
create function pg_temp.fix(p_code text, p_seq integer, p_amount integer, p_note text) returns jsonb language sql as $$
  select public.myr_app_admin_ledger_fix((pg_temp.prod(p_code)).id, p_seq, p_amount, p_note, '00000000-0000-4000-8000-0000000040f2') $$;
create function pg_temp.logs(p_code text) returns jsonb language sql as $$
  select coalesce(jsonb_agg(jsonb_build_object('action', a.action, 'actor', a.actor) || a.detail order by a.created_at, a.id), '[]'::jsonb)
    from public.myr_admin_actions a where a.target_kind = 'product' and a.target_id = (pg_temp.prod(p_code)).id $$;
create function pg_temp.batches(p_code text) returns jsonb language sql as $$
  select coalesce(jsonb_agg(jsonb_build_array(b.seq, b.amount, b.deposit_amount, b.deposit_paid_at is not null, b.note, b.voided_at is not null, b.void_reason) order by b.seq), '[]'::jsonb)
    from public.myr_mfg_batches b where b.product_id = (pg_temp.prod(p_code)).id $$;

-- ---------- 버튼 · 입력 창 값 ----------
select is((select jsonb_object_agg(right(p.code, 1), public.myr_admin_ledger_writable(p)) from public.myr_products p where p.code like 'pgtap-lw-%'),
          '{"a": true, "b": true, "c": false, "d": false, "r": true, "u": true, "e": true, "f": false}'::jsonb,
          '원장을 쓸 수 있는 상품 — 판매 중 · 일시중지 · 보류된 정산이 있는 판매 종료 ○ / 심사 대기 · 삭제 · 원장도 보류도 없는 판매 종료 ×');
select is((select bool_and((public.myr_admin_ledger_can(p) ->> 'add')::boolean = public.myr_admin_ledger_writable(p)) from public.myr_products p where p.code like 'pgtap-lw-%'), true,
          '[제조금액 입력] · [제조 차수 추가] 버튼 = 쓰기 RPC 의 대상 검사와 같은 함수');
select is(public.myr_admin_ledger_can(pg_temp.prod('pgtap-lw-a')), '{"add": true, "fix": false}'::jsonb, 'A 원장 없음 — 입력 ○ · 정정 ×(차수 없음)');
select is(public.myr_admin_ledger_can(pg_temp.prod('pgtap-lw-c')), '{"add": false, "fix": false}'::jsonb, 'C 심사 대기 — 둘 다 ×');
select is(public.myr_admin_ledger_can(pg_temp.prod('pgtap-lw-d')), '{"add": false, "fix": false}'::jsonb, 'D 삭제된 상품 — 둘 다 ×');
select is(public.myr_admin_ledger_can(pg_temp.prod('pgtap-lw-r')), '{"add": true, "fix": false}'::jsonb, 'R 보증금 환급된 차수뿐 — 차수 추가 ○ · 정정 ×');
select is(public.myr_admin_ledger_can(pg_temp.prod('pgtap-lw-u')), '{"add": true, "fix": true}'::jsonb, 'U 살아 있는 차수 — 둘 다 ○');
select is(public.myr_admin_ledger_form(pg_temp.prod('pgtap-lw-a'), '2040-05-10 10:00+09') - 'next',
          '{"seq": 1, "first": true, "held": {"months": ["2040-03", "2040-04"], "settle": 42000}, "min": 10000, "max": 500000000, "note_max": 40, "deposit_pct": 25}'::jsonb,
          'A 입력 창 — 1차 · 원장 없음 · 보류된 정산 3월 · 4월 4.2만 · 한도 · 보증금 비율');
select is(public.myr_admin_ledger_form(pg_temp.prod('pgtap-lw-a'), '2040-05-10 10:00+09') -> 'next', public.myr_admin_settle_next('2040-05-10 10:00+09'), '입력 창의 다음 정산 = 원장 화면과 같은 함수');
select is(public.myr_admin_ledger_form(pg_temp.prod('pgtap-lw-u')) - 'next' - 'min' - 'max' - 'note_max' - 'deposit_pct', '{"seq": 2, "first": false, "held": null}'::jsonb, 'U 입력 창 — 2차 · 원장 있음 · 보류 없음');
select is((public.myr_app_admin_ledger((pg_temp.prod('pgtap-lw-u')).id) -> 'can'), '{"add": true, "fix": true}'::jsonb, '상세 응답 can = myr_admin_ledger_can');
select is((select jsonb_agg(b -> 'can_fix') from jsonb_array_elements(public.myr_app_admin_ledger((pg_temp.prod('pgtap-lw-r')).id) -> 'batches') b), '[false]'::jsonb, '상세 응답 차수 can_fix — 환급된 차수 ×');
select is(public.myr_app_admin_ledger((pg_temp.prod('pgtap-lw-u')).id) -> 'form', public.myr_admin_ledger_form(pg_temp.prod('pgtap-lw-u')), '상세 응답 form = myr_admin_ledger_form');

-- ---------- [제조금액 입력] 거절 ----------
select is(public.myr_app_admin_ledger_add('00000000-0000-4000-8000-00000000dead', 100000, null, null), '{"ok": false, "code": "NOT_FOUND"}'::jsonb, '없는 상품 NOT_FOUND');
select is(pg_temp.add('pgtap-lw-d', 100000, null), '{"ok": false, "code": "NOT_FOUND"}'::jsonb, '삭제된 상품 NOT_FOUND');
select is(pg_temp.add('pgtap-lw-c', 100000, null), '{"ok": false, "code": "WRONG_STATUS"}'::jsonb, '심사 대기 상품 WRONG_STATUS');
select is(pg_temp.add('pgtap-lw-b', 9999, null), '{"ok": false, "code": "BAD_AMOUNT", "min": 10000, "max": 500000000}'::jsonb, '1만 미만 BAD_AMOUNT · 한도를 알려 준다');
select is(pg_temp.add('pgtap-lw-b', null, null) ->> 'code', 'BAD_AMOUNT', '빈 금액 BAD_AMOUNT');
select is(pg_temp.add('pgtap-lw-b', 500000001, null) ->> 'code', 'BAD_AMOUNT', '5억 초과 BAD_AMOUNT');
select is(pg_temp.add('pgtap-lw-b', 100000, repeat('가', 41)), '{"ok": false, "code": "BAD_NOTE", "max": 40}'::jsonb, '메모 41자 BAD_NOTE · 한도를 알려 준다');
select is(pg_temp.batches('pgtap-lw-b'), '[]'::jsonb, '거절되면 차수가 생기지 않는다');
select is(pg_temp.logs('pgtap-lw-b'), '[]'::jsonb, '거절되면 처리 기록도 없다');

-- ---------- [제조금액 입력] — 원장 없음 → 1차 · 보증금 보관 중 ----------
select is(pg_temp.add('pgtap-lw-b', 400000, '  초도 2,000포  '),
          '{"ok": true, "code": "pgtap-lw-b", "first": true, "seq": 1, "amount": 400000, "deposit": 100000, "remaining": 400000, "held": null}'::jsonb,
          'B 1차 40만 — first · 보증금 10만 · 남은 40만 · 보류 없음');
select is(pg_temp.batches('pgtap-lw-b'), '[[1, 400000, 100000, true, "초도 2,000포", false, null]]'::jsonb, 'B 1차 — 보증금 보관 중(입금 확인 단계 없음) · 메모 앞뒤 공백 정리');
select is((select public.myr_mfg_batch_state(b) from public.myr_mfg_batches b where b.product_id = (pg_temp.prod('pgtap-lw-b')).id and b.seq = 1), 'held', 'B 1차 차수 상태 — 보관 중');
select is(pg_temp.logs('pgtap-lw-b'),
          '[{"action": "mfg_add", "actor": "admin:00000000-0000-4000-8000-0000000040f2", "seq": 1, "amount": 400000, "deposit": 100000, "note": "초도 2,000포", "first": true}]'::jsonb,
          '처리 기록 mfg_add — 운영자 · 차수 · 금액 · 보증금 · 메모 · first');

-- ---------- [제조 차수 추가] ----------
select is(pg_temp.add('pgtap-lw-b', 200000, null),
          '{"ok": true, "code": "pgtap-lw-b", "first": false, "seq": 2, "amount": 200000, "deposit": 50000, "remaining": 600000, "held": null}'::jsonb,
          'B 2차 20만 — first 아님 · 남은 60만');
select is(pg_temp.logs('pgtap-lw-b') -> 1, '{"action": "mfg_add", "actor": "admin:00000000-0000-4000-8000-0000000040f2", "seq": 2, "amount": 200000, "deposit": 50000, "first": false}'::jsonb,
          '처리 기록 mfg_add(차수 추가) — 메모 없음 · first false');

-- ---------- 보류 확정 — 제조금액 입력과 같은 트랜잭션 ----------
create temp table _a as select pg_temp.add('pgtap-lw-a', 10000, null) as v;
select is((select v - 'held' from _a), '{"ok": true, "code": "pgtap-lw-a", "first": true, "seq": 1, "amount": 10000, "deposit": 2500, "remaining": 0}'::jsonb, 'A 1차 1만 — 보류 줄에서 바로 상계해 남은 0');
select is((select (v #>> '{held,confirmed}')::int from _a), 2, 'A 보류 줄 2건 확정');
select is((select (v #>> '{held,payout}')::int from _a), (select sum(r.payout)::int from public.myr_settlement_rows r where r.product_id = (pg_temp.prod('pgtap-lw-a')).id), '응답의 지급액 = 확정된 줄의 지급액 합');
select is((select jsonb_agg(jsonb_build_array(r.status, r.offset_amount) order by r.id) from public.myr_settlement_rows r where r.product_id = (pg_temp.prod('pgtap-lw-a')).id),
          '[["confirmed", 10000], ["confirmed", 0]]'::jsonb, 'A 정산 줄 — 둘 다 확정 · 첫 줄에서 1만 상계');
select is(public.myr_settlement_held_of((pg_temp.prod('pgtap-lw-a')).id), null, 'A 보류된 정산이 없어졌다');
select is((pg_temp.logs('pgtap-lw-a') -> 0) - 'held_payout', '{"action": "mfg_add", "actor": "admin:00000000-0000-4000-8000-0000000040f2", "seq": 1, "amount": 10000, "deposit": 2500, "first": true, "held_confirmed": 2}'::jsonb,
          '처리 기록 mfg_add — 같이 확정한 보류 2건');

-- ---------- 판매 종료 + 원장 없음 + 보류된 정산 — 화면에서 풀 수 있다(스크립트 mfg-add · confirm-held 가 없어졌다) ----------
select is(array[public.myr_product_ledger_shown(pg_temp.prod('pgtap-lw-e')), public.myr_product_ledger_shown(pg_temp.prod('pgtap-lw-f'))], array[true, false],
          '원장 화면 대상 — 판매 종료 · 원장 없음이어도 보류된 정산이 있으면 ○(E) · 없으면 ×(F)');
select is(array[public.myr_admin_ledger_state(pg_temp.prod('pgtap-lw-e')), public.myr_admin_ledger_state(pg_temp.prod('pgtap-lw-f'))], array['none', null], 'E 탭 상태 — 제조금액 없음 · F 는 대상 아님');
select is(public.myr_admin_ledger_can(pg_temp.prod('pgtap-lw-e')), '{"add": true, "fix": false}'::jsonb, 'E — [제조금액 입력] ○');
select is((select jsonb_agg(jsonb_build_array(r ->> 'code', r ->> 'status', r -> 'held')) from jsonb_array_elements(public.myr_app_admin_ledgers('none', '쓰기 젤리 E') -> 'rows') r),
          '[["pgtap-lw-e", "ended", {"months": ["2040-04"], "settle": 18000}]]'::jsonb, 'E — 원장 목록 "제조금액 없음" 탭에 보류된 정산과 함께 나온다');
select is(jsonb_array_length(public.myr_app_admin_ledgers('all', '쓰기 젤리 F') -> 'rows'), 0, 'F — 목록에 나오지 않는다');
select is((public.myr_admin_product_console(pg_temp.prod('pgtap-lw-e'), null, now()) -> 'show_ledger'), 'true'::jsonb, 'E — 상품 관리 원장 칸([제조금액 입력])도 같이 보인다');
select is(pg_temp.add('pgtap-lw-f', 100000, null), '{"ok": false, "code": "WRONG_STATUS"}'::jsonb, 'F 판매 종료 · 원장 없음 · 보류 없음 — WRONG_STATUS');
create temp table _e as select pg_temp.add('pgtap-lw-e', 100000, null) as v;
select is((select v - 'held' from _e), '{"ok": true, "code": "pgtap-lw-e", "first": true, "seq": 1, "amount": 100000, "deposit": 25000, "remaining": 82000}'::jsonb, 'E 1차 10만 — 보류 줄 1.8만을 상계해 남은 8.2만');
select is((select v -> 'held' from _e), '{"confirmed": 1, "payout": 0}'::jsonb, 'E 보류 줄 1건 확정 · 전액 상계라 지급 0');
select is((select jsonb_agg(jsonb_build_array(r.status, r.offset_amount, r.payout)) from public.myr_settlement_rows r where r.product_id = (pg_temp.prod('pgtap-lw-e')).id), '[["confirmed", 18000, 0]]'::jsonb, 'E 정산 줄 — 확정 · 1.8만 상계');
select is(array[public.myr_product_ledger_shown(pg_temp.prod('pgtap-lw-e'))::text, public.myr_admin_ledger_state(pg_temp.prod('pgtap-lw-e'))], array['true', 'repay'], 'E 확정 뒤 — 원장 있는 판매 종료로 계속 보인다(상환 중)');
select is(public.myr_settlement_held_of((pg_temp.prod('pgtap-lw-e')).id), null, 'E 보류된 정산이 없어졌다');

-- ---------- [정정] 거절 ----------
select is(public.myr_app_admin_ledger_fix('00000000-0000-4000-8000-00000000dead', 1, 100000, null, null), '{"ok": false, "code": "NOT_FOUND"}'::jsonb, '없는 상품 NOT_FOUND');
select is(pg_temp.fix('pgtap-lw-c', 1, 100000, null), '{"ok": false, "code": "WRONG_STATUS"}'::jsonb, '심사 대기 상품 WRONG_STATUS');
select is(pg_temp.fix('pgtap-lw-b', 9, 100000, null), '{"ok": false, "code": "NOT_FOUND"}'::jsonb, '없는 차수 NOT_FOUND');
select is(pg_temp.fix('pgtap-lw-b', 2, 5000, null), '{"ok": false, "code": "BAD_AMOUNT", "min": 10000, "max": 500000000}'::jsonb, '1만 미만 BAD_AMOUNT · 한도');
select is(pg_temp.fix('pgtap-lw-b', 2, 300000, repeat('가', 41)), '{"ok": false, "code": "BAD_NOTE", "max": 40}'::jsonb, '메모 41자 BAD_NOTE');
select is(pg_temp.fix('pgtap-lw-r', 1, 200000, null), '{"ok": false, "code": "REFUNDED"}'::jsonb, '보증금을 환급한 차수 REFUNDED — 정정할 차수가 없어 [정정] 버튼은 잠겨 있어도 RPC 는 차수별 이유로 거절한다');
select is(pg_temp.fix('pgtap-lw-u', 1, 30000, '초도'), '{"ok": false, "code": "USED", "shortfall": 30000}'::jsonb, '이미 상계한 6만보다 작은 3만 — USED · 모자란 3만');
select is(pg_temp.fix('pgtap-lw-b', 2, 200000, null), '{"ok": false, "code": "SAME"}'::jsonb, '금액 · 메모가 그대로면 SAME');
select is(pg_temp.fix('pgtap-lw-b', 1, 400000, ' 초도 2,000포 '), '{"ok": false, "code": "SAME"}'::jsonb, '메모 앞뒤 공백만 다르면 SAME');
select is(jsonb_array_length(pg_temp.logs('pgtap-lw-b')), 2, '거절된 정정은 처리 기록을 남기지 않는다');

-- ---------- [정정] 금액 — 잘못된 차수는 무효 · 새 차수 ----------
select is(pg_temp.fix('pgtap-lw-b', 2, 250000, '재생산'),
          '{"ok": true, "code": "pgtap-lw-b", "kind": "amount", "from_seq": 2, "seq": 3, "before": 200000, "amount": 250000, "deposit": 62500, "deposit_diff": -12500, "remaining": 650000}'::jsonb,
          'B 2차 20만 → 3차 25만 — 보증금 6.25만 · 모자란 보증금 1.25만 · 남은 65만');
select is(pg_temp.batches('pgtap-lw-b'),
          '[[1, 400000, 100000, true, "초도 2,000포", false, null], [2, 200000, 50000, true, null, true, "3차로 정정"], [3, 250000, 62500, true, "재생산", false, null]]'::jsonb,
          '2차는 무효로 남고(3차로 정정) · 3차는 보증금 보관 중 그대로 · 메모는 적은 그대로');
select is(pg_temp.logs('pgtap-lw-b') -> 2,
          '{"action": "mfg_fix", "actor": "admin:00000000-0000-4000-8000-0000000040f2", "from_seq": 2, "seq": 3, "before": 200000, "amount": 250000, "deposit_diff": -12500, "note": "재생산"}'::jsonb,
          '처리 기록 mfg_fix — 전 차수 · 새 차수 · 전후 금액 · 보증금 차액 · 메모');
select is(pg_temp.fix('pgtap-lw-b', 2, 300000, null), '{"ok": false, "code": "ALREADY_VOIDED"}'::jsonb, '무효가 된 차수 ALREADY_VOIDED');
select is((select jsonb_agg(b -> 'can_fix' order by (b ->> 'seq')::int) from jsonb_array_elements(public.myr_app_admin_ledger((pg_temp.prod('pgtap-lw-b')).id) -> 'batches') b), '[true, false, true]'::jsonb,
          '상세 응답 can_fix — 무효 차수만 ×');
select is(pg_temp.fix('pgtap-lw-u', 1, 60000, null) - 'code', '{"ok": true, "kind": "amount", "from_seq": 1, "seq": 2, "before": 100000, "amount": 60000, "deposit": 15000, "deposit_diff": 10000, "remaining": 0}'::jsonb,
          'U 10만 → 6만(이미 상계한 6만과 같음) — 더 받은 보증금 1만 · 남은 0 · 메모를 비우면 새 차수 메모 없음');

-- ---------- [정정] 메모만 ----------
select is(pg_temp.fix('pgtap-lw-b', 1, 400000, '초도 3,000포'), '{"ok": true, "code": "pgtap-lw-b", "kind": "note", "seq": 1}'::jsonb, 'B 1차 메모만 — kind note');
select is(pg_temp.batches('pgtap-lw-b') -> 0, '[1, 400000, 100000, true, "초도 3,000포", false, null]'::jsonb, '1차 — 메모만 바뀌고 금액 · 보증금 · 무효 여부 그대로');
select is(jsonb_array_length(pg_temp.batches('pgtap-lw-b')), 3, '메모만 고치면 새 차수가 생기지 않는다');
select is(pg_temp.logs('pgtap-lw-b') -> 3, '{"action": "mfg_note", "actor": "admin:00000000-0000-4000-8000-0000000040f2", "seq": 1, "note": "초도 3,000포"}'::jsonb, '처리 기록 mfg_note');
select is(pg_temp.fix('pgtap-lw-b', 1, 400000, '   ') ->> 'kind', 'note', '메모를 비우는 것도 메모 수정');
select is((pg_temp.batches('pgtap-lw-b') -> 0) -> 4, 'null'::jsonb, '비운 메모는 null');
select is(pg_temp.fix('pgtap-lw-b', 1, 400000, null), '{"ok": false, "code": "SAME"}'::jsonb, '빈 메모 → 빈 메모는 SAME');
select is(public.myr_mfg_remaining((pg_temp.prod('pgtap-lw-b')).id), 650000, '메모 수정은 남은 제조금액을 바꾸지 않는다');

-- ---------- 상품 처리 이력(상품 관리 화면)에 원장 기록이 같이 나온다 ----------
select is((select jsonb_agg(e ->> 'action') from jsonb_array_elements(public.myr_admin_product_log(pg_temp.prod('pgtap-lw-b'))) e where e ->> 'action' like 'mfg%'),
          '["mfg_add", "mfg_add", "mfg_fix", "mfg_note", "mfg_note"]'::jsonb, '상품 처리 이력 — 원장 기록 5줄(오래된 것부터)');

-- ---------- 상품 승인 — 제조금액 범위도 원장 입력과 같은 검사(myr_admin_mfg_add) · 거절하면 아무것도 바꾸지 않는다 ----------
select is(public.myr_app_admin_review_product((pg_temp.prod('pgtap-lw-c')).id, 'approve', null, '00000000-0000-4000-8000-0000000040f2', null, 10, null, 500),
          '{"ok": false, "code": "BAD_AMOUNT", "min": 10000, "max": 500000000}'::jsonb, '승인 — 제조금액 ₩500 은 BAD_AMOUNT · 한도를 알려 준다');
select is(public.myr_app_admin_review_product((pg_temp.prod('pgtap-lw-c')).id, 'approve', null, '00000000-0000-4000-8000-0000000040f2', null, 10, null, 0) ->> 'code', 'BAD_AMOUNT', '승인 — 제조금액 0 도 BAD_AMOUNT');
select is(public.myr_app_admin_review_product((pg_temp.prod('pgtap-lw-c')).id, 'approve', null, '00000000-0000-4000-8000-0000000040f2', null, 10, null, 2000000000) ->> 'code', 'BAD_AMOUNT', '승인 — 제조금액 20억은 BAD_AMOUNT');
select is((pg_temp.prod('pgtap-lw-c')).status, 'pending', '거절된 승인 — 상품은 심사 대기 그대로');
select is(pg_temp.batches('pgtap-lw-c'), '[]'::jsonb, '거절된 승인 — 원장 차수가 생기지 않는다');
select is(pg_temp.logs('pgtap-lw-c'), '[]'::jsonb, '거절된 승인 — 처리 기록도 없다');

-- ---------- 상품 승인 — 원장 1차도 보증금 보관 중(같은 함수 myr_admin_mfg_add) ----------
select is(public.myr_app_admin_review_product((pg_temp.prod('pgtap-lw-c')).id, 'approve', null, '00000000-0000-4000-8000-0000000040f2', null, 10, null, 80000) ->> 'ok', 'true', 'C 승인(재고 10 · 제조금액 8만)');
select is(pg_temp.batches('pgtap-lw-c'), '[[1, 80000, 20000, true, null, false, null]]'::jsonb, 'C 원장 1차 — 보증금 2만 보관 중');
select is((select b.created_by from public.myr_mfg_batches b where b.product_id = (pg_temp.prod('pgtap-lw-c')).id), 'admin:00000000-0000-4000-8000-0000000040f2', 'C 원장 1차를 만든 운영자');
select is(public.myr_admin_ledger_can(pg_temp.prod('pgtap-lw-c')), '{"add": true, "fix": true}'::jsonb, 'C 승인 뒤 — 차수 추가 · 정정 ○');

-- ---------- 원장 함수 — 다음 차수는 무효 차수를 건너뛰지 않는다 ----------
select is(public.myr_mfg_next_seq((pg_temp.prod('pgtap-lw-b')).id), 4, 'B 다음 차수 4(무효 2차 포함해 가장 큰 번호 + 1)');
select is(public.myr_mfg_next_seq('00000000-0000-4000-8000-00000000dead'), 1, '차수가 없으면 1');

select * from finish();
rollback;
