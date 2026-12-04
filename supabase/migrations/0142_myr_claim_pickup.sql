-- ============================================================
-- 0142 — MYR 교환 · 환불 이벗 회수(작업 순서 7a · docs/myr-admin-plan.md §6 1 · 2 · 4 · screens §8 · 2026-12-04)
--
--   승인된 요청 중 회수가 필요한 것(myr_refund_request_step = 'collect')을 이벗에 회수 신청(exprtakeback)하고,
--   매일 오전 10시에 회수 운송장(exprtbstatus)을 받아 온다 — 바인허브 OrderItemRequestController(회수신청) · Jobs/AssignPickupReturnNumber 와 같은 순서.
--     · 신청은 샵 크론(5분 · 크리에이터 승인 뒤) · 운영 콘솔 대행 승인 · [회수 다시 신청](7b · 요청 코드를 주고 바로)이 같은 RPC 를 부른다.
--     · 같은 묶음(batch — 고객이 한 번에 보낸 요청 · 한 박스)이면서 원 송장이 같은 요청은 회수를 한 번 신청한다(바인허브와 같음).
--     · 실패해도 승인은 그대로 — "회수 신청 실패"로 남고, 크론은 다시 시도하지 않는다(운영 [회수 다시 신청] · 바인허브도 운영이 다시 신청).
--     · 회수 운송장이 나오면 운영이 택배 조회로 회수가 끝난 걸 확인하고 [회수 완료(운영 확인)](7b) — 도착은 시스템이 판정하지 않는다.
--     · 원 줄이 이벗 발송이 아니면(운영 [송장 입력] · 이벗 연동 전) 회수 상태 'manual' — 이벗에 신청하지 않고 운영이 직접 회수한다(지금처럼).
--
--   요청 표 칸: pickup_started_at(신청 중 · 10분 잠금) · pickup_at(접수 성공) · pickup_code(이벗 rpickCode) · pickup_failed_at · pickup_fail_reason
--               · pickup_tracking_no · pickup_tracking_at(회수 운송장 · 받은 시각)
--   판정: myr_claim_pickup_state(r, i)        회수 상태 manual · due · requested · tracking · failed(회수 단계가 아니면 null)
--         myr_claim_pickup_pending(r, i)       아직 접수되지 않은 회수(신청할 차례 · 실패)
--         myr_claim_pickup_recordable(r, i)    결과를 기록할 수 있나(신청을 시작했고 아직 접수 전)
--         myr_claim_pickup_startable(r, i, t)  지금 신청을 시작할 수 있나(신청할 차례 · 실패 + 원 송장 있음 + 10분 안에 시작한 신청 없음)
--   RPC:  myr_app_claim_pickup_begin(code, limit)       신청 시작 — 묶음 · 원 송장별 [{ tracking_no, codes }] (code 가 있으면 그 요청의 묶음 — 대행 승인 직후(due) · 다시 신청(failed))
--         myr_app_claim_pickup_record(codes, ok, pickup_code, reason)   결과 기록(성공 · 실패)
--         myr_app_claim_pickup_sync_candidates()       회수 운송장을 받을 요청 — 원 송장별 [{ tracking_no, codes }]
--         myr_app_claim_pickup_tracking(codes, tracking_no)  회수 운송장 기록
--   응답: myr_refund_request_json + 'pickup'(상태 · 접수 코드 · 시각 · 실패 · 회수 운송장) — 두 콘솔 · 샵이 같은 값
--   권한: 새 RPC 는 service role 만. 테스트: supabase/tests/myr_claim_pickup.test.sql. 재실행 가능.
-- ============================================================

alter table public.myr_refund_requests
  add column if not exists pickup_started_at  timestamptz,
  add column if not exists pickup_at          timestamptz,
  add column if not exists pickup_code        text,
  add column if not exists pickup_failed_at   timestamptz,
  add column if not exists pickup_fail_reason text,
  add column if not exists pickup_tracking_no text,
  add column if not exists pickup_tracking_at timestamptz;
comment on column public.myr_refund_requests.pickup_started_at is '이벗 회수 신청을 시작한 시각(10분 잠금 — 크론 · 운영이 같은 회수를 두 번 신청하지 않게) · 결과를 기록하면 null (0142)';
comment on column public.myr_refund_requests.pickup_at is '이벗 회수 접수 성공 시각(exprtakeback) (0142)';
comment on column public.myr_refund_requests.pickup_code is '이벗 회수 접수 코드(rpickCode · 회수 취소에 쓴다) (0142)';
comment on column public.myr_refund_requests.pickup_failed_at is '이벗 회수 신청이 마지막으로 실패한 시각 — 접수되면 지운다 (0142)';
comment on column public.myr_refund_requests.pickup_tracking_no is '회수 운송장(exprtbstatus data[0].invcExprNo · 매일 오전 10시) (0142)';

