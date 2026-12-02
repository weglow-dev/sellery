-- ============================================================
-- 0136 · MYR 운영 콘솔 사업자 · 정산 정보 확인 완료 · 다시 입력 요청(docs/myr-admin-plan.md §3 · screens §5-3 · 작업 순서 5b)
--
--   크리에이터 상세 [확인 완료] · [다시 입력 요청]을 연결한다. 운영 스크립트 myr-creators.mjs settle-info · settle-verify · settle-reject 와
--   크리에이터 콘솔 운영 API /api/ops/settle 을 대신한다(이 PR 에서 지운다). 확인 완료는 공용 approveSettleInfo(토스 할 일이 있으면 반영 뒤 확인).
--   버튼 표시(0135 console.can)와 RPC 허용이 같은 함수 하나(myr_admin_creator_can)를 쓴다.
--
--   myr_settle_toss_waiting(s)           토스 인증 대기(상태 toss — 운영 확인은 끝났고 크리에이터 토스 본인인증 차례)
--   myr_settle_toss_done(s)              0124 정의 → 상태 비교는 myr_settle_toss_waiting(값 그대로)
--   myr_admin_creator_can(s, toss_test)  0135 정의 → verify = 확인 대기 · 또는 테스트 키(p_toss_test)일 때 토스 인증 대기(2026-12-02 결정 —
--                                        시범운영 테스트 키는 개인사업자 본인인증 문자가 오지 않아 운영이 확인 완료 · 라이브 키면 크리에이터 본인인증으로만)
--                                        · reject = 확인 대기 · 확인 완료(확인 뒤 문제를 찾았을 때 되돌리는 길) · stop · restore 그대로
--   myr_admin_creator_console · _row · myr_app_admin_creators · myr_app_admin_creator   0135 정의 + p_toss_test 를 버튼까지 넘긴다(반환 모양 그대로)
--   myr_app_admin_creator(id, now, toss_test)  0135 정의 → 사업자 · 정산 정보에서 대표자 휴대폰 원문(ceo_phone)을 뺀다(가린 값만 원칙 · 리뷰 2026-12-02)
--   myr_admin_creator_log(s)             0135 정의 → 운영 콘솔이 처리한 확인은 운영 처리 기록 한 줄로(자동 줄 settle_checked 를 뺀다)
--   myr_app_admin_settle_info_check(seller, decision, at, note, admin, toss_test)  0124 정의 → 허용 = myr_admin_creator_can · 운영 처리 기록 settle_verify(상태) · settle_reject(사유)
--                                        거부 그대로: BAD_DECISION · NOT_FOUND · STALE(+ submitted_at) · NOT_PENDING(+ status) · TOSS_PENDING · TOSS_REJECTED · NOTE_REQUIRED
--   myr_app_admin_settle_infos(status)  지운다 — 사업자번호 · 계좌번호 원문을 열람 기록 없이 돌려주던 목록(0085 · 0124). 쓰던 곳은 스크립트 settle-info 하나였고,
--                                        운영 원문은 크리에이터 상세 [보기] 한 칸씩 + 열람 기록(0135 myr_app_admin_creator_reveal)으로만 준다.
--   p_toss_test 는 운영 콘솔 서버가 지급대행 키(test_sk_)로 정해 넘긴다(브라우저가 정하지 않는다) · 기본 false — 병합 전 운영 코드(인자 다섯)도 그대로.
--   모두 service_role 만(anon · authenticated EXECUTE 없음).
-- ============================================================

-- ── 1. 판정 ─────────────────────────────────────────────

create or replace function public.myr_settle_toss_waiting(s public.sellers)
returns boolean
language sql
immutable
as $$
  select coalesce(s.myr_settle_status = 'toss', false)
$$;
revoke all on function public.myr_settle_toss_waiting(public.sellers) from public, anon, authenticated;

-- 0124 정의 → 상태 비교는 myr_settle_toss_waiting(값 그대로)
create or replace function public.myr_settle_toss_done(s public.sellers)
returns boolean
language sql
stable
set search_path to 'public'
as $$
  select public.myr_settle_toss_waiting(s) and public.myr_toss_verified(s) and public.myr_toss_creator_ask(s) is distinct from 'fix'
