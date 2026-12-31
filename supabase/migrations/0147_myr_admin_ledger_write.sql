-- ============================================================
-- 0147 · MYR 운영 콘솔 제조금액 원장 쓰기 — [제조금액 입력] · [제조 차수 추가] · [정정] · 보류 확정 · 운영 처리 기록
--        (docs/myr-admin-plan.md §8 · screens §10-1 · 작업 순서 8b)
-- ============================================================
-- 화면 → RPC(service_role 만 · 운영자는 앱 서버 세션에서 · p_admin 은 처리 기록용)
--   myr_app_admin_ledger_add(product_id, amount, note, admin)        [제조금액 입력](원장 없음) · [제조 차수 추가] — 같은 창 · 같은 RPC
--        차수 추가(myr_admin_mfg_add) → 보류된 정산이 있으면 같은 트랜잭션에서 확정(myr_settlement_confirm_held — 창 버튼 "보류 확정") → 처리 기록 mfg_add
--        거부: NOT_FOUND · WRONG_STATUS(원장 화면 대상이 아님) · BAD_AMOUNT(min · max) · BAD_NOTE(max)
--   myr_app_admin_ledger_fix(product_id, seq, amount, note, admin)   [정정] — 금액을 바꾸면 잘못된 차수는 무효로 남기고 새 차수(myr_mfg_fix · docs/myr.md 정정 방침)
--        · 금액이 같고 메모만 다르면 그 차수의 메모만 고친다(돈은 그대로) → 처리 기록 mfg_fix · mfg_note
--        거부: NOT_FOUND · WRONG_STATUS · ALREADY_VOIDED · REFUNDED · BAD_AMOUNT(min · max) · BAD_NOTE(max) · SAME(바뀐 게 없음) · USED(shortfall — 이미 상계한 금액보다 작다)
-- 판정(이름 붙인 한 곳)
--   myr_mfg_amount_min · _max · _ok      제조금액 범위 — 화면 입력은 ₩10,000 이상(시안 §10-1) · 상한은 정수 합이 넘치지 않게(차수 하나 5억)
--                                        ※ 정산 모델의 myr_mfg_add 는 0 이상 그대로 — 범위는 운영 콘솔 길(myr_admin_mfg_add — 원장 화면 · 상품 승인 / 정정 RPC)이 본다
--   myr_mfg_note_max · _ok               메모 길이(40자 — 시안 입력 칸)
--   myr_mfg_next_seq(product_id)         다음 차수 번호 — myr_mfg_add · myr_mfg_fix 안의 식을 꺼냈다(입력 창 "N차" 도 같은 값)
--   myr_mfg_batch_fix_block(b)           정정을 막는 이유(ALREADY_VOIDED · REFUNDED · 없으면 null) — myr_mfg_fix 안의 두 검사를 꺼냈다
--   myr_mfg_batch_fixable(b)             정정할 수 있는 차수 — [정정] 창의 차수 칩(상세 응답 can_fix)과 RPC 허용이 같은 함수
--   myr_product_ledger_shown(p)          0146 정의 + 보류된 정산이 있는 판매 종료 상품 — 원장 없이 판매 종료된 상품의 보류 정산을 풀 길이 화면에 있어야 한다
--                                        (스크립트 mfg-add · confirm-held 를 지웠다 · 목록 "제조금액 없음" 탭 · 메뉴 배지 · 홈 칩 · 상품 관리 원장 칸이 같이 바뀐다)
--   myr_admin_ledger_writable(p)         원장을 쓸 수 있는 상품(삭제되지 않은 원장 화면 대상) — 두 쓰기 RPC 의 대상 검사와 버튼이 같이 쓴다
--   myr_admin_ledger_can(p)              버튼 — add([제조금액 입력] · [제조 차수 추가] = writable) · fix(writable + 정정할 수 있는 차수가 있다)
--   myr_admin_mfg_add(product, amount, note, admin)   차수 추가 + 보증금 보관 중(입력과 동시에 · 시안 "입금 확인 단계 없음") — 원장 화면과 상품 승인이 같이 쓴다
--   myr_admin_ledger_form(p, now)        입력 창에 필요한 값 — 다음 차수 · 원장 없음 여부 · 보류된 정산 · 금액 한도 · 메모 한도 · 보증금 비율 · 다음 정산
-- 다시 정의
--   myr_mfg_add                          0099 정의 → 다음 차수 번호를 myr_mfg_next_seq 로(결과 같음)
--   myr_mfg_fix                          0101 정의 → 사유(p_reason) 대신 메모(p_note · 선택)를 받는다 — 새 차수의 메모는 적은 그대로 · 무효 사유는 "N차로 정정"
--                                        (인자 이름이 바뀌어 drop → create · 금액 · 보증금 · 상계 검사는 그대로)
--   myr_app_admin_review_product         0132 정의 → 승인 때 원장 1차를 myr_admin_mfg_add 로(보증금이 바로 보관 중 · 제조금액 범위 BAD_AMOUNT + min · max · 나머지 그대로)
--   myr_app_admin_ledger                 0146 정의 + can · form · 차수 can_fix
-- 지운 것(운영 스크립트 myr-settle.mjs 의 pending · mfg · mfg-add · mfg-deposit · mfg-fix · confirm-held 명령을 콘솔이 대신한다)
--   myr_mfg_pending() · myr_mfg_ledger(uuid) — 스크립트만 부르던 읽기 함수(원장 목록 · 상세 RPC 가 대신한다)
--   ※ myr_mfg_void(무효)는 화면에 두지 않는다(시안) — 스크립트 mfg-void 만 남는다
-- ============================================================