-- 회수 상태 — 회수 단계(step collect)일 때만 값이 있다
create or replace function public.myr_claim_pickup_state(r public.myr_refund_requests, i public.myr_order_items)
returns text
language sql
immutable
set search_path = public
as $$
  select case
    when public.myr_refund_request_step(r) is distinct from 'collect' then null
    when not public.myr_line_ebut(i) then 'manual'
    when r.pickup_tracking_no is not null then 'tracking'
    when r.pickup_at is not null then 'requested'
    when r.pickup_failed_at is not null then 'failed'
    else 'due' end
$$;
revoke all on function public.myr_claim_pickup_state(public.myr_refund_requests, public.myr_order_items) from public, anon, authenticated;
grant execute on function public.myr_claim_pickup_state(public.myr_refund_requests, public.myr_order_items) to service_role;

-- 아직 접수되지 않은 회수(신청할 차례 · 실패) — 신청 시작 · 결과 기록이 같은 판정
create or replace function public.myr_claim_pickup_pending(r public.myr_refund_requests, i public.myr_order_items)
returns boolean
language sql
immutable
set search_path = public
as $$
  select coalesce(public.myr_claim_pickup_state(r, i) in ('due', 'failed'), false)
$$;
revoke all on function public.myr_claim_pickup_pending(public.myr_refund_requests, public.myr_order_items) from public, anon, authenticated;
grant execute on function public.myr_claim_pickup_pending(public.myr_refund_requests, public.myr_order_items) to service_role;

-- 지금 신청을 시작할 수 있나 — 신청할 차례 · 실패(다시 신청) + 원 송장이 있다 + 10분 안에 시작한 신청이 없다(끝나지 않은 신청은 10분 뒤 다시 잡힌다)
create or replace function public.myr_claim_pickup_startable(r public.myr_refund_requests, i public.myr_order_items, p_now timestamptz)
returns boolean
language sql
immutable
set search_path = public
as $$
  select coalesce(public.myr_claim_pickup_pending(r, i)
                  and i.tracking_no is not null
                  and (r.pickup_started_at is null or r.pickup_started_at < p_now - interval '10 minutes'), false)
$$;
revoke all on function public.myr_claim_pickup_startable(public.myr_refund_requests, public.myr_order_items, timestamptz) from public, anon, authenticated;
grant execute on function public.myr_claim_pickup_startable(public.myr_refund_requests, public.myr_order_items, timestamptz) to service_role;

-- 결과를 기록할 수 있나 — 신청을 시작했고(pickup_started_at) 아직 접수 전(신청할 차례 · 실패)
create or replace function public.myr_claim_pickup_recordable(r public.myr_refund_requests, i public.myr_order_items)
returns boolean
language sql
immutable
set search_path = public
as $$
  select coalesce(r.pickup_started_at is not null and public.myr_claim_pickup_pending(r, i), false)
$$;
revoke all on function public.myr_claim_pickup_recordable(public.myr_refund_requests, public.myr_order_items) from public, anon, authenticated;
grant execute on function public.myr_claim_pickup_recordable(public.myr_refund_requests, public.myr_order_items) to service_role;

-- 신청 시작 — 잠그고 시작 시각을 찍은 뒤 묶음(batch) · 원 송장별로 돌려준다
--   p_code 없음(크론): 신청할 차례(due)인 요청 — 오래 기다린 묶음부터 p_limit 개 묶음
--   p_code 있음(운영 대행 승인 직후 · [회수 다시 신청]): 그 요청이 아직 접수 전(신청할 차례 · 실패 — myr_claim_pickup_pending)일 때 같은 묶음 · 같은 원 송장의 접수 전 요청
create or replace function public.myr_app_claim_pickup_begin(p_code text default null, p_limit integer default 20)
returns jsonb
language plpgsql
volatile
security definer set search_path = public
as $$
declare
  v_code  text := lower(btrim(coalesce(p_code, '')));
  r       public.myr_refund_requests%rowtype;
  i       public.myr_order_items%rowtype;
  v_keys  jsonb;
  v_ids   uuid[];
