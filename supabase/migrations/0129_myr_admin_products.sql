-- ============================================================
-- 0129 · MYR 운영 콘솔 상품 읽기 — 목록 · 상세 · 홈/메뉴 숫자(docs/myr-admin-plan.md §2 · 화면 docs/myr-admin-screens.md §4)
--
--   운영 콘솔(apps/myr-admin) 상품 화면(목록 · 상품 관리 · 신규 심사 · 수정 심사)을 목 데이터에서 실데이터로 바꾼다. 쓰기(승인 · 반려 · 일시중지 …)는 다음 단계.
--   화면은 아래 응답의 판정 값(console)을 그대로 쓴다 — 탭 · 줄 종류 · 기다린 날 · 버튼 표시 조건을 TS 로 다시 계산하지 않는다(백엔드 원칙 1).
--
--   myr_days_since(at, now)                   그 시각부터 지난 날 수(한국 날짜 차이 · 오늘 0) — 심사 N일째 · N일 전 승인
--   myr_review_day(at, now)                   심사 N일차(제출한 날이 1일차 = 지난 날 수 + 1) — 크리에이터 콘솔 "심사 N일차" · "수정 심사 N일차"(화면 계산 reviewDay 를 대신)
--   myr_product_sold_out_live(p)              판매 중인데 품절 — 품절 칩 · 재고 빨강(운영 콘솔 · 크리에이터 콘솔 상태 묶음이 같이 쓴다 · 화면 계산 isSoldOut 을 대신)
--   myr_product_ebut_code(p)                  이벗 상품코드(앞뒤 공백을 뺀 값 · 비었으면 null) — 재고 수정 잠금(console stock_locked) · 상품 행이 같이 쓴다
--   myr_product_was_approved(p)               승인된 적 있는 상품(판매 중 · 일시중지 · 판매 종료 · 삭제 제외) — 제조 원장이 있어야 하는 상품(원장 미입력 목록 myr_mfg_pending ·
--                                             상품 관리) · 재고를 보여 주는 상품(심사 전에는 재고가 없다 — 표의 stock 0 은 "아직 안 넣음")이 같이 쓴다
--   myr_admin_product_console(p, rv)          운영 콘솔 상품 상태 묶음 — 탭 · 탭 숫자 · 줄 종류(신규 · 수정 · 그 밖) · 기다림 · 처리 시각 · 버튼 · 재고 잠금(크리에이터 콘솔 myr_seller_product_console 의 운영 판)
--   myr_admin_product_row(p, rv, s)           목록 · 상세가 같이 쓰는 행(상품 · 크리에이터 · 남은 재고 · 품절 · 이벗 코드 · 진행 중 공구 할인율 · 수정본 요약 · console)
--   myr_app_admin_products(tab, now)          목록 — { ok, tabs{review,live,ended}, rows } · 정렬은 서버(심사: 기다리는 것 먼저 · 오래 기다린 순 · 반려 아래 / 판매 중: 일시중지 아래). 거부: BAD_TAB
--   myr_app_admin_product(id)                 상세 — { ok, product(샵 상세 본문 · myr_seller_product_json), row, revision(열린 수정본 본문 fields), revisions(지난 수정 심사), ledger(원장 요약 · 갚은 비율 myr_mfg_repaid_pct) }. 거부: NOT_FOUND
--   myr_app_admin_product_counts()            홈 · 메뉴 숫자 — 신규 심사 · 수정 심사 · 판매 중
--   크리에이터 콘솔(0116 다시 정의) — myr_seller_product_console 에 sold_out_live · myr_app_seller_products 행에 review_day(상품 · 수정본)
--   모두 service_role 만(운영 콘솔 서버가 운영자 세션을 확인한 뒤 부른다 · anon · authenticated EXECUTE 없음).
-- ============================================================

-- ── 1. 판정 ─────────────────────────────────────────────

create or replace function public.myr_days_since(p_at timestamptz, p_now timestamptz default now())
returns integer
language sql
stable
as $$
  select case when p_at is null then null else greatest(public.myr_kst_date(p_now) - public.myr_kst_date(p_at), 0) end