-- ── 1. 판정 ─────────────────────────────────────────────

create or replace function public.myr_mfg_amount_min()
returns integer
language sql
immutable
as $$
  select 10000
$$;
revoke all on function public.myr_mfg_amount_min() from public, anon, authenticated;

create or replace function public.myr_mfg_amount_max()
returns integer
language sql
immutable
as $$
  select 500000000
$$;
revoke all on function public.myr_mfg_amount_max() from public, anon, authenticated;

create or replace function public.myr_mfg_amount_ok(p_amount integer)
returns boolean
language sql
immutable
as $$
  select coalesce(p_amount between public.myr_mfg_amount_min() and public.myr_mfg_amount_max(), false)
$$;
revoke all on function public.myr_mfg_amount_ok(integer) from public, anon, authenticated;

create or replace function public.myr_mfg_note_max()
returns integer
language sql
immutable
as $$
  select 40
$$;
revoke all on function public.myr_mfg_note_max() from public, anon, authenticated;

create or replace function public.myr_mfg_note_ok(p_note text)
returns boolean
language sql
immutable
as $$
  select char_length(btrim(coalesce(p_note, ''))) <= public.myr_mfg_note_max()
$$;
revoke all on function public.myr_mfg_note_ok(text) from public, anon, authenticated;

create or replace function public.myr_mfg_next_seq(p_product_id uuid)
returns integer
language sql
stable
set search_path = public
as $$
  select coalesce((select max(seq) from public.myr_mfg_batches where product_id = p_product_id), 0) + 1
$$;
revoke all on function public.myr_mfg_next_seq(uuid) from public, anon, authenticated;

create or replace function public.myr_mfg_batch_fix_block(b public.myr_mfg_batches)
returns text
language sql
stable
set search_path = public
as $$
  select case when not public.myr_mfg_batch_live(b) then 'ALREADY_VOIDED'
              when public.myr_mfg_batch_deposit_refunded(b) then 'REFUNDED' end
$$;
revoke all on function public.myr_mfg_batch_fix_block(public.myr_mfg_batches) from public, anon, authenticated;

create or replace function public.myr_mfg_batch_fixable(b public.myr_mfg_batches)
returns boolean
language sql
stable
set search_path = public
as $$
  select public.myr_mfg_batch_fix_block(b) is null