begin
  if v_code <> '' then
    select * into r from public.myr_refund_requests where code = v_code;
    if not found then return jsonb_build_object('ok', false, 'code', 'NOT_FOUND'); end if;
    select * into i from public.myr_order_items where id = r.order_item_id;
    if not public.myr_claim_pickup_pending(r, i) then return jsonb_build_object('ok', false, 'code', 'NOT_PENDING'); end if;
    if not public.myr_claim_pickup_startable(r, i, now()) then return jsonb_build_object('ok', false, 'code', 'BUSY'); end if;
    v_keys := jsonb_build_array(jsonb_build_object('batch', r.batch, 'tracking_no', i.tracking_no));
  else
    select coalesce(jsonb_agg(k), '[]'::jsonb) into v_keys
      from (select jsonb_build_object('batch', x.batch, 'tracking_no', x.tracking_no) k
              from (select r2.batch, i2.tracking_no, min(r2.decided_at) first_at
                      from public.myr_refund_requests r2
                      join public.myr_order_items i2 on i2.id = r2.order_item_id
                     where public.myr_claim_status_open(r2.status)
                       and public.myr_claim_pickup_state(r2, i2) = 'due'
                       and public.myr_claim_pickup_startable(r2, i2, now())
                     group by r2.batch, i2.tracking_no
                     order by min(r2.decided_at), r2.batch
                     limit greatest(coalesce(p_limit, 20), 1)) x) y;
  end if;

  -- 묶음 · 원 송장이 같은 요청을 잠근다(다른 크론 · 운영이 이미 잡은 요청은 건너뛴다)
  select array_agg(r3.id) into v_ids
    from (select r2.id
            from public.myr_refund_requests r2
            join public.myr_order_items i2 on i2.id = r2.order_item_id
            join jsonb_array_elements(v_keys) k on (k ->> 'batch')::uuid = r2.batch and k ->> 'tracking_no' = i2.tracking_no
           where public.myr_claim_status_open(r2.status)
             and public.myr_claim_pickup_startable(r2, i2, now())
             and (v_code <> '' or public.myr_claim_pickup_state(r2, i2) = 'due')
           for update of r2 skip locked) r3;
  if v_ids is null then
    return case when v_code <> '' then jsonb_build_object('ok', false, 'code', 'BUSY') else jsonb_build_object('ok', true, 'groups', '[]'::jsonb) end;
  end if;
  update public.myr_refund_requests set pickup_started_at = now() where id = any (v_ids);

  return jsonb_build_object('ok', true, 'groups', coalesce((
    select jsonb_agg(jsonb_build_object('tracking_no', g.tracking_no, 'codes', g.codes) order by g.first_at)
      from (select i2.tracking_no, jsonb_agg(r2.code order by r2.code) codes, min(r2.decided_at) first_at
              from public.myr_refund_requests r2
              join public.myr_order_items i2 on i2.id = r2.order_item_id
             where r2.id = any (v_ids)
             group by r2.batch, i2.tracking_no) g), '[]'::jsonb));
end;
$$;
revoke all on function public.myr_app_claim_pickup_begin(text, integer) from public, anon, authenticated;
grant execute on function public.myr_app_claim_pickup_begin(text, integer) to service_role;

-- 결과 기록 — 결과를 기록할 수 있는 요청만(myr_claim_pickup_recordable). 성공이면 접수 시각 · 코드(실패 기록은 지운다), 실패면 실패 시각 · 이유(이벗 실패 이유와 같은 규칙)
create or replace function public.myr_app_claim_pickup_record(p_codes text[], p_ok boolean, p_pickup_code text default null, p_reason text default null)
returns jsonb
language plpgsql
volatile
security definer set search_path = public
as $$
declare v_n integer;
begin
  if p_ok is null then return jsonb_build_object('ok', false, 'code', 'BAD_RESULT'); end if;
  update public.myr_refund_requests r
     set pickup_started_at  = null,
         pickup_at          = case when p_ok then now() else r.pickup_at end,
         pickup_code        = case when p_ok then nullif(left(btrim(coalesce(p_pickup_code, '')), 60), '') else r.pickup_code end,
         pickup_failed_at   = case when p_ok then null else now() end,
         pickup_fail_reason = case when p_ok then null else public.myr_ebut_fail_reason(p_reason) end
   where r.id in (select r2.id
                    from public.myr_refund_requests r2
                    join public.myr_order_items i2 on i2.id = r2.order_item_id
                   where r2.code = any (select lower(btrim(c)) from unnest(coalesce(p_codes, '{}'::text[])) c)
                     and public.myr_claim_pickup_recordable(r2, i2));
  get diagnostics v_n = row_count;
  if v_n = 0 then return jsonb_build_object('ok', false, 'code', 'NOT_STARTED'); end if;
  return jsonb_build_object('ok', true, 'count', v_n);
