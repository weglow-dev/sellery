-- ============================================================
-- 0135 · MYR 운영 콘솔 크리에이터 읽기 — 목록 · 상세 · 홈/메뉴 숫자 · 개인정보 [보기] 열람 기록(docs/myr-admin-plan.md §3 · screens §5-2 · §5-3 · 작업 순서 5a)
--
--   운영 콘솔(apps/myr-admin) 크리에이터 화면을 목 데이터에서 실데이터로. 판정은 여기서 하고 화면은 응답 값만 글자로 바꾼다(백엔드 원칙 1).
--   사업자 정보 확인 완료 · 다시 입력 요청(5b) · 정지 · 복구(5c)는 다음 단계 — 버튼 판정(myr_admin_creator_can)은 여기서 만들고 그때 RPC 허용도 같은 함수로.
--   사업자 · 정산 정보는 크리에이터 콘솔과 같은 응답(0126 myr_settle_info_json — 가림 · 토스 상태 · 크리에이터가 할 일 · 보류 이유)을 그대로 싣는다.
--
--   판정
--   myr_seller_stopped(s)               정지한 크리에이터(sellers.active = false · NOT NULL) — 대기 탭 · 버튼 · 정지 탭 · 홈 숫자가 같이 쓴다(5c 정지 · 복구도)
--   myr_seller_invited_at(s)            초대를 쓴 첫 시각(초대로 가입하지 않았으면 null) — 크리에이터 판정 · 가입일 · 처리 이력 "초대 링크로 가입"이 같이 쓴다
--   myr_invite_requested(i)             새 초대 요청 — 만료된 링크에서 요청했고 · 가입 전이고 · 그 뒤 같은 이메일로 다시 초대한 적이 없다(0119 목록 안의 식을 꺼냈다)
--   myr_app_admin_invite_list(state, limit)  0119 정의 → requested 는 myr_invite_requested(반환 모양 그대로)
--   myr_seller_joined_at(s)             가입일 — 초대로 가입했으면 초대를 쓴 시각 · 아니면 행이 만들어진 시각. 목록 정렬 · 줄 가입일 · 처리 이력 "가입"이 같이 쓴다
--   myr_seller_is_creator(s)             MYR 크리에이터 — MYR 상품이 있거나 · 초대로 가입했거나(myr_invite_list_state used) · MYR 사업자 정보를 낸 적이 있다.
--                                        sellers 는 셀러리와 같이 쓰는 표라 셀러리 인플루언서를 뺀다
--   myr_admin_creator_waiting(s)         대기 탭 — 정지가 아니고 사업자 · 정산 정보 확인 전이거나 토스로 지급 가능 전(myr_toss_ready)
--   myr_admin_creator_can(s)             운영 버튼 — verify · reject(확인 대기 · 5b) · stop · restore(5c)
--   myr_admin_creator_console(s)         탭 · 사업자 정보 상태 · 토스 카드 상태 · 크리에이터가 토스에서 할 일 · 재인증 · 상품 수(판매 중 = 샵에 보이는 myr_product_visible) · 버튼 — 목록 · 상세가 같이
--
--   응답
--   myr_admin_creator_row(s)             목록 줄 — 이름 · 핸들 · 채널 · 아바타 · 가입일 · 계정 연결 · console
--   myr_admin_creator_log(s)             처리 이력 — 가입 · 사업자 정보 제출 · 확인/다시 입력 요청 시각 + 운영 처리 기록(0132 seller) · 오래된 것부터
--   myr_app_admin_creators(tab)          목록 + 탭 숫자(전체 · 대기 · 정지) — 거부: BAD_TAB
--   myr_app_admin_creator(id)            상세 — 사업자 정보(myr_settle_info_json) · 연락처 가림(myr_mask_phone) · 상품(0129 myr_admin_product_row) · 처리 이력 — 거부: NOT_FOUND
--   myr_app_admin_creator_reveal(id, kind, admin)  연락처 · 사업자등록번호 · 정산 계좌번호 원문 [보기] — 운영 처리 기록에 view_phone · view_biz_no · view_account — 거부: BAD_KIND · NOT_FOUND
--   myr_app_admin_creator_counts()       홈 · 메뉴 숫자 — 사업자 정보 확인 대기 · 토스 인증 대기 · 새 초대 요청
--   모두 service_role 만(anon · authenticated EXECUTE 없음).
-- ============================================================

-- ── 1. 판정 ─────────────────────────────────────────────

create or replace function public.myr_seller_stopped(s public.sellers)
returns boolean
language sql
immutable
as $$
  select not s.active
$$;
revoke all on function public.myr_seller_stopped(public.sellers) from public, anon, authenticated;

create or replace function public.myr_seller_invited_at(s public.sellers)
returns timestamptz
language sql
stable
set search_path = public
as $$
  select min(i.used_at) from public.myr_invites i where i.seller_id = s.id and public.myr_invite_list_state(i) = 'used'