$$;
revoke all on function public.myr_mfg_batch_fixable(public.myr_mfg_batches) from public, anon, authenticated;

-- 0146 정의 → 판매 종료 상품은 "원장이 있거나 보류된 정산이 있을 때". 원장 없이 판매 종료됐는데 보류 줄이 남은 상품은
--   제조금액을 넣어야 보류가 풀린다(크론도 원장이 있어야 푼다) — 목록 "제조금액 없음" 탭 · 배지 · [제조금액 입력] 대상이 된다.
--   보류를 확정하면 원장이 생기므로 그 뒤에도 "원장 있는 판매 종료"로 계속 보인다. 판매 중 · 일시중지 상품의 결과는 그대로
create or replace function public.myr_product_ledger_shown(p public.myr_products)
returns boolean
language sql
stable
set search_path = public
as $$
  select public.myr_product_status_approved(p.status)
      or (p.status = 'ended' and (public.myr_mfg_has_ledger(p.id) or public.myr_settlement_held_of(p.id) is not null))
$$;
revoke all on function public.myr_product_ledger_shown(public.myr_products) from public, anon, authenticated;

-- 원장을 쓸 수 있는 상품(삭제되지 않은 원장 화면 대상) — 두 쓰기 RPC 의 대상 검사(WRONG_STATUS)와 버튼(myr_admin_ledger_can)이 같이 쓴다.
--   [제조금액 입력] · [제조 차수 추가] 는 이것만으로 허용 · [정정] 은 이것 + 그 차수를 정정할 수 있나(myr_mfg_batch_fix_block — myr_mfg_fix 가 차수별 코드로 거절)
create or replace function public.myr_admin_ledger_writable(p public.myr_products)
returns boolean
language sql
stable
set search_path = public
as $$
  select p.deleted_at is null and public.myr_product_ledger_shown(p)
$$;
revoke all on function public.myr_admin_ledger_writable(public.myr_products) from public, anon, authenticated;

create or replace function public.myr_admin_ledger_can(p public.myr_products)
returns jsonb
language sql
stable
set search_path = public
as $$
  select jsonb_build_object('add', a.ok,
                            'fix', a.ok and exists (select 1 from public.myr_mfg_batches b where b.product_id = p.id and public.myr_mfg_batch_fixable(b)))
    from (select public.myr_admin_ledger_writable(p) as ok) a
$$;
revoke all on function public.myr_admin_ledger_can(public.myr_products) from public, anon, authenticated;

create or replace function public.myr_admin_ledger_form(p public.myr_products, p_now timestamptz default now())
returns jsonb
language sql
stable
set search_path = public
as $$
  select jsonb_build_object(
    'seq', public.myr_mfg_next_seq(p.id),
    'first', not public.myr_mfg_has_ledger(p.id),
    'held', public.myr_settlement_held_of(p.id),
    'min', public.myr_mfg_amount_min(), 'max', public.myr_mfg_amount_max(), 'note_max', public.myr_mfg_note_max(),
    'deposit_pct', public.myr_deposit_pct(),
    'next', public.myr_admin_settle_next(p_now))
$$;
revoke all on function public.myr_admin_ledger_form(public.myr_products, timestamptz) from public, anon, authenticated;

-- ── 2. 원장 함수 ────────────────────────────────────────

-- 0099 정의 → 다음 차수 번호를 myr_mfg_next_seq 로(결과 같음 · 나머지 그대로)
create or replace function public.myr_mfg_add(p_product_id uuid, p_amount integer, p_note text, p_actor text)
returns jsonb
language plpgsql
volatile
security definer set search_path = public
as $$
declare
  p public.myr_products%rowtype;
  b public.myr_mfg_batches%rowtype;
