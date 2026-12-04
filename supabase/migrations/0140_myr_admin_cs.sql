-- ============================================================
-- 0140 · MYR 운영 콘솔 고객 문의(docs/myr-admin-plan.md §5 · screens §7-1 · 작업 순서 6)
--
--   CS 관리 > 고객 문의 목록 · 상세 · 대행 답변을 실데이터로. 시안(2026-11-27): 탭 문의 · 교환 · 환불(크리에이터 승인 전 요청) · 48시간 넘은 미답변 · 답변 완료,
--   요약 "48시간 넘은 미답변 N건" · 하위 화면 배지 = 답변 대기 문의 + 승인 전 요청 · 상세 대행 답변(답변 대기일 때만 · 고객에게는 크리에이터 이름) · [종료] 없음.
--   정해 둔 것(2026-12-04): 48시간 = 교환 · 환불 답변 기한과 같은 설정(platform_settings myr_claim_answer · 2일) 하나 · 대행 답변 한도 = 문의 답변 한도 하나(myr_cs_body_max · 2000자)
--   · 답변은 한 번 — 크리에이터 · 운영 모두 답변 대기일 때만(서버가 거절 ANSWERED · 고객이 다시 물으면 다시 답변 대기).
--
--   myr_answer_window() · myr_answer_hours()   답변 기한 — myr_claim_answer_days() 일(교환 · 환불 요청 · 문의가 같이 쓴다) · 시간(화면 글자용)
--   myr_claim_overdue(r, now)            교환 · 환불 요청 답변 기한 지남 — 크리에이터 답변을 기다리는데(myr_claim_waiting) 기한(요청 + 답변 기한)이 지났다
--   myr_claim_due_json(r, now)           0116 정의 → 기한 · overdue 를 위 두 함수로(값 그대로)
--   myr_claim_rejected(r)                반려된 요청(답변 완료 탭)
--   myr_cs_overdue(x, now)               48시간 넘은 미답변 문의 — 답변 대기(myr_cs_waiting)인데 마지막 고객 메시지에서 답변 기한이 지났다
--   myr_app_cs_reply                     0120 정의 → 크리에이터 · 운영은 답변 대기일 때만(ANSWERED) — 나머지 그대로
--   myr_admin_inquiry_row(x, now)        목록 줄(문의) — 고객 이름은 가림(myr_mask_name)
--   myr_admin_claim_brief(r, now)        목록 줄(교환 · 환불 요청) — 요청 상세는 교환 · 환불 운영 단계에서
--   myr_app_admin_inquiries(tab, q, now) 목록 · 탭 숫자 · 요약 — 거부 BAD_TAB
--   myr_app_admin_inquiry(code, now)     상세(대화 · 문의 정보 · 답변할 수 있나) — 거부 NOT_FOUND
--   myr_app_admin_cs_counts(now)         메뉴 배지 · 하위 화면 배지 · 요약(답변 대기 문의 · 승인 전 요청 · 48시간 넘은 미답변)
--   새 RPC 는 service_role 만(anon · authenticated EXECUTE 없음).
-- ============================================================

-- ── 1. 기한 ──────────────────────────────────────────────

create or replace function public.myr_answer_window()
returns interval
language sql
stable
set search_path = public
as $$
  select make_interval(days => public.myr_claim_answer_days())
$$;
revoke all on function public.myr_answer_window() from public, anon, authenticated;

-- 답변 기한(시간) — 화면 글자("48시간 넘은 미답변")가 숫자를 따로 갖지 않게 응답에 싣는다
create or replace function public.myr_answer_hours()
returns integer
language sql
stable
set search_path = public
as $$
  select (extract(epoch from public.myr_answer_window()) / 3600)::integer
$$;
revoke all on function public.myr_answer_hours() from public, anon, authenticated;

create or replace function public.myr_claim_overdue(r public.myr_refund_requests, p_now timestamptz)
returns boolean
language sql
stable
set search_path = public
as $$
  select public.myr_claim_waiting(r) and r.created_at + public.myr_answer_window() <= p_now
$$;
revoke all on function public.myr_claim_overdue(public.myr_refund_requests, timestamptz) from public, anon, authenticated;

-- 0116 정의 → 기한(요청 + 답변 기한) · 기한 지남을 이름 붙은 함수로(값 그대로 — 남은 날이 0 이면 기한 지남이던 것과 같다)
create or replace function public.myr_claim_due_json(r public.myr_refund_requests, p_now timestamptz)
returns jsonb
language sql
stable
set search_path = public
as $$
  select case when public.myr_claim_waiting(r) then
           jsonb_build_object('at', d.at, 'days', d.days, 'overdue', public.myr_claim_overdue(r, p_now), 'urgent', d.days <= 1) end
    from (select r.created_at + public.myr_answer_window() as at) a
    cross join lateral (select a.at, greatest(ceil(extract(epoch from (a.at - p_now)) / 86400), 0)::int as days) d