end;
$$;
revoke all on function public.myr_app_claim_pickup_record(text[], boolean, text, text) from public, anon, authenticated;
grant execute on function public.myr_app_claim_pickup_record(text[], boolean, text, text) to service_role;

-- 회수 운송장을 받을 요청(접수됨 · 운송장 없음) — 원 송장별(exprtbstatus 는 원 송장으로 묻는다)
create or replace function public.myr_app_claim_pickup_sync_candidates()
returns jsonb
language sql
stable
security definer set search_path = public
as $$
  select coalesce(jsonb_agg(jsonb_build_object('tracking_no', g.tracking_no, 'codes', g.codes) order by g.first_at), '[]'::jsonb)
    from (select i.tracking_no, jsonb_agg(r.code order by r.code) codes, min(r.pickup_at) first_at
            from public.myr_refund_requests r
            join public.myr_order_items i on i.id = r.order_item_id
           where public.myr_claim_status_open(r.status)
             and public.myr_claim_pickup_state(r, i) = 'requested'
           group by i.tracking_no) g
$$;
revoke all on function public.myr_app_claim_pickup_sync_candidates() from public, anon, authenticated;
grant execute on function public.myr_app_claim_pickup_sync_candidates() to service_role;

-- 회수 운송장 기록 — 접수됨(운송장 없음) 요청만 · 운송장 형식은 송장과 같은 규칙
create or replace function public.myr_app_claim_pickup_tracking(p_codes text[], p_tracking_no text)
returns jsonb
language plpgsql
volatile
security definer set search_path = public
as $$
declare
  v_tracking text := public.myr_tracking_no(p_tracking_no);
  v_n        integer;
begin
  if not public.myr_tracking_ok(v_tracking) then return jsonb_build_object('ok', false, 'code', 'BAD_TRACKING'); end if;
  update public.myr_refund_requests r
     set pickup_tracking_no = v_tracking, pickup_tracking_at = now()
   where r.id in (select r2.id
                    from public.myr_refund_requests r2
                    join public.myr_order_items i2 on i2.id = r2.order_item_id
                   where r2.code = any (select lower(btrim(c)) from unnest(coalesce(p_codes, '{}'::text[])) c)
                     and public.myr_claim_pickup_state(r2, i2) = 'requested');
  get diagnostics v_n = row_count;
  if v_n = 0 then return jsonb_build_object('ok', false, 'code', 'NOT_READY'); end if;
  return jsonb_build_object('ok', true, 'count', v_n);
end;
$$;
revoke all on function public.myr_app_claim_pickup_tracking(text[], text) from public, anon, authenticated;
grant execute on function public.myr_app_claim_pickup_tracking(text[], text) to service_role;