begin
  select * into p from public.myr_products where id = p_product_id for update;
  if not found then return jsonb_build_object('ok', false, 'code', 'NOT_FOUND'); end if;
  if p_amount is null or p_amount < 0 then return jsonb_build_object('ok', false, 'code', 'BAD_AMOUNT'); end if;
  insert into public.myr_mfg_batches (product_id, seller_id, seq, amount, deposit_amount, note, created_by)
  values (p.id, p.seller_id, public.myr_mfg_next_seq(p.id),
          p_amount, public.myr_deposit_amount(p_amount), nullif(btrim(coalesce(p_note, '')), ''), coalesce(p_actor, 'script'))
  returning * into b;
  return jsonb_build_object('ok', true, 'batch', public.myr_mfg_batch_json(b), 'remaining', public.myr_mfg_remaining(p.id));
end;
$$;
revoke all on function public.myr_mfg_add(uuid, integer, text, text) from public, anon, authenticated;

-- 0101 정의 → 사유 대신 메모(선택). 화면 [정정] 창(시안)은 사유 칸이 없고 고른 차수의 메모를 채워 둔다 — 새 차수의 메모는 적은 그대로.
--   잘못된 차수는 지우지 않고 무효로 남긴다(무효 사유 "N차로 정정") · 보증금 입금 확인일은 옮긴다 · 이미 상계한 금액보다 작게는 못 고친다(USED · shortfall).
--   검사 순서: 없는 차수 → 무효 · 환급된 차수(myr_mfg_batch_fix_block) → 금액 → 같은 금액 → 상계
drop function if exists public.myr_mfg_fix(uuid, integer, integer, text, text);
create function public.myr_mfg_fix(p_product_id uuid, p_seq integer, p_amount integer, p_note text, p_actor text)
returns jsonb
language plpgsql
volatile
security definer set search_path = public
as $$
declare
  b        public.myr_mfg_batches%rowtype;
  n        public.myr_mfg_batches%rowtype;
  v_block  text;
  v_short  integer;
begin
  perform 1 from public.myr_products where id = p_product_id for update;
  select * into b from public.myr_mfg_batches where product_id = p_product_id and seq = p_seq for update;
  if not found then return jsonb_build_object('ok', false, 'code', 'NOT_FOUND'); end if;
  v_block := public.myr_mfg_batch_fix_block(b);
  if v_block is not null then return jsonb_build_object('ok', false, 'code', v_block); end if;
  if p_amount is null or p_amount < 0 then return jsonb_build_object('ok', false, 'code', 'BAD_AMOUNT'); end if;
  if p_amount = b.amount then return jsonb_build_object('ok', false, 'code', 'SAME_AMOUNT'); end if;
  v_short := public.myr_mfg_change_shortfall(b, p_amount);
  if v_short is not null then return jsonb_build_object('ok', false, 'code', 'USED', 'shortfall', v_short); end if;
  insert into public.myr_mfg_batches (product_id, seller_id, seq, amount, deposit_amount, deposit_paid_at, note, created_by)
  values (b.product_id, b.seller_id, public.myr_mfg_next_seq(p_product_id),
          p_amount, public.myr_deposit_amount(p_amount), b.deposit_paid_at,
          nullif(btrim(coalesce(p_note, '')), ''), coalesce(p_actor, 'script'))
  returning * into n;
  update public.myr_mfg_batches set voided_at = now(), voided_by = coalesce(p_actor, 'script'), void_reason = format('%s차로 정정', n.seq)
   where id = b.id;
  return jsonb_build_object('ok', true, 'voided_seq', b.seq, 'batch', public.myr_mfg_batch_json(n), 'remaining', public.myr_mfg_remaining(p_product_id),
                            'deposit_diff', case when public.myr_mfg_batch_deposit_paid(b) then b.deposit_amount - n.deposit_amount else 0 end);
end;
$$;
revoke all on function public.myr_mfg_fix(uuid, integer, integer, text, text) from public, anon, authenticated;

