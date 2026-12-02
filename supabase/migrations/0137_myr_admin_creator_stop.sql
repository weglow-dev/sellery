-- ============================================================
-- 0137 · MYR 운영 콘솔 크리에이터 정지 · 복구(docs/myr-admin-plan.md §3 · screens §5-3 · 작업 순서 5c)
--
--   크리에이터 상세 [정지] · [복구]를 연결한다. 운영 스크립트 myr-creators.mjs suspend · reactivate 를 대신한다(이 PR 에서 지운다).
--   정지의 효과는 이미 sellers.active 하나가 정한다 — 새 판정은 없다:
--     샵 노출 · 상품 카드 · 찜 · 공구 링크 · 장바구니 · 결제 만들기 · 결제 승인 = myr_product_visible(0099) · 크리에이터 콘솔 = sellerContext(suspended → /suspended)
--     운영 콘솔 = myr_seller_stopped(0135) · 대기 탭 · 정지 탭 · 판매 중 0.
--   바뀌지 않는 것(2026-12-02 결정): 이미 들어온 주문의 발송 · 환불 · 정산 · 지급(번 돈은 그대로 나간다 — 막을 땐 지급 보류) · 토스 셀러.
--
--   myr_app_admin_creator_stop(id, action, note, admin)   [정지] · [복구] — 허용 = 버튼과 같은 myr_admin_creator_can(stop · restore)
--                                        정지는 사유 필수(300자 · 운영만 봄) · 복구는 사유 없음(2026-12-02 결정 · 시안대로)
--                                        운영 처리 기록(0132 seller) stop(사유) · restore — 거부 BAD_ACTION · NOT_FOUND(MYR 크리에이터가 아님 — 셀러리 인플루언서 보호)
--                                        · WRONG_STATUS(+ stopped) · NOTE_REQUIRED
--   myr_admin_creator_can(s, toss_test) 0136 정의 → 정지 중에는 확인 완료 · 다시 입력 요청이 없다(2026-12-02 결정 A — 홈 "확인 대기" 숫자 · 대기 탭이
--                                        정지를 빼므로 버튼도 맞춘다 · 정지 중에는 크리에이터가 로그인하지 못해 고칠 수도 없다 · 확인 대기인 채 정지한 크리에이터의
--                                        지급은 복구 → 확인 뒤에 풀린다). RPC 허용도 같은 함수라 함께 막힌다(NOT_PENDING)
--   myr_app_seller_save_product          0099 정의 → 정지 확인을 myr_seller_stopped 로(값 그대로 · active 를 직접 읽던 곳 · 리뷰 2026-12-02)
--   myr_admin_note_ok(note)              운영 사유(다시 입력 요청 · 정지) — 있음 · 300자(공백만이면 없음). 0136 확인 RPC 와 정지 RPC 가 같이 쓴다
--   myr_app_admin_settle_info_check      0136 정의 → 사유 한도를 myr_admin_note_ok 로(값 그대로 · 리뷰 2026-12-02 — 같은 식이 두 RPC 에 생기지 않게)
--   myr_admin_creator_stop_info(s)       정지 안내(언제 · 사유) — 정지 중일 때 가장 최근 정지 기록 · 정지가 아니면 null
--                                        기록이 없으면(0137 이전 스크립트 정지) at · note 가 null
--   myr_app_admin_creator(id, now, toss_test)  0136 정의 + 'stop'(정지 안내)
--   모두 service_role 만(anon · authenticated EXECUTE 없음).
-- ============================================================

-- ── 0. 버튼 · 운영 사유 ──────────────────────────────────

-- 0136 정의 → 확인 완료 · 다시 입력 요청은 정지가 아닐 때만(정지 · 복구는 그대로)
create or replace function public.myr_admin_creator_can(s public.sellers, p_toss_test boolean default false)
returns jsonb
language sql
stable
set search_path = public
as $$
  select jsonb_build_object(
    'verify',  not public.myr_seller_stopped(s) and (public.myr_settle_reviewing(s) or (coalesce(p_toss_test, false) and public.myr_settle_toss_waiting(s))),
    'reject',  not public.myr_seller_stopped(s) and (public.myr_settle_reviewing(s) or public.myr_seller_settle_verified(s.myr_settle_status)),
    'stop',    not public.myr_seller_stopped(s),
    'restore', public.myr_seller_stopped(s))