$$;
revoke all on function public.myr_seller_invited_at(public.sellers) from public, anon, authenticated;

create or replace function public.myr_invite_requested(i public.myr_invites)
returns boolean
language sql
stable
set search_path = public
as $$
  select i.requested_at is not null and public.myr_invite_list_state(i) <> 'used'
     and not exists (select 1 from public.myr_invites n where n.email = i.email and n.created_at > i.created_at)
$$;
revoke all on function public.myr_invite_requested(public.myr_invites) from public, anon, authenticated;

-- 0119 정의 → 새 초대 요청은 myr_invite_requested(반환 모양 그대로)
create or replace function public.myr_app_admin_invite_list(p_state text default null, p_limit integer default 100)
returns jsonb
language sql
stable
security definer set search_path = public
as $$
  select coalesce(jsonb_agg(t.r order by (t.r ->> 'created_at') desc), '[]'::jsonb)
    from (
      select jsonb_build_object(
               'id', i.id, 'email', i.email, 'invited_by', i.invited_by, 'created_at', i.created_at, 'expires_at', i.expires_at,
               'used_at', i.used_at, 'revoked_at', i.revoked_at, 'revoked_reason', i.revoked_reason,
               'requested_at', i.requested_at, 'request_count', i.request_count,
               'state', public.myr_invite_list_state(i),
               'seller', case when s.id is null then null else jsonb_build_object('id', s.id, 'name', s.name, 'handle', s.handle) end
             ) as r
        from public.myr_invites i
        left join public.sellers s on s.id = i.seller_id
       where case coalesce(p_state, '')
               when '' then true
               when 'pending' then public.myr_invite_list_state(i) = 'pending'
               when 'used' then public.myr_invite_list_state(i) = 'used'
               when 'expired' then public.myr_invite_list_state(i) = 'expired'
               when 'revoked' then public.myr_invite_list_state(i) = 'revoked'
               -- 새 초대 요청 — 요청 뒤에 다시 초대한 적이 없는 것(같은 이메일의 더 새 초대가 없음)
               when 'requested' then public.myr_invite_requested(i)
               else false
             end
       order by i.created_at desc
       limit greatest(coalesce(p_limit, 100), 1)
    ) t
$$;
revoke all on function public.myr_app_admin_invite_list(text, integer) from public, anon, authenticated;
grant execute on function public.myr_app_admin_invite_list(text, integer) to service_role;

create or replace function public.myr_seller_joined_at(s public.sellers)
returns timestamptz
language sql
stable
set search_path = public
as $$
  select coalesce(public.myr_seller_invited_at(s), s.created_at)
$$;
revoke all on function public.myr_seller_joined_at(public.sellers) from public, anon, authenticated;

create or replace function public.myr_seller_is_creator(s public.sellers)
returns boolean
language sql
stable
set search_path = public
as $$
  select s.myr_settle_submitted_at is not null
      or exists (select 1 from public.myr_products p where p.seller_id = s.id)
      or public.myr_seller_invited_at(s) is not null
$$;
revoke all on function public.myr_seller_is_creator(public.sellers) from public, anon, authenticated;

create or replace function public.myr_admin_creator_waiting(s public.sellers)
returns boolean
language sql
stable
set search_path = public
as $$
  select not public.myr_seller_stopped(s) and not (public.myr_seller_settle_verified(s.myr_settle_status) and public.myr_toss_ready(s))
$$;
revoke all on function public.myr_admin_creator_waiting(public.sellers) from public, anon, authenticated;

create or replace function public.myr_admin_creator_can(s public.sellers)
returns jsonb
language sql
stable
set search_path = public
as $$
  select jsonb_build_object(
    'verify',  public.myr_settle_reviewing(s),
    'reject',  public.myr_settle_reviewing(s),
    'stop',    not public.myr_seller_stopped(s),
    'restore', public.myr_seller_stopped(s))
$$;
revoke all on function public.myr_admin_creator_can(public.sellers) from public, anon, authenticated;

create or replace function public.myr_admin_creator_console(s public.sellers)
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
    'can', public.myr_admin_creator_can(s))
$$;
revoke all on function public.myr_admin_creator_console(public.sellers) from public, anon, authenticated;

-- ── 2. 응답 ─────────────────────────────────────────────

create or replace function public.myr_admin_creator_row(s public.sellers)
returns jsonb
language sql
stable
set search_path = public
as $$
  select jsonb_build_object(
    'id', s.id, 'name', s.name, 'handle', s.handle, 'platform', s.platform, 'avatar_url', s.avatar_url,
    'joined_at', public.myr_seller_joined_at(s),
    'has_account', s.user_id is not null,
    'console', public.myr_admin_creator_console(s))
$$;
revoke all on function public.myr_admin_creator_row(public.sellers) from public, anon, authenticated;