$$;
revoke all on function public.myr_days_since(timestamptz, timestamptz) from public, anon, authenticated;

create or replace function public.myr_review_day(p_at timestamptz, p_now timestamptz default now())
returns integer
language sql
stable
as $$
  select public.myr_days_since(p_at, p_now) + 1
$$;
revoke all on function public.myr_review_day(timestamptz, timestamptz) from public, anon, authenticated;

create or replace function public.myr_product_sold_out_live(p public.myr_products)
returns boolean
language sql
stable
as $$
  select public.myr_product_listed(p) and public.myr_product_sold_out(p)
$$;
revoke all on function public.myr_product_sold_out_live(public.myr_products) from public, anon, authenticated;

create or replace function public.myr_product_ebut_code(p public.myr_products)
returns text
language sql
immutable
as $$
  select nullif(btrim(coalesce(p.ebut_goods_code, '')), '')
$$;
revoke all on function public.myr_product_ebut_code(public.myr_products) from public, anon, authenticated;

create or replace function public.myr_product_was_approved(p public.myr_products)
returns boolean
language sql
stable
as $$
  select p.deleted_at is null and (public.myr_product_status_approved(p.status) or p.status = 'ended')
$$;
revoke all on function public.myr_product_was_approved(public.myr_products) from public, anon, authenticated;

-- 0114 정의 → 원장이 있어야 하는 상품은 myr_product_was_approved · 반환 모양 그대로
create or replace function public.myr_mfg_pending()
returns jsonb
language sql
stable
security definer set search_path = public
as $$
  select jsonb_build_object(
    'held', coalesce((select jsonb_agg(jsonb_build_object('product', jsonb_build_object('id', p.id, 'code', p.code, 'name', p.name),
                                                          'seller', jsonb_build_object('name', s.name, 'handle', s.handle),
                                                          'months', h.months, 'settle', h.settle) order by p.code)
                        from (select r.product_id, jsonb_agg(to_char(u.month, 'YYYY-MM') order by u.month) as months, sum(r.settle)::integer as settle
                                from public.myr_settlement_rows r join public.myr_settlement_runs u on u.id = r.run_id
                               where public.myr_settlement_row_held(r) group by r.product_id) h
                        join public.myr_products p on p.id = h.product_id
                        join public.sellers s on s.id = p.seller_id), '[]'::jsonb),
    'no_ledger', coalesce((select jsonb_agg(jsonb_build_object('product', jsonb_build_object('id', p.id, 'code', p.code, 'name', p.name),
                                                               'seller', jsonb_build_object('name', s.name, 'handle', s.handle), 'status', p.status) order by p.code)
                             from public.myr_products p join public.sellers s on s.id = p.seller_id
                            where public.myr_product_was_approved(p)
                              and not public.myr_mfg_has_ledger(p.id)), '[]'::jsonb))
$$;
revoke all on function public.myr_mfg_pending() from public, anon, authenticated;
grant execute on function public.myr_mfg_pending() to service_role;