-- 차수 추가 + 보증금 보관 중 — 보증금은 제조금액을 입력할 때 운영이 따로 받아 둔다(시안 §10-1 · 입금 확인 단계 없음).
--   원장 화면([제조금액 입력] · [제조 차수 추가])과 상품 승인(원장 1차)이 같이 쓴다. 금액 범위(myr_mfg_amount_ok — 거절 BAD_AMOUNT + min · max)는 여기서 본다
--   (상품 승인도 ₩10,000 미만 · 상한 초과를 받지 않는다 — 전에는 0 이상이면 받았다) · 메모 정리는 myr_mfg_add 그대로
create or replace function public.myr_admin_mfg_add(p_product_id uuid, p_amount integer, p_note text, p_admin uuid)
returns jsonb
language plpgsql
volatile
set search_path = public
as $$
declare
  v jsonb;
  d jsonb;
begin
  -- 운영 콘솔에서 넣는 제조금액의 범위 — 원장 화면과 상품 승인이 같은 검사(거절하면 아무것도 넣지 않는다)
  if not public.myr_mfg_amount_ok(p_amount) then
    return jsonb_build_object('ok', false, 'code', 'BAD_AMOUNT', 'min', public.myr_mfg_amount_min(), 'max', public.myr_mfg_amount_max());
  end if;
  v := public.myr_mfg_add(p_product_id, p_amount, p_note, public.myr_admin_actor(p_admin));
  if not coalesce((v ->> 'ok')::boolean, false) then return v; end if;
  d := public.myr_mfg_deposit(p_product_id, (v #>> '{batch,seq}')::integer, now());
  if not coalesce((d ->> 'ok')::boolean, false) then return d; end if;
  return v || jsonb_build_object('batch', d -> 'batch');
end;
$$;
revoke all on function public.myr_admin_mfg_add(uuid, integer, text, uuid) from public, anon, authenticated;

-- 0132 정의 → 승인 때 원장 1차를 myr_admin_mfg_add 로(보증금이 바로 보관 중 · 나머지 그대로)
create or replace function public.myr_app_admin_review_product(
  p_product_id uuid, p_decision text, p_reason text default null, p_reviewer uuid default null, p_items jsonb default null,
  p_stock integer default null, p_ebut_code text default null, p_mfg_amount integer default null)
returns jsonb
language plpgsql
volatile
security definer set search_path = public
as $$
declare
  p          public.myr_products%rowtype;
  v_decision text := lower(btrim(coalesce(p_decision, '')));
  v_items    jsonb := public.myr_reject_items(p_items);
  v_reason   text := public.myr_reject_reason(p_reason, v_items);
  v_ebut     text := public.myr_ebut_code_clean(p_ebut_code);
  v_mfg      jsonb;
  v_status   text;
begin
  if v_decision not in ('approve', 'reject', 'pause', 'resume', 'end') then return jsonb_build_object('ok', false, 'code', 'BAD_DECISION'); end if;
  select * into p from public.myr_products where id = p_product_id and deleted_at is null for update;
  if not found then return jsonb_build_object('ok', false, 'code', 'NOT_FOUND'); end if;
  -- 버튼과 같은 판정 — 승인 · 반려는 신규 심사(review) · 나머지는 같은 이름의 버튼
  if not coalesce((public.myr_admin_product_can(p) ->> case when v_decision in ('approve', 'reject') then 'review' else v_decision end)::boolean, false) then
    return jsonb_build_object('ok', false, 'code', 'WRONG_STATUS', 'status', p.status);
  end if;
  if v_decision = 'reject' and v_reason is null then return jsonb_build_object('ok', false, 'code', 'REASON_REQUIRED'); end if;

  if v_decision = 'approve' then
    -- 이벗 상품코드를 주면 재고는 이벗에서(처음 재고 생략 가능) · 아니면 처음 재고 필수
    if v_ebut is not null and not public.myr_ebut_code_ok(v_ebut) then return jsonb_build_object('ok', false, 'code', 'BAD_EBUT_CODE'); end if;
    if v_ebut is null and p_stock is null then return jsonb_build_object('ok', false, 'code', 'STOCK_REQUIRED'); end if;
    if p_stock is not null and not public.myr_product_stock_ok(p_stock) then
      return jsonb_build_object('ok', false, 'code', 'BAD_STOCK', 'max', public.myr_product_stock_max());
    end if;
    -- 제조금액 필수(필수 칸 — 화면도 보지만 최종은 여기) · 원장 1차(보증금은 myr_mfg_add 가 myr_deposit_amount 로).
    --   원장 없이 판매 중이 되면 다음 정산에서 보류된다. 거절되면 아무것도 바꾸지 않는다(아래 상품 변경 전)
    if p_mfg_amount is null then return jsonb_build_object('ok', false, 'code', 'MFG_REQUIRED'); end if;
    -- 0147: 보증금은 입력과 동시에 보관 중 · 금액 범위도 같이(myr_admin_mfg_add — 원장 화면 [제조금액 입력] 과 같은 함수 · 거절 BAD_AMOUNT + min · max)
    v_mfg := public.myr_admin_mfg_add(p.id, p_mfg_amount, null, p_reviewer);
    if not coalesce((v_mfg ->> 'ok')::boolean, false) then return v_mfg; end if;
    v_status := 'listed';
    update public.myr_products
       set status = v_status,
           stock = case when p_stock is null then stock else public.myr_product_stock_for_left(p, p_stock) end,
           ebut_goods_code = coalesce(v_ebut, ebut_goods_code),
           reject_reason = null,
           reject_items = '[]'::jsonb,
           reviewed_at = now(),
           reviewed_by = p_reviewer
     where id = p.id
    returning * into p;
    perform public.myr_admin_log('product', p.id, 'approve',
      jsonb_build_object('stock_left', case when p_stock is not null then public.myr_product_left(p) end, 'ebut_code', v_ebut, 'mfg_amount', p_mfg_amount), p_reviewer);
    return jsonb_build_object('ok', true, 'code', p.code, 'status', v_status, 'stock_left', public.myr_product_left(p),
                              'ebut_goods_code', public.myr_product_ebut_code(p), 'ledger', v_mfg -> 'batch');
  end if;

  if v_decision = 'end' then
    update public.myr_products set status = 'ended', reviewed_at = now(), reviewed_by = p_reviewer where id = p.id;
    update public.myr_product_revisions set status = 'canceled' where product_id = p.id and public.myr_revision_pending(myr_product_revisions);
    perform public.myr_admin_log('product', p.id, 'end', '{}'::jsonb, p_reviewer);
    return jsonb_build_object('ok', true, 'code', p.code, 'status', 'ended');
  end if;

  v_status := case v_decision when 'reject' then 'rejected' when 'pause' then 'paused' else 'listed' end;
  update public.myr_products
     set status = v_status,
         reject_reason = case v_decision when 'reject' then v_reason else null end,
         reject_items = case v_decision when 'reject' then v_items else '[]'::jsonb end,
         reviewed_at = now(),
         reviewed_by = p_reviewer
   where id = p.id;
  perform public.myr_admin_log('product', p.id, v_decision,
    case v_decision when 'reject' then public.myr_admin_reject_detail(v_reason, v_items) else '{}'::jsonb end, p_reviewer);
  return jsonb_build_object('ok', true, 'code', p.code, 'status', v_status);
end;
$$;
revoke all on function public.myr_app_admin_review_product(uuid, text, text, uuid, jsonb, integer, text, integer) from public, anon, authenticated;
grant execute on function public.myr_app_admin_review_product(uuid, text, text, uuid, jsonb, integer, text, integer) to service_role;

-- ── 3. 화면 RPC ─────────────────────────────────────────

-- 0146 정의 + can · form · 차수 can_fix
create or replace function public.myr_app_admin_ledger(p_product_id uuid, p_now timestamptz default now())
returns jsonb
language plpgsql
stable
security definer set search_path = public
as $$
declare
  p public.myr_products%rowtype;
  s public.sellers%rowtype;
begin
  select * into p from public.myr_products where id = p_product_id and deleted_at is null;
  if not found then return jsonb_build_object('ok', false, 'code', 'NOT_FOUND'); end if;
  select * into s from public.sellers where id = p.seller_id;
  return jsonb_build_object(
    'ok', true,
    'row', public.myr_admin_ledger_row(p, s),
    -- 0147: 차수마다 정정할 수 있나(can_fix — [정정] 창의 차수 칩 · RPC 허용과 같은 함수)
    'batches', coalesce((select jsonb_agg(public.myr_mfg_batch_json(b) || jsonb_build_object('state', public.myr_mfg_batch_state(b), 'can_fix', public.myr_mfg_batch_fixable(b)) order by b.seq)
                           from public.myr_mfg_batches b where b.product_id = p.id), '[]'::jsonb),
    'offsets', public.myr_mfg_offsets(p.id),
    -- 보증금 비율(운영 설정 · 표 머리 "보증금 (25%)" — 화면이 숫자를 따로 갖지 않는다)
    'deposit_pct', public.myr_deposit_pct(),
    'next', public.myr_admin_settle_next(p_now),
    -- 0147: 버튼([제조 차수 추가] · [정정]) · 입력 창에 필요한 값(다음 차수 · 보류된 정산 · 한도)
    'can', public.myr_admin_ledger_can(p),
    'form', public.myr_admin_ledger_form(p, p_now));
end;
$$;
revoke all on function public.myr_app_admin_ledger(uuid, timestamptz) from public, anon, authenticated;
grant execute on function public.myr_app_admin_ledger(uuid, timestamptz) to service_role;

create or replace function public.myr_app_admin_ledger_add(p_product_id uuid, p_amount integer, p_note text default null, p_admin uuid default null)
returns jsonb
language plpgsql
volatile
security definer set search_path = public
as $$
declare
  p       public.myr_products%rowtype;
  v       jsonb;
  h       jsonb;
  v_first boolean;
  v_held  jsonb;
begin
  select * into p from public.myr_products where id = p_product_id for update;
  if not found or p.deleted_at is not null then return jsonb_build_object('ok', false, 'code', 'NOT_FOUND'); end if;
  if not public.myr_admin_ledger_writable(p) then return jsonb_build_object('ok', false, 'code', 'WRONG_STATUS'); end if;
  if not public.myr_mfg_note_ok(p_note) then return jsonb_build_object('ok', false, 'code', 'BAD_NOTE', 'max', public.myr_mfg_note_max()); end if;
  v_first := not public.myr_mfg_has_ledger(p.id);
  -- 금액 범위(BAD_AMOUNT · min · max)는 myr_admin_mfg_add 가 본다(상품 승인과 같은 검사)
  v := public.myr_admin_mfg_add(p.id, p_amount, p_note, p_admin);
  if not coalesce((v ->> 'ok')::boolean, false) then return v; end if;
  -- 보류된 정산이 있으면 같은 트랜잭션에서 확정(창 버튼 "보류 확정") — 돈은 다음 회차 지급 건으로 나간다(0101). 보류 줄이 없으면 NOTHING_HELD(그냥 지나간다)
  h := public.myr_settlement_confirm_held(p.id, public.myr_admin_actor(p_admin));
  v_held := case when coalesce((h ->> 'ok')::boolean, false) then jsonb_build_object('confirmed', h -> 'confirmed', 'payout', h -> 'payout') end;
  perform public.myr_admin_log('product', p.id, 'mfg_add',
    jsonb_build_object('seq', v #> '{batch,seq}', 'amount', v #> '{batch,amount}', 'deposit', v #> '{batch,deposit_amount}', 'note', v #> '{batch,note}',
                       'first', v_first, 'held_confirmed', v_held -> 'confirmed', 'held_payout', v_held -> 'payout'), p_admin);
  return jsonb_build_object('ok', true, 'code', p.code, 'first', v_first, 'seq', v #> '{batch,seq}', 'amount', v #> '{batch,amount}',
                            -- 남은 제조금액은 보류 확정 뒤 값(확정하면서 상계한 만큼 줄어든다)
                            'deposit', v #> '{batch,deposit_amount}', 'remaining', public.myr_mfg_remaining(p.id), 'held', v_held);
end;
$$;
revoke all on function public.myr_app_admin_ledger_add(uuid, integer, text, uuid) from public, anon, authenticated;
grant execute on function public.myr_app_admin_ledger_add(uuid, integer, text, uuid) to service_role;

create or replace function public.myr_app_admin_ledger_fix(p_product_id uuid, p_seq integer, p_amount integer, p_note text default null, p_admin uuid default null)
returns jsonb
language plpgsql
volatile
security definer set search_path = public
as $$
declare
  p      public.myr_products%rowtype;
  b      public.myr_mfg_batches%rowtype;
  v      jsonb;
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
begin
  select * into p from public.myr_products where id = p_product_id for update;
  if not found or p.deleted_at is not null then return jsonb_build_object('ok', false, 'code', 'NOT_FOUND'); end if;
  if not public.myr_admin_ledger_writable(p) then return jsonb_build_object('ok', false, 'code', 'WRONG_STATUS'); end if;
  if not public.myr_mfg_amount_ok(p_amount) then
    return jsonb_build_object('ok', false, 'code', 'BAD_AMOUNT', 'min', public.myr_mfg_amount_min(), 'max', public.myr_mfg_amount_max());
  end if;
  if not public.myr_mfg_note_ok(p_note) then return jsonb_build_object('ok', false, 'code', 'BAD_NOTE', 'max', public.myr_mfg_note_max()); end if;
  -- 금액 정정 — 없는 차수 · 무효 · 환급 · 같은 금액 · 상계 검사는 myr_mfg_fix 하나가 한다
  v := public.myr_mfg_fix(p.id, p_seq, p_amount, v_note, public.myr_admin_actor(p_admin));
  if coalesce((v ->> 'ok')::boolean, false) then
    select * into b from public.myr_mfg_batches where product_id = p.id and seq = p_seq;
    perform public.myr_admin_log('product', p.id, 'mfg_fix',
      jsonb_build_object('from_seq', p_seq, 'seq', v #> '{batch,seq}', 'before', b.amount, 'amount', v #> '{batch,amount}',
                         'deposit_diff', v -> 'deposit_diff', 'note', v #> '{batch,note}'), p_admin);
    return jsonb_build_object('ok', true, 'code', p.code, 'kind', 'amount', 'from_seq', p_seq, 'seq', v #> '{batch,seq}', 'before', b.amount,
                              'amount', v #> '{batch,amount}', 'deposit', v #> '{batch,deposit_amount}', 'deposit_diff', v -> 'deposit_diff', 'remaining', v -> 'remaining');
  end if;
  if v ->> 'code' <> 'SAME_AMOUNT' then return v; end if;
  -- 금액이 같다 — 메모만 다르면 그 차수의 메모만 고친다(돈 · 차수는 그대로)
  select * into b from public.myr_mfg_batches where product_id = p.id and seq = p_seq for update;
  if v_note is not distinct from b.note then return jsonb_build_object('ok', false, 'code', 'SAME'); end if;
  update public.myr_mfg_batches set note = v_note where id = b.id;
  perform public.myr_admin_log('product', p.id, 'mfg_note', jsonb_build_object('seq', p_seq, 'note', v_note), p_admin);
  return jsonb_build_object('ok', true, 'code', p.code, 'kind', 'note', 'seq', p_seq);
end;
$$;
revoke all on function public.myr_app_admin_ledger_fix(uuid, integer, integer, text, uuid) from public, anon, authenticated;
grant execute on function public.myr_app_admin_ledger_fix(uuid, integer, integer, text, uuid) to service_role;

-- ── 4. 지운 것 ──────────────────────────────────────────
-- 운영 스크립트만 부르던 읽기 함수 — 원장 목록(myr_app_admin_ledgers) · 상세(myr_app_admin_ledger)가 대신한다
drop function if exists public.myr_mfg_pending();
drop function if exists public.myr_mfg_ledger(uuid);