$$;
revoke all on function public.myr_admin_creator_can(public.sellers, boolean) from public, anon, authenticated;

-- 운영이 적는 사유(다시 입력 요청 · 정지) — 공백을 걷어 내고 있으며 300자 이내. 크리에이터에게 보이는지와 상관없이 같은 한도
create or replace function public.myr_admin_note_ok(p_note text)
returns boolean
language sql
immutable
as $$
  select coalesce(nullif(btrim(p_note), '') is not null and char_length(btrim(p_note)) <= 300, false)
$$;
revoke all on function public.myr_admin_note_ok(text) from public, anon, authenticated;

-- 0136 정의 → 사유 한도는 myr_admin_note_ok(나머지 그대로)
create or replace function public.myr_app_admin_settle_info_check(p_seller uuid, p_decision text, p_submitted_at timestamptz, p_note text default null, p_admin uuid default null, p_toss_test boolean default false)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  s          public.sellers%rowtype;
  v_decision text := lower(btrim(coalesce(p_decision, '')));
  v_note     text := nullif(btrim(coalesce(p_note, '')), '');
  v_status   text;
begin
  if v_decision not in ('verify', 'reject') then return jsonb_build_object('ok', false, 'code', 'BAD_DECISION'); end if;
  select * into s from public.sellers where id = p_seller for update;
  if not found then return jsonb_build_object('ok', false, 'code', 'NOT_FOUND'); end if;
  -- 운영이 본 값 그대로인지 — 그사이 다시 저장했으면 거절(다시 목록을 보고 확인)
  if p_submitted_at is null or p_submitted_at is distinct from s.myr_settle_submitted_at then
    return jsonb_build_object('ok', false, 'code', 'STALE', 'submitted_at', s.myr_settle_submitted_at);
  end if;
  -- 0124: 토스 인증 대기(toss)도 운영이 직접 확인할 수 있었다 — 0136 부터는 테스트 키일 때만(시범운영은 개인사업자 본인인증 문자가 끝까지 오지 않는다)
  -- 0136: 버튼과 같은 판정(myr_admin_creator_can) — 확인 완료는 확인 대기(+ 테스트 키면 토스 인증 대기) · 다시 입력 요청은 확인 대기 · 확인 완료
  if not coalesce((public.myr_admin_creator_can(s, p_toss_test) ->> v_decision)::boolean, false) then
    return jsonb_build_object('ok', false, 'code', 'NOT_PENDING', 'status', s.myr_settle_status);
  end if;
  -- 0124: 토스에 반영할 할 일이 남았으면 확인 완료가 아니다 — 운영 콘솔(공용 approveSettleInfo)이 토스에 반영한 뒤 확인한다(이 RPC 를 바로 불러도 막힌다)
  if v_decision = 'verify' and public.myr_seller_toss_todo_open(s) then
    return jsonb_build_object('ok', false, 'code', 'TOSS_PENDING', 'toss_todo', s.myr_toss_todo);
  end if;
  -- 2026-11-20: 토스가 크리에이터 정보를 거절한 상태(myr_toss_creator_ask = fix)면 확인 완료가 아니다 — 수동 지급이면 토스가 틀렸다고 한 계좌로 이체하게 된다.
  --   승인 때 토스 반영이 거절되면 할 일은 비워지므로 TOSS_PENDING 으로는 막히지 않는다 → 운영 콘솔 [다시 입력 요청]
  if v_decision = 'verify' and public.myr_toss_creator_ask(s) = 'fix' then
    return jsonb_build_object('ok', false, 'code', 'TOSS_REJECTED', 'toss_error', s.toss_seller_error ->> 'code');
  end if;
  -- 0137: 사유 한도는 운영 사유 판정 하나(myr_admin_note_ok — 정지 사유와 같은 함수)
  if v_decision = 'reject' and not public.myr_admin_note_ok(v_note) then return jsonb_build_object('ok', false, 'code', 'NOTE_REQUIRED'); end if;
  -- 0124: 확인 완료여도 토스 셀러가 본인인증 전이면(승인 때 다시 등록) 토스 인증 대기 — myr_settle_verify_status
  v_status := case v_decision when 'verify' then public.myr_settle_verify_status(s) else 'rejected' end;
  update public.sellers
     set myr_settle_status = v_status,
         myr_settle_note = case v_decision when 'reject' then v_note else null end,
         myr_settle_checked_at = now(),
         myr_settle_checked_by = p_admin
   where id = s.id;
  -- 0136: 운영 처리 기록 — 확인 시각과 같은 시각(처리 이력에서 자동 줄 settle_checked 를 대신한다)
  perform public.myr_admin_log('seller', s.id, case v_decision when 'verify' then 'settle_verify' else 'settle_reject' end,
    case v_decision when 'verify' then jsonb_build_object('status', v_status) else jsonb_build_object('note', v_note) end, p_admin);
  return jsonb_build_object('ok', true, 'status', v_status);