-- 운영 콘솔 상품 상태 묶음. rv = 열린 수정본(myr_product_open_revision · 없으면 null 행)
--   tabs      이 상품이 보이는 탭 — live(판매 중 · 일시중지) · review(심사 요청 · 반려 · 수정 심사 중) · ended. 첫 칸이 그 상품의 기본 탭(상세에서 뒤로 가기 · 임시저장은 빈 배열)
--   counted   탭 숫자에 세는 탭 — review 는 기다리는 것만(반려 제외) · live 는 판매 중만(일시중지 제외) · ended
--   kind      심사 탭 줄 종류 — new(신규 심사) · rev(수정 심사) · etc
--   waiting   운영 심사를 기다리나 · wait_since 기다리기 시작한 시각 · wait_days 기다린 날
--   since     마지막 처리 시각(임시저장은 저장 시각) · since_days 지난 날
--   rev_open  판매 중 상품에 심사 중인 수정본이 있나(상품 관리 "수정 심사 중")
--   sold_out_live  판매 중인데 품절(목록 품절 칩 · 재고 빨강 — 일시중지 · 심사 중 상품은 품절로 표시하지 않는다)
--   can       상품 관리 버튼 — pause(판매 중) · resume(일시중지) · stock · end(승인된 상품)
--   stock_locked  이벗 상품코드가 있어 재고는 이벗에서 가져온다(재고 수정 잠금)
--   was_approved  승인된 적 있는 상품(myr_product_was_approved) — 상품 관리 이벗 상품코드 줄 · 제조 원장이 있어야 하는 상품
--   has_ledger · show_ledger  제조 원장(있나 · 상품 관리에 칸을 보이나)
create or replace function public.myr_admin_product_console(p public.myr_products, rv public.myr_product_revisions, p_now timestamptz default now())
returns jsonb
language sql
stable
as $$
  with f as (
    select p.status = 'pending' as is_new,
           coalesce(public.myr_product_status_approved(p.status) and rv.id is not null and public.myr_revision_pending(rv), false) as is_rev,
           public.myr_product_status_approved(p.status) as approved,
           public.myr_product_listed(p) as listed,
           p.status = 'paused' as paused,
           p.status = 'rejected' as rejected,
           p.status = 'ended' as ended,
           public.myr_mfg_has_ledger(p.id) as has_ledger
  ), w as (
    select f.*, f.is_new or f.is_rev as waiting,
           case when f.is_new then p.submitted_at when f.is_rev then rv.submitted_at end as wait_since,
           case when p.status = 'draft' then p.updated_at else coalesce(p.reviewed_at, p.updated_at) end as since
      from f
  )
  select jsonb_build_object(
    'tabs', to_jsonb(array_remove(array[
              case when w.approved then 'live' end,
              case when w.waiting or w.rejected then 'review' end,
              case when w.ended then 'ended' end], null)),
    'counted', to_jsonb(array_remove(array[
              case when w.waiting then 'review' end,
              case when w.listed then 'live' end,
              case when w.ended then 'ended' end], null)),
    'kind', case when w.is_new then 'new' when w.is_rev then 'rev' else 'etc' end,
    'waiting', w.waiting,
    'wait_since', w.wait_since,
    'wait_days', public.myr_days_since(w.wait_since, p_now),
    'since', w.since,
    'since_days', public.myr_days_since(w.since, p_now),
    'rev_open', w.is_rev,
    'sold_out_live', public.myr_product_sold_out_live(p),
    'can', jsonb_build_object('pause', w.listed, 'resume', w.paused, 'stock', w.approved, 'end', w.approved),
    'stock_locked', public.myr_product_ebut_code(p) is not null,
    'was_approved', public.myr_product_was_approved(p),
    'has_ledger', w.has_ledger,
    -- 상품 관리 원장 칸 — 승인된 상품은 늘(없으면 "제조금액 입력" 안내) · 판매 종료는 원장이 있을 때만
    'show_ledger', w.approved or (w.ended and w.has_ledger))
    from w
$$;
revoke all on function public.myr_admin_product_console(public.myr_products, public.myr_product_revisions, timestamptz) from public, anon, authenticated;

create or replace function public.myr_admin_product_row(p public.myr_products, rv public.myr_product_revisions, s public.sellers, p_now timestamptz default now())
returns jsonb
language sql
stable
as $$
  select jsonb_build_object(
    'id', p.id, 'code', p.code, 'name', p.name, 'status', p.status, 'category', p.category, 'unit', p.unit, 'price', p.price,
    'tile', p.tile, 'icon', p.icon, 'thumb_url', p.thumb_url, 'option_count', jsonb_array_length(p.options),
    'stock', p.stock, 'stock_left', case when public.myr_product_was_approved(p) then public.myr_product_left(p) end, 'sold_out', public.myr_product_sold_out(p), 'sold_qty', p.sold_qty,
    'ebut_goods_code', public.myr_product_ebut_code(p),
    'reject_reason', p.reject_reason, 'reject_items', p.reject_items,
    'submitted_at', p.submitted_at, 'reviewed_at', p.reviewed_at, 'created_at', p.created_at, 'updated_at', p.updated_at,
    'seller', jsonb_build_object('id', s.id, 'name', s.name, 'handle', s.handle, 'platform', s.platform, 'avatar_url', s.avatar_url),
    -- 진행 중 공구 할인율 — 판매 중 상품만(목록 "공구 중 N%" 칩)
    'groupbuy_pct', case when public.myr_product_listed(p) then
                      (select g.discount_pct from public.myr_groupbuys g
                        where g.product_id = p.id and public.myr_groupbuy_state(g, p_now) = 'active'
                        order by g.starts_at desc limit 1) end,
    'revision', case when rv.id is null then null
                     else jsonb_build_object('id', rv.id, 'status', rv.status, 'submitted_at', rv.submitted_at, 'reviewed_at', rv.reviewed_at,
                                             'reject_reason', rv.reject_reason, 'reject_items', rv.reject_items) end,
    'console', public.myr_admin_product_console(p, rv, p_now))
