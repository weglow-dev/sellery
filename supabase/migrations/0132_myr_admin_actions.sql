-- ============================================================
-- 0132 · MYR 운영 콘솔 운영 처리 기록(처리 이력) — 운영자가 한 일을 한 표에 한 줄씩(docs/myr-admin-plan.md §0 · 작업 순서 4-0)
--
--   상품 관리 · 심사 화면의 "처리 이력"을 실데이터로 채운다(0129 에서는 기록 표가 없어 늘 빈칸이었다).
--   주문 · 크리에이터 · 교환/환불 단계는 이 표를 그대로 쓴다(target_kind 를 이미 받아 둔다).
--
--   myr_admin_actions                         운영 처리 기록 표(대상 종류 · 대상 id · 동작 · 내용 · 운영자 · 시각) — service_role 만 · 지우거나 고치지 않는다
--   myr_admin_actor(admin)                    운영자 표시값 'admin:<user id>' · 없으면 'script' — 처리 기록 · 제조 원장 입력자(myr_mfg_add)가 같이 쓴다
--                                             (그전에는 0130 승인 RPC 안에 식이 있었고, 콘솔 TS operator.ts 도 같은 문자열을 만들었다 — TS 쪽은 지웠다)
--   myr_admin_log(kind, id, action, detail, admin)  기록 한 줄 쓰기 — 쓰기 RPC 가 성공한 경로에서만 같은 트랜잭션으로 부른다
--   myr_admin_reject_detail(reason, items)    반려 기록 내용 { reason, items(의견 수) } — 상품 반려 · 수정본 반려가 같이 쓴다(화면 logText 가 이 모양을 읽는다)
--   myr_admin_product_log(p)                  상품 처리 이력 — 운영 기록 + 크리에이터 심사 요청(상품 submitted_at · 수정본 submitted_at) · 오래된 것부터
--                                             · 반려 기록 뒤의 심사 요청은 resubmit(고쳐서 다시 요청)
--   myr_app_admin_product(id, now)            0129 정의 + log
--   myr_app_admin_review_product(...)         0130 정의 + 기록(approve · reject · pause · resume · end) · 원장 입력자 = myr_admin_actor
--   myr_app_admin_review_revision(...)        0120 정의 + 기록(revision_approve · revision_reject)
--   myr_app_admin_set_stock(id, n, admin)     0130 정의 + p_admin(운영자 user id) · 기록(stock · before/after)
--   myr_app_admin_set_ebut_code(id, code, admin)  0130 정의 + p_admin · 기록(ebut_code · before/after)
--   반환 모양 · 거부 코드는 모두 그대로. 모두 service_role 만(anon · authenticated EXECUTE 없음).
--   0132 이전에 한 처리는 기록이 없다(되살리지 않는다 — 상품에는 마지막 처리 시각 reviewed_at 하나뿐이라 무엇을 했는지 알 수 없다).
-- ============================================================

-- ── 1. 표 · 쓰기 ─────────────────────────────────────────

create table if not exists public.myr_admin_actions (
  id          bigint generated always as identity primary key,
  target_kind text        not null check (target_kind in ('product', 'order', 'seller', 'claim')),
  target_id   uuid        not null,
  action      text        not null check (action ~ '^[a-z_]{1,40}$'),
  detail      jsonb       not null default '{}'::jsonb check (jsonb_typeof(detail) = 'object'),
  actor       text        not null,
  created_at  timestamptz not null default now()
);
comment on table public.myr_admin_actions is 'MYR 운영 처리 기록(0132) — 운영 콘솔 쓰기 RPC 가 성공할 때 한 줄. 화면 "처리 이력". 지우거나 고치지 않는다';
create index if not exists myr_admin_actions_target_idx on public.myr_admin_actions (target_kind, target_id, created_at);
alter table public.myr_admin_actions enable row level security;
revoke all on table public.myr_admin_actions from public, anon, authenticated;
grant select, insert on table public.myr_admin_actions to service_role;