end;
$$;
revoke all on function public.myr_app_admin_settle_info_check(uuid, text, timestamptz, text, uuid, boolean) from public, anon, authenticated;
grant execute on function public.myr_app_admin_settle_info_check(uuid, text, timestamptz, text, uuid, boolean) to service_role;

-- ── 1. 정지 안내 ─────────────────────────────────────────

-- 정지 중이면 가장 최근 정지 · 복구 기록이 정지일 때 그 기록(언제 · 사유). 복구가 더 늦으면(기록 밖에서 다시 정지) 기록 없음
create or replace function public.myr_admin_creator_stop_info(s public.sellers)
returns jsonb
language sql
stable
set search_path = public
as $$
  select case when public.myr_seller_stopped(s) then
           coalesce((select case when a.action = 'stop' then jsonb_build_object('at', a.created_at, 'note', a.detail ->> 'note') end
                       from public.myr_admin_actions a
                      where a.target_kind = 'seller' and a.target_id = s.id and a.action in ('stop', 'restore')
                      order by a.id desc limit 1),
                    jsonb_build_object('at', null, 'note', null))
         end
$$;
revoke all on function public.myr_admin_creator_stop_info(public.sellers) from public, anon, authenticated;

-- ── 2. 상세 응답 ─────────────────────────────────────────

-- 0136 정의 + 'stop'
create or replace function public.myr_app_admin_creator(p_id uuid, p_now timestamptz default now(), p_toss_test boolean default false)
returns jsonb
language plpgsql
stable
security definer set search_path = public
as $$
declare
  s public.sellers%rowtype;
begin
  select * into s from public.sellers where id = p_id;
  if not found or not public.myr_seller_is_creator(s) then return jsonb_build_object('ok', false, 'code', 'NOT_FOUND'); end if;
  return jsonb_build_object(
    'ok', true,
    'row', public.myr_admin_creator_row(s, p_toss_test),
    -- 사업자 · 정산 정보 — 크리에이터 콘솔과 같은 응답(가린 값만 · 원문은 [보기] 때 myr_app_admin_creator_reveal)
    -- 0136: 대표자 휴대폰 원문(ceo_phone — 크리에이터 콘솔 내 정보 폼용)은 뺀다
    'settle', public.myr_settle_info_json(s) - 'ceo_phone',
    'phone', public.myr_mask_phone(public.myr_seller_contact_phone(s)),
    'products', coalesce((select jsonb_agg(public.myr_admin_product_row(p, public.myr_product_open_revision(p.id), s, p_now) order by p.updated_at desc, p.created_at desc)
                            from public.myr_products p where p.seller_id = s.id and p.deleted_at is null), '[]'::jsonb),
    'log', public.myr_admin_creator_log(s),
    -- 0137: 정지 안내(정지가 아니면 null)
    'stop', public.myr_admin_creator_stop_info(s));
end;
$$;
revoke all on function public.myr_app_admin_creator(uuid, timestamptz, boolean) from public, anon, authenticated;
grant execute on function public.myr_app_admin_creator(uuid, timestamptz, boolean) to service_role;

-- ── 3. 정지 · 복구 ───────────────────────────────────────

create or replace function public.myr_app_admin_creator_stop(p_id uuid, p_action text, p_note text default null, p_admin uuid default null)
returns jsonb
language plpgsql
volatile
security definer set search_path = public
as $$
declare
  s        public.sellers%rowtype;
  v_action text := lower(btrim(coalesce(p_action, '')));
  v_note   text := nullif(btrim(coalesce(p_note, '')), '');