$$;
revoke all on function public.myr_claim_due_json(public.myr_refund_requests, timestamptz) from public, anon, authenticated;

create or replace function public.myr_claim_rejected(r public.myr_refund_requests)
returns boolean
language sql
immutable
as $$
  select r.status = 'rejected'
$$;
revoke all on function public.myr_claim_rejected(public.myr_refund_requests) from public, anon, authenticated;

create or replace function public.myr_cs_overdue(x public.myr_cs_conversations, p_now timestamptz)
returns boolean
language sql
stable
set search_path = public
as $$
  select public.myr_cs_waiting(x) and x.last_message_at + public.myr_answer_window() <= p_now
$$;
revoke all on function public.myr_cs_overdue(public.myr_cs_conversations, timestamptz) from public, anon, authenticated;

-- ── 2. 답변은 한 번 ──────────────────────────────────────

-- 0120 정의 → 크리에이터 · 운영 답변은 답변 대기일 때만(ANSWERED) · 고객은 그대로(다시 물으면 답변 대기)
create or replace function public.myr_app_cs_reply(p_code text, p_actor text, p_actor_id uuid, p_client_token uuid, p_actor_user_id uuid, p_body text)
returns jsonb
language plpgsql
volatile
security definer set search_path = public
as $$
declare
  x        public.myr_cs_conversations%rowtype;
  v_body   text := public.myr_cs_normalize_body(p_body);
  v_sender text;
  v_status text;
  m        public.myr_cs_messages%rowtype;
begin
  if p_actor not in ('customer', 'seller', 'admin') then return jsonb_build_object('ok', false, 'code', 'BAD_ACTOR'); end if;
  select * into x from public.myr_cs_find(p_code, p_actor, p_actor_id, p_client_token);
  if x.id is null then return jsonb_build_object('ok', false, 'code', 'NOT_FOUND'); end if;
  select * into x from public.myr_cs_conversations where id = x.id for update;
  if x.status = 'CLOSED' then return jsonb_build_object('ok', false, 'code', 'CLOSED'); end if;
  -- 0140: 답변은 한 번 — 크리에이터 · 운영은 고객 답변을 기다릴 때만(screens §7-1 · 크리에이터 콘솔 화면과 같은 규칙)
  if p_actor <> 'customer' and not public.myr_cs_waiting(x) then return jsonb_build_object('ok', false, 'code', 'ANSWERED'); end if;
  if v_body = '' or char_length(v_body) > public.myr_cs_body_max() then return jsonb_build_object('ok', false, 'code', 'BAD_BODY', 'max', public.myr_cs_body_max()); end if;

  v_sender := case when p_actor = 'customer' then 'customer' else 'seller' end;
  v_status := case when p_actor = 'customer' then 'OPEN' else 'ANSWERED' end;
  insert into public.myr_cs_messages (conversation_id, sender, actor_role, actor_user_id, body)
  values (x.id, v_sender, p_actor, p_actor_user_id, v_body) returning * into m;
  update public.myr_cs_conversations
     set status = v_status, last_preview = left(v_body, 80), last_message_at = m.created_at,
         replied_at = case when v_status = 'ANSWERED' then m.created_at else replied_at end
   where id = x.id;
  return jsonb_build_object('ok', true, 'conversation_id', x.id, 'conversation_code', x.code, 'status', v_status, 'message', public.myr_cs_message_json(m));
end;
$$;
revoke all on function public.myr_app_cs_reply(text, text, uuid, uuid, uuid, text) from public, anon, authenticated;
grant execute on function public.myr_app_cs_reply(text, text, uuid, uuid, uuid, text) to service_role;

-- ── 3. 운영 콘솔 응답 ────────────────────────────────────

-- 목록 줄(문의) — 답변 대기면 기다린 분(마지막 고객 메시지부터) · 48시간 넘음은 서버 판정
create or replace function public.myr_admin_inquiry_row(x public.myr_cs_conversations, p_now timestamptz)
returns jsonb
language sql
stable
set search_path = public
as $$
  select jsonb_build_object(
    'kind', 'inquiry', 'code', x.code, 'status', x.status, 'type', x.type,
    'waiting', public.myr_cs_waiting(x), 'overdue', public.myr_cs_overdue(x, p_now),
    'mins', public.myr_minutes_since(x.last_message_at, p_now),
    'buyer', public.myr_mask_name(x.buyer_name),
    'first_body', (select left(m.body, 200) from public.myr_cs_messages m where m.conversation_id = x.id order by m.created_at, m.id limit 1),
    'last_message_at', x.last_message_at, 'created_at', x.created_at,
    'product', (select jsonb_build_object('id', p.id, 'name', p.name, 'tile', p.tile, 'icon', p.icon, 'thumb_url', p.thumb_url) from public.myr_products p where p.id = x.product_id),
    'seller', (select jsonb_build_object('id', s.id, 'name', s.name, 'handle', s.handle) from public.sellers s where s.id = x.seller_id))