create or replace function public.myr_admin_actor(p_admin uuid)
returns text
language sql
immutable
as $$
  select coalesce('admin:' || p_admin::text, 'script')
$$;
revoke all on function public.myr_admin_actor(uuid) from public, anon, authenticated;

create or replace function public.myr_admin_log(p_kind text, p_id uuid, p_action text, p_detail jsonb, p_admin uuid)
returns void
language sql
volatile
set search_path = public
as $$
  insert into public.myr_admin_actions (target_kind, target_id, action, detail, actor)
  values (p_kind, p_id, p_action, coalesce(jsonb_strip_nulls(p_detail), '{}'::jsonb), public.myr_admin_actor(p_admin))
$$;
revoke all on function public.myr_admin_log(text, uuid, text, jsonb, uuid) from public, anon, authenticated;

create or replace function public.myr_admin_reject_detail(p_reason text, p_items jsonb)
returns jsonb
language sql
immutable
as $$
  select jsonb_build_object('reason', p_reason, 'items', jsonb_array_length(coalesce(p_items, '[]'::jsonb)))
$$;
revoke all on function public.myr_admin_reject_detail(text, jsonb) from public, anon, authenticated;

-- ── 2. 상품 처리 이력 ─────────────────────────────────────

-- 운영 기록 + 크리에이터 심사 요청. 같은 시각이면 요청이 먼저 · 운영 기록끼리는 쓴 순서(id).상품 submitted_at 은 마지막 요청 시각 하나라(다시 요청하면 덮인다) 그 앞의 요청은 보이지 않는다
create or replace function public.myr_admin_product_log(p public.myr_products)
returns jsonb
language sql
stable
set search_path = public
as $$
  select coalesce(jsonb_agg(jsonb_build_object('at', e.at, 'by', e.by, 'action', e.action, 'detail', e.detail) order by e.at, e.ord, e.seq), '[]'::jsonb)
    from (
      select a.created_at as at, 2 as ord, a.id as seq, 'operator' as by, a.action, a.detail
        from public.myr_admin_actions a
       where a.target_kind = 'product' and a.target_id = p.id
      union all
      select p.submitted_at, 1, 0::bigint, 'creator',
             case when exists (select 1 from public.myr_admin_actions a
                                where a.target_kind = 'product' and a.target_id = p.id and a.action = 'reject' and a.created_at < p.submitted_at)
                  then 'resubmit' else 'submit' end,
             '{}'::jsonb
       where p.submitted_at is not null
      union all
      select r.submitted_at, 1, 0::bigint, 'creator', 'revision_submit', '{}'::jsonb
        from public.myr_product_revisions r
       where r.product_id = p.id and r.submitted_at is not null
    ) e
$$;
revoke all on function public.myr_admin_product_log(public.myr_products) from public, anon, authenticated;

-- 0129 정의 + log
create or replace function public.myr_app_admin_product(p_id uuid, p_now timestamptz default now())
returns jsonb
language plpgsql
stable
security definer set search_path = public
as $$
declare
  p  public.myr_products%rowtype;
  s  public.sellers%rowtype;
  rv public.myr_product_revisions%rowtype;
  l  jsonb;