-- 처리 이력 — 시각 칸(가입 · 제출 · 확인)과 운영 처리 기록(0132 seller)을 합친다. 같은 시각이면 자동 먼저 · 운영 기록끼리는 쓴 순서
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
      select s.myr_settle_checked_at, 1, 0, 'auto', 'settle_checked', jsonb_build_object('status', s.myr_settle_status)
      union all
      select a.created_at, 2, a.id, 'operator', a.action, a.detail
        from public.myr_admin_actions a where a.target_kind = 'seller' and a.target_id = s.id
    ) e
   where e.at is not null
$$;
revoke all on function public.myr_admin_creator_log(public.sellers) from public, anon, authenticated;

create or replace function public.myr_app_admin_creators(p_tab text default 'all')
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
         coalesce(jsonb_agg(public.myr_admin_creator_row(c.srow) order by c.waiting desc, c.joined desc, (c.srow).id)
                    filter (where v_tab = 'all' or (v_tab = 'wait' and c.waiting) or (v_tab = 'stopped' and c.stopped)), '[]'::jsonb)
    into v_tabs, v_rows
    from c;
  return jsonb_build_object('ok', true, 'tabs', v_tabs, 'rows', v_rows);
end;
$$;
revoke all on function public.myr_app_admin_creators(text) from public, anon, authenticated;
grant execute on function public.myr_app_admin_creators(text) to service_role;

create or replace function public.myr_app_admin_creator(p_id uuid, p_now timestamptz default now())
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
    'row', public.myr_admin_creator_row(s),
    -- 사업자 · 정산 정보 — 크리에이터 콘솔과 같은 응답(가린 값만 · 원문은 [보기] 때 myr_app_admin_creator_reveal)
    'settle', public.myr_settle_info_json(s),
    'phone', public.myr_mask_phone(public.myr_seller_contact_phone(s)),
    'products', coalesce((select jsonb_agg(public.myr_admin_product_row(p, public.myr_product_open_revision(p.id), s, p_now) order by p.updated_at desc, p.created_at desc)
                            from public.myr_products p where p.seller_id = s.id and p.deleted_at is null), '[]'::jsonb),
    'log', public.myr_admin_creator_log(s));
end;
$$;
revoke all on function public.myr_app_admin_creator(uuid, timestamptz) from public, anon, authenticated;
grant execute on function public.myr_app_admin_creator(uuid, timestamptz) to service_role;

-- 개인정보 원문 — 운영자가 [보기]를 누를 때만 · 한 칸씩 · 열람은 운영 처리 기록에 남는다
create or replace function public.myr_app_admin_creator_reveal(p_id uuid, p_kind text, p_admin uuid default null)
returns jsonb
language plpgsql
volatile
security definer set search_path = public
as $$
declare
  s      public.sellers%rowtype;
  v_kind text := lower(btrim(coalesce(p_kind, '')));
  v_val  text;
begin
  if v_kind not in ('phone', 'biz_no', 'account') then return jsonb_build_object('ok', false, 'code', 'BAD_KIND'); end if;
  select * into s from public.sellers where id = p_id;
  if not found or not public.myr_seller_is_creator(s) then return jsonb_build_object('ok', false, 'code', 'NOT_FOUND'); end if;
  v_val := case v_kind
             when 'phone' then public.myr_seller_contact_phone(s)
             when 'biz_no' then s.biz_no
             -- 계좌번호만 — 은행 · 예금주는 가린 값에도 보인다(화면이 가린 값과 같은 모양으로 끼워 넣는다)
             else nullif(btrim(coalesce(s.bank_info ->> 'account', '')), '')
           end;
  perform public.myr_admin_log('seller', s.id, 'view_' || v_kind, '{}'::jsonb, p_admin);
  return jsonb_build_object('ok', true, 'value', v_val);
end;
$$;
revoke all on function public.myr_app_admin_creator_reveal(uuid, text, uuid) from public, anon, authenticated;
grant execute on function public.myr_app_admin_creator_reveal(uuid, text, uuid) to service_role;

create or replace function public.myr_app_admin_creator_counts()
returns jsonb
language sql
stable
security definer set search_path = public
as $$
  select jsonb_build_object(
    'settle_wait', count(*) filter (where not public.myr_seller_stopped(s) and public.myr_settle_reviewing(s)),
    'toss_wait', count(*) filter (where not public.myr_seller_stopped(s) and public.myr_toss_creator_ask(s) in ('auth', 'kyc')),
    -- 새 초대 요청 — 목록 JSON 을 만들지 않고 센다(목록 'requested' 와 같은 함수 · 잘림 없음)
    'invite_ask', (select count(*) from public.myr_invites i where public.myr_invite_requested(i)))
    from public.sellers s
   where public.myr_seller_is_creator(s)
$$;
revoke all on function public.myr_app_admin_creator_counts() from public, anon, authenticated;
grant execute on function public.myr_app_admin_creator_counts() to service_role;