$$;
revoke all on function public.myr_admin_inquiry_row(public.myr_cs_conversations, timestamptz) from public, anon, authenticated;

-- 목록 줄(교환 · 환불 요청)
create or replace function public.myr_admin_claim_brief(r public.myr_refund_requests, p_now timestamptz)
returns jsonb
language sql
stable
set search_path = public
as $$
  select jsonb_build_object(
    'kind', 'claim', 'code', r.code, 'claim_kind', r.kind, 'status', r.status, 'reason', r.reason, 'qty', r.qty,
    'waiting', public.myr_claim_waiting(r), 'overdue', public.myr_claim_overdue(r, p_now), 'rejected', public.myr_claim_rejected(r),
    'due', public.myr_claim_due_json(r, p_now),
    'buyer', public.myr_mask_name(o.buyer_name), 'order_code', o.code,
    'created_at', r.created_at, 'decided_at', r.decided_at,
    'product', (select jsonb_build_object('id', p.id, 'name', p.name, 'tile', p.tile, 'icon', p.icon, 'thumb_url', p.thumb_url) from public.myr_products p where p.id = r.product_id),
    'option', i.option_name,
    'seller', (select jsonb_build_object('id', s.id, 'name', s.name, 'handle', s.handle) from public.sellers s where s.id = r.seller_id))
    from public.myr_orders o join public.myr_order_items i on i.id = r.order_item_id
   where o.id = r.order_id
$$;
revoke all on function public.myr_admin_claim_brief(public.myr_refund_requests, timestamptz) from public, anon, authenticated;

-- 목록 — 탭: open 답변 대기 문의 · claims 승인 전 요청 · late 48시간 넘은 문의 + 기한 지난 요청 · answered 답변 · 종료 문의 + 반려 요청
--   검색: 문의번호 · 요청번호 · 주문번호 · 고객 · 상품 · 크리에이터(이름 · 핸들) · 문의 내용
create or replace function public.myr_app_admin_inquiries(p_tab text default 'open', p_q text default null, p_now timestamptz default now())
returns jsonb
language plpgsql
stable
security definer set search_path = public
as $$
declare
  v_tab  text := lower(btrim(coalesce(p_tab, 'open')));
  v_q    text := nullif(btrim(coalesce(p_q, '')), '');
  v_tabs jsonb;
  v_rows jsonb;
begin
  if v_tab not in ('open', 'claims', 'late', 'answered') then return jsonb_build_object('ok', false, 'code', 'BAD_TAB'); end if;
  -- 판정은 건마다 한 번 — 탭 숫자 · 필터가 같이 쓴다
  with q as materialized (
         select x as c, public.myr_cs_waiting(x) as waiting, public.myr_cs_overdue(x, p_now) as overdue, x.last_message_at as at
           from public.myr_cs_conversations x),
       r as materialized (
         select y as k, public.myr_claim_waiting(y) as waiting, public.myr_claim_overdue(y, p_now) as overdue, public.myr_claim_rejected(y) as rejected, y.created_at as at
           from public.myr_refund_requests y),
       hit_q as (
         select (q.c).id from q
          where v_q is null
             or (q.c).code ilike '%' || v_q || '%' or coalesce((q.c).order_code, '') ilike '%' || v_q || '%' or coalesce((q.c).buyer_name, '') ilike '%' || v_q || '%'
             or exists (select 1 from public.myr_products p where p.id = (q.c).product_id and p.name ilike '%' || v_q || '%')
             or exists (select 1 from public.sellers s where s.id = (q.c).seller_id and (s.name ilike '%' || v_q || '%' or s.handle ilike '%' || v_q || '%'))
             or exists (select 1 from public.myr_cs_messages m where m.conversation_id = (q.c).id and m.body ilike '%' || v_q || '%')),
       hit_r as (
         select (r.k).id from r join public.myr_orders o on o.id = (r.k).order_id
          where v_q is null
             or (r.k).code ilike '%' || v_q || '%' or o.code ilike '%' || v_q || '%' or o.buyer_name ilike '%' || v_q || '%'
             or exists (select 1 from public.myr_products p where p.id = (r.k).product_id and p.name ilike '%' || v_q || '%')
             or exists (select 1 from public.sellers s where s.id = (r.k).seller_id and (s.name ilike '%' || v_q || '%' or s.handle ilike '%' || v_q || '%'))),
       pick as (
         select public.myr_admin_inquiry_row(q.c, p_now) as row, q.at, q.overdue
           from q where (q.c).id in (select id from hit_q)
            and ((v_tab = 'open' and q.waiting) or (v_tab = 'late' and q.overdue) or (v_tab = 'answered' and not q.waiting))
         union all
         select public.myr_admin_claim_brief(r.k, p_now), r.at, r.overdue
           from r where (r.k).id in (select id from hit_r)
            and ((v_tab = 'claims' and r.waiting) or (v_tab = 'late' and r.overdue) or (v_tab = 'answered' and r.rejected)))
  select (select jsonb_build_object(
                   'open', (select count(*) from q where q.waiting),
                   'claims', (select count(*) from r where r.waiting),
                   'late', (select count(*) from q where q.overdue) + (select count(*) from r where r.overdue),
                   'answered', (select count(*) from q where not q.waiting) + (select count(*) from r where r.rejected))),
         -- 답변 대기 · 기한 지남은 오래 기다린 것부터 · 답변 완료는 최근 것부터
         (select coalesce(jsonb_agg(x.row order by case when v_tab = 'answered' then null else x.at end asc nulls last,
                                                     case when v_tab = 'answered' then x.at end desc nulls last), '[]'::jsonb)
            from (select * from pick order by case when v_tab = 'answered' then null else at end asc nulls last, case when v_tab = 'answered' then at end desc nulls last limit 200) x)
    into v_tabs, v_rows;
  return jsonb_build_object('ok', true, 'tabs', v_tabs, 'late', v_tabs -> 'late', 'answer_hours', public.myr_answer_hours(), 'rows', v_rows);