begin
  select * into p from public.myr_products where id = p_id and deleted_at is null;
  if not found then return jsonb_build_object('ok', false, 'code', 'NOT_FOUND'); end if;
  select * into s from public.sellers where id = p.seller_id;
  rv := public.myr_product_open_revision(p.id);
  if public.myr_mfg_has_ledger(p.id) then
    l := public.myr_mfg_ledger(p.id);
    l := jsonb_build_object(
      'total', l -> 'total', 'offset', l -> 'offset', 'remaining', l -> 'remaining',
      'pct', public.myr_mfg_repaid_pct(p.id),   -- 갚은 비율(0103 · 정산 탭 원장 카드와 같은 함수)
      'paid_off', public.myr_mfg_paid_off((l ->> 'remaining')::integer),
      'deposit', (select jsonb_build_object('total', d.total, 'held', d.held, 'refunded', d.refunded, 'state', d.state) from public.myr_mfg_deposits(p.id) d));
  end if;
  return jsonb_build_object(
    'ok', true,
    'row', public.myr_admin_product_row(p, rv, s, p_now),
    'product', public.myr_seller_product_json(p),
    'revision', case when rv.id is null then null else jsonb_build_object('id', rv.id, 'status', rv.status, 'fields', rv.fields, 'submitted_at', rv.submitted_at) end,
    'revisions', coalesce((select jsonb_agg(jsonb_build_object('status', r.status, 'submitted_at', r.submitted_at, 'reviewed_at', r.reviewed_at, 'reject_reason', r.reject_reason)
                                            order by r.created_at desc)
                             from public.myr_product_revisions r where r.product_id = p.id and (rv.id is null or r.id <> rv.id)), '[]'::jsonb),
    'ledger', l,
    'log', public.myr_admin_product_log(p));
end;
$$;
revoke all on function public.myr_app_admin_product(uuid, timestamptz) from public, anon, authenticated;
grant execute on function public.myr_app_admin_product(uuid, timestamptz) to service_role;

-- ── 3. 쓰기 RPC — 성공한 경로에서 기록 한 줄 ─────────────────

-- 0130 정의 + 기록 · 원장 입력자 = myr_admin_actor(인자 · 반환 · 거부 코드 그대로)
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
    v_mfg := public.myr_mfg_add(p.id, p_mfg_amount, null, public.myr_admin_actor(p_reviewer));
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

-- 0120 정의 + 기록(인자 · 반환 · 거부 코드 그대로)
create or replace function public.myr_app_admin_review_revision(p_product_id uuid, p_decision text, p_reason text default null, p_reviewer uuid default null, p_items jsonb default null)
returns jsonb
language plpgsql
volatile
security definer set search_path = public
as $$
declare
  p          public.myr_products%rowtype;
  rv         public.myr_product_revisions%rowtype;
  v_decision text := lower(btrim(coalesce(p_decision, '')));
  v_items    jsonb := public.myr_reject_items(p_items);
  v_reason   text := public.myr_reject_reason(p_reason, v_items);
begin
  if v_decision not in ('approve', 'reject') then return jsonb_build_object('ok', false, 'code', 'BAD_DECISION'); end if;
  select * into p from public.myr_products where id = p_product_id and deleted_at is null for update;
  if not found then return jsonb_build_object('ok', false, 'code', 'NOT_FOUND'); end if;
  select * into rv from public.myr_product_revisions where product_id = p.id and public.myr_revision_pending(myr_product_revisions) for update;
  if not found then return jsonb_build_object('ok', false, 'code', 'NOT_FOUND'); end if;
  if v_decision = 'reject' and v_reason is null then return jsonb_build_object('ok', false, 'code', 'REASON_REQUIRED'); end if;

  if v_decision = 'approve' then
    if not public.myr_product_status_approved(p.status) then return jsonb_build_object('ok', false, 'code', 'WRONG_STATUS', 'status', p.status); end if;
    perform public.myr_product_apply_fields(p.id, rv.fields);
    update public.myr_products set reviewed_at = now(), reviewed_by = p_reviewer where id = p.id;
  end if;
  update public.myr_product_revisions
     set status = case v_decision when 'approve' then 'approved' else 'rejected' end,
         reject_reason = case v_decision when 'reject' then v_reason end,
         reject_items = case v_decision when 'reject' then v_items else '[]'::jsonb end,
         reviewed_at = now(),
         reviewed_by = p_reviewer
   where id = rv.id;
  perform public.myr_admin_log('product', p.id, 'revision_' || v_decision,
    case v_decision when 'reject' then public.myr_admin_reject_detail(v_reason, v_items) else '{}'::jsonb end, p_reviewer);
  return jsonb_build_object('ok', true, 'code', p.code, 'status', case v_decision when 'approve' then 'approved' else 'rejected' end);