$$;
revoke all on function public.myr_admin_product_row(public.myr_products, public.myr_product_revisions, public.sellers, timestamptz) from public, anon, authenticated;

-- ── 2. 운영 콘솔 RPC ────────────────────────────────────

create or replace function public.myr_app_admin_products(p_tab text default 'review', p_now timestamptz default now())
returns jsonb
language plpgsql
stable
security definer set search_path = public
as $$
declare
  v_tab text := lower(btrim(coalesce(p_tab, '')));
begin
  if v_tab not in ('review', 'live', 'ended') then return jsonb_build_object('ok', false, 'code', 'BAD_TAB'); end if;
  return (
    with x as (
      select public.myr_admin_product_row(p, rv, s, p_now) as r
        from public.myr_products p
        join public.sellers s on s.id = p.seller_id
        left join lateral public.myr_product_open_revision(p.id) rv on true
       where p.deleted_at is null
    )
    select jsonb_build_object(
      'ok', true,
      'tabs', jsonb_build_object(
                'review', (select count(*) from x where x.r -> 'console' -> 'counted' ? 'review'),
                'live',   (select count(*) from x where x.r -> 'console' -> 'counted' ? 'live'),
                'ended',  (select count(*) from x where x.r -> 'console' -> 'counted' ? 'ended')),
      'rows', coalesce((
        select jsonb_agg(x.r order by
                 -- 심사: 기다리는 것 먼저 · 오래 기다린 순(같으면 코드) · 반려는 아래(최근 처리순)
                 case when v_tab = 'review' then (x.r -> 'console' ->> 'waiting')::boolean end desc,
                 case when v_tab = 'review' then (x.r -> 'console' ->> 'wait_since')::timestamptz end asc nulls last,
                 -- 판매 중: 일시중지는 아래
                 case when v_tab = 'live' then (x.r -> 'console' -> 'can' ->> 'resume')::boolean end asc,
                 (x.r -> 'console' ->> 'since')::timestamptz desc nulls last,
                 x.r ->> 'code')
          from x where x.r -> 'console' -> 'tabs' ? v_tab), '[]'::jsonb))
  );
end;
$$;
revoke all on function public.myr_app_admin_products(text, timestamptz) from public, anon, authenticated;
grant execute on function public.myr_app_admin_products(text, timestamptz) to service_role;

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
    'ledger', l);
end;
$$;
revoke all on function public.myr_app_admin_product(uuid, timestamptz) from public, anon, authenticated;
grant execute on function public.myr_app_admin_product(uuid, timestamptz) to service_role;

create or replace function public.myr_app_admin_product_counts(p_now timestamptz default now())
returns jsonb
language sql
stable
security definer set search_path = public
as $$
  with c as (
    select public.myr_admin_product_console(p, rv, p_now) as k
      from public.myr_products p
      left join lateral public.myr_product_open_revision(p.id) rv on true
     where p.deleted_at is null
  )
  select jsonb_build_object(
    'new_review', (select count(*) from c where c.k ->> 'kind' = 'new'),
    'rev_review', (select count(*) from c where c.k ->> 'kind' = 'rev'),
    'live',       (select count(*) from c where c.k -> 'counted' ? 'live'))