$$;
revoke all on function public.myr_settle_toss_done(public.sellers) from public, anon, authenticated;

-- 0135 정의 → 확인 완료 · 다시 입력 요청 범위(인자가 늘어 다시 만든다)
drop function if exists public.myr_admin_creator_can(public.sellers);
create or replace function public.myr_admin_creator_can(s public.sellers, p_toss_test boolean default false)
returns jsonb
language sql
stable
set search_path = public
as $$
  select jsonb_build_object(
    'verify',  public.myr_settle_reviewing(s) or (coalesce(p_toss_test, false) and public.myr_settle_toss_waiting(s)),
    'reject',  public.myr_settle_reviewing(s) or public.myr_seller_settle_verified(s.myr_settle_status),
    'stop',    not public.myr_seller_stopped(s),
    'restore', public.myr_seller_stopped(s))
$$;
revoke all on function public.myr_admin_creator_can(public.sellers, boolean) from public, anon, authenticated;

-- ── 2. 목록 · 상세 — 0135 정의 + p_toss_test(반환 모양 그대로 · 인자가 늘어 다시 만든다) ──

drop function if exists public.myr_admin_creator_console(public.sellers);
create or replace function public.myr_admin_creator_console(s public.sellers, p_toss_test boolean default false)
returns jsonb
language sql
stable
set search_path = public
as $$
  select jsonb_build_object(
    'waiting', public.myr_admin_creator_waiting(s),
    'stopped', public.myr_seller_stopped(s),
    'settle', s.myr_settle_status,
    'toss', public.myr_toss_card_state(s),
    'toss_ask', public.myr_toss_creator_ask(s),
    'toss_ready', public.myr_toss_ready(s),
    'reauth', public.myr_toss_reauth_pending(s),
    -- 판매 중 = 샵에 보이는 상품(myr_product_visible — 판매 중 + 크리에이터 활성) · 정지면 0(정지 안내 "판매 중인 상품이 모두 내려가요"와 같게)
    'live', (select count(*) from public.myr_products p where p.seller_id = s.id and public.myr_product_visible(p, s)),
    'total', (select count(*) from public.myr_products p where p.seller_id = s.id and p.deleted_at is null),
    'can', public.myr_admin_creator_can(s, p_toss_test))
$$;
revoke all on function public.myr_admin_creator_console(public.sellers, boolean) from public, anon, authenticated;

drop function if exists public.myr_admin_creator_row(public.sellers);
create or replace function public.myr_admin_creator_row(s public.sellers, p_toss_test boolean default false)
returns jsonb
language sql
stable
set search_path = public
as $$
  select jsonb_build_object(
    'id', s.id, 'name', s.name, 'handle', s.handle, 'platform', s.platform, 'avatar_url', s.avatar_url,
    'joined_at', public.myr_seller_joined_at(s),
    'has_account', s.user_id is not null,
    'console', public.myr_admin_creator_console(s, p_toss_test))
$$;
revoke all on function public.myr_admin_creator_row(public.sellers, boolean) from public, anon, authenticated;

-- 0135 정의 → 운영 콘솔이 처리한 확인은 운영 처리 기록 한 줄로
create or replace function public.myr_admin_creator_log(s public.sellers)
returns jsonb
language sql
stable
set search_path = public
as $$
  select coalesce(jsonb_agg(jsonb_build_object('at', e.at, 'by', e.by, 'action', e.action, 'detail', e.detail) order by e.at, e.ord, e.seq), '[]'::jsonb)
    from (
      -- 가입 — 초대로 가입했으면 초대를 쓴 시각(목록 줄 joined_at 과 같은 함수)
      select public.myr_seller_joined_at(s) as at, 1 as ord, 0::bigint as seq, 'auto' as by,
             case when public.myr_seller_invited_at(s) is not null then 'joined_invite' else 'joined' end as action, '{}'::jsonb as detail
      union all
      select s.myr_settle_submitted_at, 1, 0, 'auto', 'settle_submit', '{}'::jsonb
      union all
      -- 확인 시각 — 운영 콘솔이 처리했으면(운영 처리 기록 settle_verify · settle_reject · 0136) 그 기록이 보여 주므로 뺀다(스크립트로 처리한 예전 확인만 자동 줄)
      select s.myr_settle_checked_at, 1, 0, 'auto', 'settle_checked', jsonb_build_object('status', s.myr_settle_status)
       where not exists (select 1 from public.myr_admin_actions a where a.target_kind = 'seller' and a.target_id = s.id
                           and a.action in ('settle_verify', 'settle_reject') and a.created_at = s.myr_settle_checked_at)
      union all
      select a.created_at, 2, a.id, 'operator', a.action, a.detail
        from public.myr_admin_actions a where a.target_kind = 'seller' and a.target_id = s.id
    ) e
   where e.at is not null