end;
$$;
revoke all on function public.myr_app_admin_review_revision(uuid, text, text, uuid, jsonb) from public, anon, authenticated;
grant execute on function public.myr_app_admin_review_revision(uuid, text, text, uuid, jsonb) to service_role;

-- 0130 정의 + p_admin · 기록. 인자가 늘어 다시 만든다
drop function if exists public.myr_app_admin_set_stock(uuid, integer);
create or replace function public.myr_app_admin_set_stock(p_product_id uuid, p_stock integer, p_admin uuid default null)
returns jsonb
language plpgsql
volatile
security definer set search_path = public
as $$
declare
  p        public.myr_products%rowtype;
  v_before integer;
begin
  select * into p from public.myr_products where id = p_product_id and deleted_at is null for update;
  if not found then return jsonb_build_object('ok', false, 'code', 'NOT_FOUND'); end if;
  if not coalesce((public.myr_admin_product_can(p) ->> 'stock')::boolean, false) then
    return jsonb_build_object('ok', false, 'code', 'WRONG_STATUS', 'status', p.status);
  end if;
  if public.myr_product_stock_locked(p) then return jsonb_build_object('ok', false, 'code', 'STOCK_LOCKED'); end if;
  if not public.myr_product_stock_ok(p_stock) then return jsonb_build_object('ok', false, 'code', 'BAD_STOCK', 'max', public.myr_product_stock_max()); end if;
  v_before := public.myr_product_left(p);
  update public.myr_products set stock = public.myr_product_stock_for_left(p, p_stock) where id = p.id returning * into p;
  perform public.myr_admin_log('product', p.id, 'stock', jsonb_build_object('before', v_before, 'after', public.myr_product_left(p)), p_admin);
  return jsonb_build_object('ok', true, 'code', p.code, 'before', v_before, 'stock_left', public.myr_product_left(p));
end;
$$;
revoke all on function public.myr_app_admin_set_stock(uuid, integer, uuid) from public, anon, authenticated;
grant execute on function public.myr_app_admin_set_stock(uuid, integer, uuid) to service_role;

drop function if exists public.myr_app_admin_set_ebut_code(uuid, text);
create or replace function public.myr_app_admin_set_ebut_code(p_product_id uuid, p_code text, p_admin uuid default null)
returns jsonb
language plpgsql
volatile
security definer set search_path = public
as $$
declare
  p        public.myr_products%rowtype;
  v_code   text := public.myr_ebut_code_clean(p_code);
  v_before text;
begin
  select * into p from public.myr_products where id = p_product_id and deleted_at is null for update;
  if not found then return jsonb_build_object('ok', false, 'code', 'NOT_FOUND'); end if;
  if not coalesce((public.myr_admin_product_can(p) ->> 'stock')::boolean, false) then
    return jsonb_build_object('ok', false, 'code', 'WRONG_STATUS', 'status', p.status);
  end if;
  if v_code is not null and not public.myr_ebut_code_ok(v_code) then return jsonb_build_object('ok', false, 'code', 'BAD_EBUT_CODE'); end if;
  v_before := public.myr_product_ebut_code(p);
  if v_code is not distinct from v_before then return jsonb_build_object('ok', false, 'code', 'NO_CHANGE'); end if;
  update public.myr_products set ebut_goods_code = v_code where id = p.id returning * into p;
  perform public.myr_admin_log('product', p.id, 'ebut_code', jsonb_build_object('before', v_before, 'after', public.myr_product_ebut_code(p)), p_admin);
  -- 재고 잠금 · 버튼은 화면이 상세(console)를 다시 읽어 받는다
  return jsonb_build_object('ok', true, 'code', p.code, 'before', v_before, 'ebut_goods_code', public.myr_product_ebut_code(p));
end;
$$;
revoke all on function public.myr_app_admin_set_ebut_code(uuid, text, uuid) from public, anon, authenticated;
grant execute on function public.myr_app_admin_set_ebut_code(uuid, text, uuid) to service_role;