$$;
revoke all on function public.myr_app_admin_product_counts(timestamptz) from public, anon, authenticated;
grant execute on function public.myr_app_admin_product_counts(timestamptz) to service_role;

-- ── 3. 크리에이터 콘솔 — 화면이 계산하던 품절 표시 · 심사 N일차를 서버 값으로 ─────────

-- 0116 정의 + sold_out_live(판매 중인데 품절 — 내 제품 품절 칩 · 운영 콘솔과 같은 myr_product_sold_out_live)
create or replace function public.myr_seller_product_console(p public.myr_products, p_rev_status text)
returns jsonb
language sql
stable
as $$
  select jsonb_build_object(
    'tabs', to_jsonb(array_remove(array[
              case when public.myr_product_status_approved(p.status) then 'live' end,
              case when p.status in ('pending', 'rejected') or p_rev_status is not null then 'review' end,
              case when p.status = 'draft' then 'draft' end,
              case when p.status = 'ended' then 'ended' end], null)),
    'home_live', public.myr_product_listed(p),
    'home_pending', p.status in ('pending', 'rejected', 'draft') or p_rev_status is not null,
    'actions', to_jsonb(case
              when p.status = 'draft' then array['continue', 'delete']
              when p.status = 'rejected' then array['review']
              when public.myr_product_status_approved(p.status) then
                (case p_rev_status when 'pending' then array[]::text[] when 'rejected' then array['review'] else array['revise'] end)
                || case when public.myr_product_listed(p) then array['groupbuy'] else array[]::text[] end
              else array[]::text[] end),
    'opens_review', p.status = 'rejected' or (coalesce(p_rev_status = 'rejected', false) and not public.myr_product_listed(p)),
    'edit_mode', case
              when p.status = 'draft' then 'new'
              when p.status = 'rejected' then 'fix_new'
              when public.myr_product_status_approved(p.status) and p_rev_status = 'rejected' then 'fix_rev'
              when public.myr_product_status_approved(p.status) and p_rev_status is null then 'edit' end,
    'sold_out_live', public.myr_product_sold_out_live(p))
$$;
revoke all on function public.myr_seller_product_console(public.myr_products, text) from public, anon, authenticated;

-- 0116 정의 + review_day(심사 중 상품 · 심사 중 수정본의 "심사 N일차" — myr_review_day · 그 밖은 null)
create or replace function public.myr_app_seller_products(p_seller uuid)
returns jsonb
language sql
stable
security definer set search_path = public
as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', p.id, 'code', p.code, 'name', p.name, 'status', p.status, 'reject_reason', p.reject_reason, 'reject_items', p.reject_items,
           'category', p.category, 'price', p.price, 'option_count', jsonb_array_length(p.options),
           'stock', p.stock, 'sold_qty', p.sold_qty, 'stock_left', public.myr_product_left(p), 'sold_out', public.myr_product_sold_out(p),
           'editable', public.myr_product_status_editable(p.status), 'approved', public.myr_product_status_approved(p.status),
           'console', public.myr_seller_product_console(p, rv.status),
           'tile', p.tile, 'icon', p.icon, 'thumb_url', p.thumb_url,
           'submitted_at', p.submitted_at, 'reviewed_at', p.reviewed_at, 'created_at', p.created_at, 'updated_at', p.updated_at,
           'review_day', case when p.status = 'pending' then public.myr_review_day(p.submitted_at) end,
           'revision', case when rv.id is null then null
                            else jsonb_build_object('status', rv.status, 'reject_reason', rv.reject_reason, 'reject_items', rv.reject_items, 'submitted_at', rv.submitted_at, 'reviewed_at', rv.reviewed_at,
                                                    'review_day', case when public.myr_revision_pending(rv) then public.myr_review_day(rv.submitted_at) end) end
         ) order by p.updated_at desc, p.created_at desc), '[]'::jsonb)
    from public.myr_products p
    left join lateral public.myr_product_open_revision(p.id) rv on true
   where p.seller_id = p_seller
     and p.deleted_at is null
$$;
revoke all on function public.myr_app_seller_products(uuid) from public, anon, authenticated;
grant execute on function public.myr_app_seller_products(uuid) to service_role;