end;
$$;
revoke all on function public.myr_app_admin_inquiries(text, text, timestamptz) from public, anon, authenticated;
grant execute on function public.myr_app_admin_inquiries(text, text, timestamptz) to service_role;

-- 상세 — 대화 · 문의 정보 · 답변할 수 있나(답변 대기 · 닫히지 않음)
create or replace function public.myr_app_admin_inquiry(p_code text, p_now timestamptz default now())
returns jsonb
language plpgsql
stable
security definer set search_path = public
as $$
declare
  x public.myr_cs_conversations%rowtype;
begin
  select * into x from public.myr_cs_find(p_code, 'admin', null, null);
  if x.id is null then return jsonb_build_object('ok', false, 'code', 'NOT_FOUND'); end if;
  return jsonb_build_object(
    'ok', true,
    'row', public.myr_admin_inquiry_row(x, p_now),
    'can_answer', public.myr_cs_waiting(x),
    'body_max', public.myr_cs_body_max(),
    'order_code', x.order_code,
    'messages', coalesce((select jsonb_agg(public.myr_cs_message_json(m) order by m.created_at, m.id) from public.myr_cs_messages m where m.conversation_id = x.id), '[]'::jsonb));
end;
$$;
revoke all on function public.myr_app_admin_inquiry(text, timestamptz) from public, anon, authenticated;
grant execute on function public.myr_app_admin_inquiry(text, timestamptz) to service_role;

-- 답변 대기 문의만 고르는 부분 인덱스 — 숫자 RPC 가 지난 문의 전체를 훑지 않게(원칙 5 · 리뷰 2026-12-04).
--   myr_cs_waiting 은 한 줄 SQL 이라 쿼리에 풀려 status = 'OPEN' 이 되고 이 인덱스를 탄다. 요청은 기존 myr_refund_requests_open_idx(pending · progress)
create index if not exists myr_cs_conversations_open_idx on public.myr_cs_conversations (last_message_at) where status = 'OPEN';

-- 메뉴 배지 · 하위 화면 배지 · 요약 — 답변 대기 문의 · 기다리는 요청만 읽고(인덱스) 그 안에서 기한 지남을 센다(기한 지남은 기다리는 것 중에서만 생긴다)
create or replace function public.myr_app_admin_cs_counts(p_now timestamptz default now())
returns jsonb
language sql
stable
security definer set search_path = public
as $$
  select jsonb_build_object(
    'answer_hours', public.myr_answer_hours(),
    'inquiry_waiting', q.n, 'claim_waiting', r.n, 'late', q.late + r.late)
    from (select count(*) as n, count(*) filter (where public.myr_cs_overdue(x, p_now)) as late
            from public.myr_cs_conversations x where public.myr_cs_waiting(x)) q
   cross join (select count(*) as n, count(*) filter (where public.myr_claim_overdue(r, p_now)) as late
                 from public.myr_refund_requests r where public.myr_claim_waiting(r)) r
$$;
revoke all on function public.myr_app_admin_cs_counts(timestamptz) from public, anon, authenticated;
grant execute on function public.myr_app_admin_cs_counts(timestamptz) to service_role;