$$;
revoke all on function public.myr_admin_creator_log(public.sellers) from public, anon, authenticated;

drop function if exists public.myr_app_admin_creators(text);
create or replace function public.myr_app_admin_creators(p_tab text default 'all', p_toss_test boolean default false)
returns jsonb
language plpgsql
stable
security definer set search_path = public
as $$
declare
  v_tab  text := lower(btrim(coalesce(p_tab, 'all')));
  v_tabs jsonb;
  v_rows jsonb;
begin
  if v_tab not in ('all', 'wait', 'stopped') then return jsonb_build_object('ok', false, 'code', 'BAD_TAB'); end if;
  -- 대기 판정은 크리에이터마다 한 번 — 탭 숫자 · 필터가 같이 쓴다
  with c as materialized (
         select s as srow, public.myr_admin_creator_waiting(s) as waiting, public.myr_seller_stopped(s) as stopped, public.myr_seller_joined_at(s) as joined
           from public.sellers s where public.myr_seller_is_creator(s))
  select jsonb_build_object('all', count(*), 'wait', count(*) filter (where c.waiting), 'stopped', count(*) filter (where c.stopped)),
         coalesce(jsonb_agg(public.myr_admin_creator_row(c.srow, p_toss_test) order by c.waiting desc, c.joined desc, (c.srow).id)
                    filter (where v_tab = 'all' or (v_tab = 'wait' and c.waiting) or (v_tab = 'stopped' and c.stopped)), '[]'::jsonb)
    into v_tabs, v_rows
    from c;
  return jsonb_build_object('ok', true, 'tabs', v_tabs, 'rows', v_rows);
end;
$$;
revoke all on function public.myr_app_admin_creators(text, boolean) from public, anon, authenticated;
grant execute on function public.myr_app_admin_creators(text, boolean) to service_role;

drop function if exists public.myr_app_admin_creator(uuid, timestamptz);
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
    -- 0136: 대표자 휴대폰 원문(ceo_phone — 크리에이터 콘솔 내 정보 폼용)은 뺀다(0135 는 통째로 실어 브라우저까지 원문이 갔다 · 화면은 쓰지 않는다)
    'settle', public.myr_settle_info_json(s) - 'ceo_phone',
    'phone', public.myr_mask_phone(public.myr_seller_contact_phone(s)),
    'products', coalesce((select jsonb_agg(public.myr_admin_product_row(p, public.myr_product_open_revision(p.id), s, p_now) order by p.updated_at desc, p.created_at desc)
                            from public.myr_products p where p.seller_id = s.id and p.deleted_at is null), '[]'::jsonb),
    'log', public.myr_admin_creator_log(s));
end;
$$;
revoke all on function public.myr_app_admin_creator(uuid, timestamptz, boolean) from public, anon, authenticated;
grant execute on function public.myr_app_admin_creator(uuid, timestamptz, boolean) to service_role;

-- ── 3. 확인 완료 · 다시 입력 요청 ─────────────────────────

-- 0124 정의 → 허용 = myr_admin_creator_can · 운영 처리 기록(인자가 늘어 다시 만든다)
drop function if exists public.myr_app_admin_settle_info_check(uuid, text, timestamptz, text, uuid);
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
  if v_decision = 'reject' and (v_note is null or char_length(v_note) > 300) then return jsonb_build_object('ok', false, 'code', 'NOTE_REQUIRED'); end if;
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

-- ── 원문 목록 RPC 삭제(열람 기록 없는 원문 — 0135 [보기]로 대신) ─────────────
drop function if exists public.myr_app_admin_settle_infos(text);