begin
  if v_action not in ('stop', 'restore') then return jsonb_build_object('ok', false, 'code', 'BAD_ACTION'); end if;
  select * into s from public.sellers where id = p_id for update;
  -- MYR 크리에이터만 — sellers 는 셀러리와 같이 쓰는 표라 셀러리 인플루언서의 active 를 여기서 바꾸지 않는다
  if not found or not public.myr_seller_is_creator(s) then return jsonb_build_object('ok', false, 'code', 'NOT_FOUND'); end if;
  -- 버튼과 같은 판정(정지는 정지가 아닐 때 · 복구는 정지일 때)
  if not coalesce((public.myr_admin_creator_can(s) ->> v_action)::boolean, false) then
    return jsonb_build_object('ok', false, 'code', 'WRONG_STATUS', 'stopped', public.myr_seller_stopped(s));
  end if;
  if v_action = 'stop' and not public.myr_admin_note_ok(v_note) then return jsonb_build_object('ok', false, 'code', 'NOTE_REQUIRED'); end if;
  update public.sellers set active = (v_action = 'restore') where id = s.id;
  perform public.myr_admin_log('seller', s.id, v_action, case when v_action = 'stop' then jsonb_build_object('note', v_note) else '{}'::jsonb end, p_admin);
  return jsonb_build_object('ok', true, 'stopped', v_action = 'stop');
end;
$$;
revoke all on function public.myr_app_admin_creator_stop(uuid, text, text, uuid) from public, anon, authenticated;
grant execute on function public.myr_app_admin_creator_stop(uuid, text, text, uuid) to service_role;

-- ── 4. 정지 판정 한 곳으로 ───────────────────────────────

-- 0099 정의 → 정지된 크리에이터는 상품을 저장할 수 없다 — active 를 직접 읽지 않고 myr_seller_stopped(값 그대로 · 나머지 그대로)
create or replace function public.myr_app_seller_save_product(p_seller uuid, p_id uuid, p_payload jsonb, p_submit boolean)
returns jsonb
language plpgsql
volatile
security definer set search_path = public
as $$
declare
  p        public.myr_products%rowtype;
  r        jsonb;
  f        jsonb;
  v_status text;
begin
  -- 대상 — 새 상품이거나 내 상품 중 draft · rejected (판매 중 수정은 myr_app_seller_submit_revision)
  if p_id is not null then
    select * into p from public.myr_products where id = p_id and seller_id = p_seller and deleted_at is null for update;
    if not found then return jsonb_build_object('ok', false, 'code', 'NOT_FOUND'); end if;
    if not public.myr_product_status_editable(p.status) then return jsonb_build_object('ok', false, 'code', 'NOT_EDITABLE', 'status', p.status); end if;
  elsif not exists (select 1 from public.sellers s where s.id = p_seller and not public.myr_seller_stopped(s)) then
    return jsonb_build_object('ok', false, 'code', 'NOT_FOUND');
  end if;

  r := public.myr_product_fields(p_seller, p_payload, p_submit);
  if not (r ->> 'ok')::boolean then return r; end if;
  f := r -> 'fields';
  v_status := case when p_submit then 'pending' when p_id is null then 'draft' else p.status end;

  if p_id is null then
    insert into public.myr_products (seller_id, category, name, price, status, submitted_at)
    values (p_seller, f ->> 'category', f ->> 'name', (f ->> 'price')::integer, v_status, now())
    returning * into p;
  end if;
  perform public.myr_product_apply_fields(p.id, f);
  if p_id is not null then
    update public.myr_products
       set status = v_status,
           submitted_at = case when p_submit then now() else submitted_at end,
           reject_reason = case when p_submit then null else reject_reason end,
           reject_items = case when p_submit then '[]'::jsonb else reject_items end,
           reviewed_at = case when p_submit then null else reviewed_at end
     where id = p.id;
  end if;
  select * into p from public.myr_products where id = p.id;

  return jsonb_build_object('ok', true, 'id', p.id, 'code', p.code, 'status', p.status);
end;
$$;
revoke all on function public.myr_app_seller_save_product(uuid, uuid, jsonb, boolean) from public, anon, authenticated;
grant execute on function public.myr_app_seller_save_product(uuid, uuid, jsonb, boolean) to service_role;