-- 0133 정의 → 'pickup'(회수 상태 · 접수 코드 · 시각 · 실패 · 회수 운송장) 추가 — 나머지 값 그대로
create or replace function public.myr_refund_request_json(r public.myr_refund_requests)
returns jsonb
language sql
stable
security definer set search_path = public
as $function$
  select jsonb_build_object(
    'id', r.id, 'code', r.code, 'status', r.status, 'open', public.myr_claim_status_open(r.status), 'step', public.myr_refund_request_step(r),
    -- 0116: 크리에이터 답변을 기다리는지 · 답변 기한(설정 myr_claim_answer · 기다릴 때만) — 콘솔 탭 · 대기 수 · 기한 문구가 상태 · 날짜로 다시 판정하지 않는다
    'waiting', public.myr_claim_waiting(r), 'due', public.myr_claim_due_json(r, now()),
    'kind', r.kind, 'reason', r.reason, 'qty', r.qty, 'note', r.note, 'photos', to_jsonb(r.photos),
    'options', to_jsonb(public.myr_refund_request_options(r.kind, r.reason)),
    -- 처리 방법마다 회수가 필요한가(승인과 같은 함수) — 콘솔 처리 방법 안내가 사유로 다시 판정하지 않는다
    'option_collects', coalesce((select jsonb_object_agg(x, public.myr_claim_resolution_collects(x, r.reason)) from unnest(public.myr_refund_request_options(r.kind, r.reason)) x), '{}'::jsonb),
    -- 0105: 환불이 나가는 처리마다 뺄 왕복 배송비(승인과 같은 함수) · 차감 뒤 0원 이하라 고를 수 없으면 null — 콘솔 예상 금액 · 선택지가 처리 방법으로 다시 판정하지 않는다
    'option_deductions', coalesce((select jsonb_object_agg(x, case when public.myr_claim_option_blocked(r, x) then null else public.myr_claim_option_deduction(r, x) end)
                                     from unnest(public.myr_refund_request_options(r.kind, r.reason)) x where public.myr_claim_resolution_refunds(x)), '{}'::jsonb),
    'resolution', r.resolution, 'message', r.message, 'decided_at', r.decided_at,
    'needs_collect', r.needs_collect, 'collected_at', r.collected_at,
    -- 0142: 이벗 회수 — 상태(myr_claim_pickup_state · 회수 단계가 아니면 null) · 접수 · 실패 · 회수 운송장
    'pickup', jsonb_build_object('state', public.myr_claim_pickup_state(r, i), 'code', r.pickup_code, 'at', r.pickup_at,
                                 'failed_at', r.pickup_failed_at, 'fail_reason', r.pickup_fail_reason,
                                 'tracking_no', r.pickup_tracking_no, 'tracking_at', r.pickup_tracking_at),
    'needs_reship', r.needs_reship, 'reship_courier', r.reship_courier, 'reship_tracking_no', r.reship_tracking_no, 'reshipped_at', r.reshipped_at,
    'needs_refund', r.needs_refund, 'deduction', r.deduction, 'return_fee', public.myr_refund_request_fee_due(r),
    'refund_amount', r.refund_amount, 'refunded_at', r.refunded_at, 'done_at', r.done_at, 'created_at', r.created_at,
    'amount', public.myr_line_amount(i.unit_price, r.qty),
    -- 환불이 끝난 요청을 결제 기준으로 — 결제 금액(상품 + 함께 돌려준 처음 배송비) = 환불액 + 차감 · 환불 전이면 refund_paid null · shipping_back 0
    'refund_paid', public.myr_claim_refund_paid(r),
    'shipping_back', greatest(public.myr_claim_refund_paid(r) - public.myr_line_amount(i.unit_price, r.qty), 0),
    'buyer_name', o.buyer_name,
    'buyer_phone', public.myr_mask_phone(coalesce(o.buyer_phone, o.shipping ->> 'phone')),
    'order', jsonb_build_object('id', o.id, 'code', o.code, 'status', o.status, 'paid_at', o.paid_at, 'is_member', o.user_id is not null,
                                'shipping_fee', o.shipping_fee,
                                'item', jsonb_build_object('id', i.id, 'name', i.product_name, 'option', i.option_name, 'qty', i.qty, 'unit_price', i.unit_price, 'amount', i.amount,
                                                           'refunded_qty', i.refunded_qty, 'status', i.status, 'ship_status', i.ship_status,
                                                           'courier', i.courier, 'tracking_no', i.tracking_no,
                                                           'shipped_at', i.shipped_at, 'delivered_at', i.delivered_at),
                                -- 같은 주문에서 같은 크리에이터의 다른 줄(요청이 걸리지 않은 상품 포함) — 콘솔 "주문 · 배송" 칸의 "함께 주문한 상품".
                                --   다른 크리에이터 줄은 싣지 않는다(콘솔 주문 탭과 같은 범위) · 남은 수량 · 살아 있는 줄 · 열린 요청은 기존 판정 함수 값
                                'others', coalesce((select jsonb_agg(jsonb_build_object(
                                                     'id', x.id, 'name', x.product_name, 'option', x.option_name, 'qty', x.qty, 'amount', x.amount,
                                                     'refunded_qty', x.refunded_qty, 'has_refund', public.myr_line_has_refund(x), 'status', x.status, 'ship_status', x.ship_status,
                                                     'left_qty', public.myr_line_left(x), 'live', public.myr_line_live(x), 'delivered_at', x.delivered_at,
                                                     'claim', public.myr_line_open_claim(x))
                                                   order by x.created_at, x.id)
                                                     from public.myr_order_items x
                                                    where x.order_id = o.id and x.seller_id = r.seller_id and x.id <> r.order_item_id), '[]'::jsonb)),
    'product', (select jsonb_build_object('id', p.id, 'code', p.code, 'name', p.name, 'tile', p.tile, 'icon', p.icon, 'thumb_url', p.thumb_url) from public.myr_products p where p.id = r.product_id),
    'seller', (select jsonb_build_object('id', s.id, 'name', s.name, 'handle', s.handle) from public.sellers s where s.id = r.seller_id))
    from public.myr_orders o
    join public.myr_order_items i on i.id = r.order_item_id
   where o.id = r.order_id
$function$;
revoke all on function public.myr_refund_request_json(public.myr_refund_requests) from public, anon, authenticated;
grant execute on function public.myr_refund_request_json(public.myr_refund_requests) to service_role;
