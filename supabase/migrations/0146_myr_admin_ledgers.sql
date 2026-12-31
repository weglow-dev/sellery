-- ============================================================
-- 0146 · MYR 운영 콘솔 제조금액 원장 읽기 — 목록 · 상세 · 홈/메뉴 숫자(docs/myr-admin-plan.md §4 · screens §10-1 · 작업 순서 8a)
--
--   운영 콘솔(apps/myr-admin) 정산 › 제조금액 원장 화면을 목 데이터에서 실데이터로. 읽기만 — 돈 계산은 새로 쓰지 않는다
--   (제조금액 합 · 상계 · 남은 금액 · 갚은 비율 · 보증금은 기존 myr_mfg_* 함수 그대로).
--   [제조금액 입력] · [제조 차수 추가] · [정정] 쓰기는 다음 단계(8b).
--
--   판정
--   myr_product_ledger_shown(p)          원장 화면이 다루는 상품 — 판매 중 · 일시중지 · (원장이 있는) 판매 종료.
--                                        0130 myr_admin_product_console 의 show_ledger 식을 이름 붙여 옮겼다(상품 관리 원장 칸과 같은 기준)
--   myr_mfg_repay_state(product_id)      원장 상환 상태 — none(살아 있는 차수 없음) · repay(상환 중) · done(다 갚음 · myr_mfg_paid_off(myr_mfg_remaining))
--   myr_admin_ledger_state(p)            원장 탭 — 위 상태 · 원장 화면이 다루지 않는 상품이면 null
--   myr_mfg_batch_state(b)               차수 하나의 보증금 상태 — void(무효) · refunded(환급 완료) · held(보관 중) · unpaid(입금 확인 전) — 차수 표 "환급" 칸
--   myr_settlement_held_of(product_id)   그 상품의 보류된 정산 줄(정산월 목록 · 정산금 합) · 없으면 null.
--                                        0129 myr_mfg_pending 안의 합계 식을 꺼냈다 — 원장 줄 "10월분 정산금 ₩… 보류 중" 과 같이 쓴다
--   myr_mfg_offsets(product_id)          상계 이력 — 확정된 정산 줄 중 상계가 있는 것(정산월 · 상계 · 남은 제조금액) · 최근 회차부터
--   myr_admin_settle_next(now)           다음 정산(정산월 · 시각 · 남은 날 수) — 크리에이터 정산 미리보기와 같은 myr_settlement_next(정산 시각 settle_at 포함)
--
--   응답
--   myr_admin_ledger_summary(product_id) 원장 요약(합 · 상계 · 남은 금액 · 갚은 비율 · 다 갚음 · 보증금) · 원장이 없으면 null.
--                                        0132 myr_app_admin_product 가 안에서 만들던 값 — 상품 상세 원장 칸 · 원장 목록 · 원장 상세가 같이 쓴다
--   myr_admin_ledger_row(p, s)           원장 줄 — 상품 · 크리에이터 · 탭 상태 · 요약 · 보류된 정산
--   myr_app_admin_ledgers(tab, q, now)   목록 + 탭 숫자(검색과 관계없이 전체) + 다음 정산 — 거부: BAD_TAB
--   myr_app_admin_ledger(product_id, now) 상세(줄 + 제조 차수 + 상계 이력 + 보증금 비율 + 다음 정산) — 거부: NOT_FOUND
--   myr_app_admin_ledger_counts()        홈 칩 "제조금액 미입력" · 정산 메뉴 배지 = 제조금액 없음 탭 건수
--
--   다시 정의(결과 같음)
--   myr_admin_product_console            0130 정의 → show_ledger 를 myr_product_ledger_shown 으로
--   myr_mfg_pending                      0129 정의 → 보류 줄 합계를 myr_settlement_held_of 로
--   myr_app_admin_product                0132 정의 → 원장 요약을 myr_admin_ledger_summary 로
--   myr_settlement_next                  0106 정의 + settle_at(다음 회차가 정산 시각까지 · drop → create) — myr_settlement_settle_at 을 부르는 곳은 여기 하나
--   myr_settlement_preview               0116 정의 → settle_at 을 myr_settlement_next 의 값으로
--   myr_app_seller_settlements_of_user   0116 정의 → 원장 카드 paid_off 를 myr_mfg_repay_state(p.id) = 'done' 으로("다 갚음" 판정의 주인 하나)
--
--   새 RPC 는 service_role 만(anon · authenticated EXECUTE 없음). 재실행 가능.
-- ============================================================

-- ── 1. 판정 ─────────────────────────────────────────────

create or replace function public.myr_product_ledger_shown(p public.myr_products)
returns boolean
language sql
stable
set search_path = public
as $$
  select public.myr_product_status_approved(p.status) or (p.status = 'ended' and public.myr_mfg_has_ledger(p.id))
$$;
revoke all on function public.myr_product_ledger_shown(public.myr_products) from public, anon, authenticated;

-- 0130 정의 → show_ledger 를 myr_product_ledger_shown 으로(결과 같음 · 나머지 그대로)
create or replace function public.myr_admin_product_console(p public.myr_products, rv public.myr_product_revisions, p_now timestamptz default now())
returns jsonb
language sql
stable
as $$
  with f as (
    select public.myr_product_pending(p) as is_new,
           coalesce(public.myr_product_status_approved(p.status) and rv.id is not null and public.myr_revision_pending(rv), false) as is_rev,
           public.myr_product_status_approved(p.status) as approved,
           public.myr_product_listed(p) as listed,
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
    'can', public.myr_admin_product_can(p),
    'stock_locked', public.myr_product_stock_locked(p),
    'was_approved', public.myr_product_was_approved(p),
    'has_ledger', w.has_ledger,
    -- 상품 관리 원장 칸 — 승인된 상품은 늘(없으면 "제조금액 입력" 안내) · 판매 종료는 원장이 있을 때만
    'show_ledger', public.myr_product_ledger_shown(p))
    from w
$$;
revoke all on function public.myr_admin_product_console(public.myr_products, public.myr_product_revisions, timestamptz) from public, anon, authenticated;

create or replace function public.myr_mfg_repay_state(p_product_id uuid)
returns text
language sql
stable
set search_path = public
as $$
  select case when not public.myr_mfg_has_ledger(p_product_id) then 'none'
              when public.myr_mfg_paid_off(public.myr_mfg_remaining(p_product_id)) then 'done'
              else 'repay' end
$$;
revoke all on function public.myr_mfg_repay_state(uuid) from public, anon, authenticated;

-- 0116 정의 → 크리에이터 정산 탭 원장 카드의 paid_off 를 myr_mfg_repay_state 로(결과 같음 · 나머지 그대로 — "다 갚음" 판정의 주인을 하나로)
create or replace function public.myr_app_seller_settlements_of_user(p_user uuid, p_now timestamptz default now())
returns jsonb
language sql
stable
security definer set search_path = public
as $$
  select jsonb_build_object(
    'settle_status', s.myr_settle_status,
    -- 다음 정산 보류 이유(크리에이터 쪽 · myr_seller_hold_reason) — 배너 · 다음 정산 상태
    'next_hold', public.myr_seller_next_hold_json(s.id),
    'preview', pv.v,
    'ledgers', lg.v,
    -- 제조금액 · 보증금 탭 머리 — 남은 제조금액 합 · 돌려받을 보증금 합(상품별 값의 합 · 화면이 더하지 않는다)
    'ledger_total', jsonb_build_object(
      'remaining', coalesce((select sum((e ->> 'remaining')::int) from jsonb_array_elements(lg.v) e), 0),
      'deposit_held', coalesce((select sum((e ->> 'deposit_held')::int) from jsonb_array_elements(lg.v) e), 0)),
    -- 월별 내역(최근 순) — 카드 하나 = 그 회차. 지급액은 그 회차 내 지급 건 금액(myr_payout_amount · 0101).
    --   카드 줄 = myr_settlement_card_rows. 내 줄이 다른 회차 지급 건에서 나갔으면 released_in(합계 제외),
    --   확정됐지만 아직 지급 건이 없으면 next_payout(다음 정산에서 지급 · 합계 제외). 합계는 이 회차 지급 건에 담긴 줄만(counted)
    'months', coalesce((select jsonb_agg(m.j order by m.month desc) from (
                 select u.month, jsonb_build_object(
                   'month', to_char(u.month, 'YYYY-MM'),
                   'settled_at', u.cutoff_at,
                   'pay_at', public.myr_settlement_pay_at(u.month),
                   'payout_status', (public.myr_payout_of(u.id, s.id)).status,
                   -- 이체한 날(지급 완료일 때 · 0103) — 화면은 이 날을 지급일로 보여 준다
                   'paid_on', (public.myr_payout_of(u.id, s.id)).paid_on,
                   -- 0111: 크리에이터에게 보이는 상태 문구(자동 이체 상태 포함 · myr_payout_creator_label) · 지급 예정 시각(지급할 수 있으면 다음 오후 1시) · 이체 상태(실패 종류는 크리에이터용으로 합친 값)
                   'payout_label', coalesce(public.myr_payout_creator_label(public.myr_payout_of(u.id, s.id)), public.myr_payout_status_label('none')),
                   'pay_due_at', public.myr_payout_pay_due_at(public.myr_payout_of(u.id, s.id), p_now),
                   'transfer', public.myr_payout_transfer_json(public.myr_payout_of(u.id, s.id)),
                   -- 보류 이유 전부(0104 · 사업자 정보와 세금계산서가 같이 걸리면 둘 다 · 크리에이터에게는 문구만 · 운영 메모는 싣지 않는다)
                   'holds', public.myr_payout_holds_json(public.myr_payout_of(u.id, s.id)),
                   -- 세금계산서(0104) — 합계 · 공급가액 · 세액 · 작성일자 · 발행 기한 · 상태 · 제출 가능
                   'invoice', public.myr_payout_invoice_json(public.myr_payout_of(u.id, s.id), p_now),
                   'total', jsonb_build_object(
                     'sales', coalesce(sum(x.sales) filter (where x.counted), 0), 'refund_adj', coalesce(sum(x.refund_adj) filter (where x.counted), 0),
                     'net_sales', public.myr_settlement_net_sales(coalesce(sum(x.sales) filter (where x.counted), 0)::int, coalesce(sum(x.refund_adj) filter (where x.counted), 0)::int),
                     'settle', coalesce(sum(x.settle) filter (where x.counted), 0),
                     'offset', coalesce(sum(x.offset_amount) filter (where x.counted), 0), 'deposit_refund', coalesce(sum(x.deposit_refund) filter (where x.counted), 0),
                     'payout', public.myr_payout_amount(public.myr_payout_of(u.id, s.id)),
                     'held', count(*) filter (where x.held)),
                   -- 0116: 이 달 합계의 정산 비율 — 합계에 들어간 줄의 비율이 하나면 그 값(설정이 바뀐 달이 섞이면 null · 화면은 "정산금"만)
                   'pct', public.myr_settlement_card_pct(array_agg(x.pct) filter (where x.counted)),
                   'rows', jsonb_agg(jsonb_build_object(
                     'product', jsonb_build_object('id', p.id, 'code', p.code, 'name', p.name, 'tile', p.tile, 'icon', p.icon, 'thumb_url', p.thumb_url),
                     'status', x.status, 'origin', to_char(x.origin, 'YYYY-MM'), 'released_in', to_char(x.released_in, 'YYYY-MM'), 'next_payout', x.next_payout,
                     'counted', x.counted, 'releasable', x.releasable,
                     'pct', x.pct, 'sales', x.sales, 'refund_adj', x.refund_adj, 'carry_in', x.carry_in, 'carry_out', x.carry_out,
                     'settle', x.settle, 'offset', x.offset_amount, 'mfg_after', x.mfg_after, 'deposit_refund', x.deposit_refund, 'payout', x.payout)
                     order by x.origin nulls first, p.name)) as j
                   from public.myr_settlement_runs u
                   cross join lateral (
                     -- 카드 줄 = myr_settlement_card_rows(그 회차의 내 줄 + 그 회차 지급 건에 담긴 지난 달 줄)
                     select r.product_id, r.status, case when c.origin then ro.month end as origin,
                            (select l.month from public.myr_settlement_runs l where l.id = c.paid_later_run) as released_in,
                            public.myr_settlement_row_payable(r) as next_payout, c.counted, public.myr_settlement_row_releasable(r) as releasable,
                            public.myr_settlement_row_held(r) as held,
                            r.pct, r.sales, r.refund_adj, r.carry_in, r.carry_out, r.settle, r.offset_amount, r.mfg_after, r.deposit_refund, r.payout
                       from public.myr_settlement_card_rows(s.id, u.id) c
                       join public.myr_settlement_rows r on r.id = c.row_id
                       join public.myr_settlement_runs ro on ro.id = r.run_id
                   ) x
                   join public.myr_products p on p.id = x.product_id
                  group by u.id, u.month, u.cutoff_at) m), '[]'::jsonb))
    from public.sellers s
    cross join lateral (select public.myr_settlement_preview(s.id, p_now) as v) pv
    cross join lateral (
      -- 제조 원장 — 원장이 있거나 · 정산 줄이 있거나 · 팔린 적이 있는 내 상품(원장 없이 팔렸으면 "제조금액 확인 중"으로 보인다)
      select coalesce((select jsonb_agg(jsonb_build_object(
                 'product', jsonb_build_object('id', p.id, 'code', p.code, 'name', p.name, 'tile', p.tile, 'icon', p.icon, 'thumb_url', p.thumb_url),
                 'has_ledger', public.myr_mfg_has_ledger(p.id),
                 'batches', coalesce((select jsonb_agg(jsonb_build_object('seq', b.seq, 'amount', b.amount, 'deposit_amount', b.deposit_amount,
                                                                          'deposit_paid', public.myr_mfg_batch_deposit_paid(b), 'deposit_refunded', public.myr_mfg_batch_deposit_refunded(b))
                                                       order by b.seq)
                                        from public.myr_mfg_batches b where b.product_id = p.id and public.myr_mfg_batch_live(b)), '[]'::jsonb),
                 'total', public.myr_mfg_total(p.id),
                 'offset', public.myr_mfg_offset_total(p.id),
                 'remaining', public.myr_mfg_remaining(p.id),
                 -- 갚은 비율(0103 · myr_mfg_repaid_pct) — 원장 카드 글자 · 막대
                 'repaid_pct', public.myr_mfg_repaid_pct(p.id),
                 -- 상환 완료 = 원장 상환 상태 done(myr_mfg_repay_state · 0146 — 운영 콘솔 원장과 같은 함수) — 화면이 remaining 을 비교하지 않는다
                 'paid_off', public.myr_mfg_repay_state(p.id) = 'done',
                 -- 보증금 합 — myr_mfg_deposits 하나(맡김 = 입금 확인 · 환급 전 · 전체 = 환급 전 · 입금 전 포함) · 화면이 빼고 더하지 않는다
                 'deposit_paid', d.paid, 'deposit_unpaid', d.unpaid, 'deposit_refunded', d.refunded, 'deposit_held', d.held, 'deposit_total', d.total, 'deposit_state', d.state,
                 -- 다음 정산 상환 예정 = 다음 정산 예상 줄(보류 해제분 포함)의 그 상품 상계 합
                 'next_offset', coalesce((select sum((e ->> 'offset')::int) from jsonb_array_elements(pv.v -> 'rows') e where e #>> '{product,id}' = p.id::text), 0))
               order by p.created_at)
               from public.myr_products p
               cross join lateral public.myr_mfg_deposits(p.id) d
              where p.seller_id = s.id and p.deleted_at is null
                and (public.myr_mfg_has_ledger(p.id) or exists (select 1 from public.myr_settlement_rows r where r.product_id = p.id)
                     or exists (select 1 from public.myr_order_items i join public.myr_orders o on o.id = i.order_id
                                 where i.product_id = p.id and public.myr_line_paid(o, i)))), '[]'::jsonb) as v
    ) lg
   where s.user_id = p_user and p_user is not null
$$;
revoke all on function public.myr_app_seller_settlements_of_user(uuid, timestamptz) from public, anon, authenticated;
grant execute on function public.myr_app_seller_settlements_of_user(uuid, timestamptz) to service_role;

create or replace function public.myr_admin_ledger_state(p public.myr_products)
returns text
language sql
stable
set search_path = public
as $$
  select case when public.myr_product_ledger_shown(p) then public.myr_mfg_repay_state(p.id) end
$$;
revoke all on function public.myr_admin_ledger_state(public.myr_products) from public, anon, authenticated;

create or replace function public.myr_mfg_batch_state(b public.myr_mfg_batches)
returns text
language sql
stable
as $$
  select case when not public.myr_mfg_batch_live(b) then 'void'
              when public.myr_mfg_batch_deposit_refunded(b) then 'refunded'
              when public.myr_mfg_batch_deposit_held(b) then 'held'
              else 'unpaid' end
$$;
revoke all on function public.myr_mfg_batch_state(public.myr_mfg_batches) from public, anon, authenticated;

create or replace function public.myr_settlement_held_of(p_product_id uuid)
returns jsonb
language sql
stable
set search_path = public
as $$
  select case when count(*) > 0 then
           jsonb_build_object('months', jsonb_agg(to_char(u.month, 'YYYY-MM') order by u.month), 'settle', sum(r.settle)::integer) end
    from public.myr_settlement_rows r join public.myr_settlement_runs u on u.id = r.run_id
   where r.product_id = p_product_id and public.myr_settlement_row_held(r)
$$;
revoke all on function public.myr_settlement_held_of(uuid) from public, anon, authenticated;

-- 0129 정의 → 보류 줄 합계를 myr_settlement_held_of 로(결과 같음 · 운영 스크립트 myr-settle.mjs pending)
create or replace function public.myr_mfg_pending()
returns jsonb
language sql
stable
security definer set search_path = public
as $$
  select jsonb_build_object(
    'held', coalesce((select jsonb_agg(jsonb_build_object('product', jsonb_build_object('id', p.id, 'code', p.code, 'name', p.name),
                                                          'seller', jsonb_build_object('name', s.name, 'handle', s.handle),
                                                          'months', h.v -> 'months', 'settle', h.v -> 'settle') order by p.code)
                        from public.myr_products p
                        join public.sellers s on s.id = p.seller_id
                        cross join lateral (select public.myr_settlement_held_of(p.id) as v) h
                       where h.v is not null), '[]'::jsonb),
    'no_ledger', coalesce((select jsonb_agg(jsonb_build_object('product', jsonb_build_object('id', p.id, 'code', p.code, 'name', p.name),
                                                               'seller', jsonb_build_object('name', s.name, 'handle', s.handle), 'status', p.status) order by p.code)
                             from public.myr_products p join public.sellers s on s.id = p.seller_id
                            where public.myr_product_was_approved(p)
                              and not public.myr_mfg_has_ledger(p.id)), '[]'::jsonb))
$$;
revoke all on function public.myr_mfg_pending() from public, anon, authenticated;
grant execute on function public.myr_mfg_pending() to service_role;

create or replace function public.myr_mfg_offsets(p_product_id uuid)
returns jsonb
language sql
stable
set search_path = public
as $$
  select coalesce(jsonb_agg(jsonb_build_object('month', to_char(u.month, 'YYYY-MM'), 'offset', r.offset_amount, 'after', r.mfg_after) order by u.month desc), '[]'::jsonb)
    from public.myr_settlement_rows r join public.myr_settlement_runs u on u.id = r.run_id
   where r.product_id = p_product_id and public.myr_settlement_row_confirmed(r) and r.offset_amount > 0
$$;
revoke all on function public.myr_mfg_offsets(uuid) from public, anon, authenticated;

-- 0106 정의 + settle_at — 다음 회차가 정산 시각까지 갖는다(정산월 · 대상 끝 · 정산 시각을 한 번에 · 같은 now).
--   전에는 미리보기가 정산월을 받아 myr_settlement_settle_at 을 따로 이어 불렀다 — 이어 부르는 곳이 둘이 되지 않게 여기 한 곳에서(백엔드 원칙 2).
--   돌려주는 칸이 늘어 다시 만든다(drop → create · 같은 트랜잭션) — month · end_at 은 0106 식 그대로
drop function if exists public.myr_settlement_next(timestamptz);
create function public.myr_settlement_next(p_now timestamptz default now())
returns table (month date, end_at timestamptz, settle_at timestamptz)
language sql
stable
as $$
  select n.month, n.end_at, public.myr_settlement_settle_at(n.month, p_now)
    from (select coalesce(d.due, greatest(public.myr_kst_month(p_now), public.myr_settlement_after_last())) as month,
                 case when d.due is not null then public.myr_settlement_month_end(d.due) else p_now end as end_at
            from (select public.myr_settlement_due(p_now) as due) d) n
$$;
revoke all on function public.myr_settlement_next(timestamptz) from public, anon, authenticated;

-- 0116 정의 → 정산 시각을 myr_settlement_next 의 settle_at 으로(결과 같음 · 나머지 그대로)
create or replace function public.myr_settlement_preview(p_seller uuid, p_now timestamptz default now())
returns jsonb
language plpgsql
stable
security definer set search_path = public
as $$
declare
  v_month  date;
  v_end    timestamptz;
  v_settle_at timestamptz;
  v_rows   jsonb := '[]'::jsonb;
  pr       record;
  pc       record;
  oc       record;
  hr       record;
  v_offset integer;
  v_refund integer;
  v_payout integer;
  v_prior  jsonb := '{}'::jsonb;   -- 상품 → { offset: 앞선 줄 상계 합, refunded: 보증금 환급 여부 } (회차가 실제로 확정하는 순서를 따라간다)
  v_po     integer;
  v_pr     boolean;
begin
  select n.month, n.end_at, n.settle_at into v_month, v_end, v_settle_at from public.myr_settlement_next(p_now) n;
  -- 0) 이미 확정됐지만 아직 지급 건에 안 들어간 줄(운영이 먼저 확정한 보류 등 · 0101) — 다음 회차 지급 건에 들어간다. 금액은 확정된 값 그대로
  for hr in
    select r.*, u.month as origin, public.myr_settlement_row_lines(r) as lines
      from public.myr_settlement_rows r join public.myr_settlement_runs u on u.id = r.run_id
     where r.seller_id = p_seller and public.myr_settlement_row_payable(r)
     order by u.month, r.product_id
  loop
    v_rows := v_rows || jsonb_build_object(
      'product', (select jsonb_build_object('id', p.id, 'code', p.code, 'name', p.name, 'tile', p.tile, 'icon', p.icon, 'thumb_url', p.thumb_url) from public.myr_products p where p.id = hr.product_id),
      'status', 'estimated', 'origin', to_char(hr.origin, 'YYYY-MM'), 'lines', hr.lines, 'pct', hr.pct,
      'sales', hr.sales, 'refund_adj', hr.refund_adj, 'carry_in', hr.carry_in, 'settle', hr.settle,
      'offset', hr.offset_amount, 'deposit_refund', hr.deposit_refund, 'payout', hr.payout, 'counted', true, 'releasable', false);
  end loop;
  -- 1) 보류 해제 예정 — 제조금액이 들어온 지난 보류 줄(정산월 순서 · 다음 회차가 먼저 확정한다)
  for hr in
    select r.*, u.month as origin, public.myr_settlement_row_lines(r) as lines
      from public.myr_settlement_rows r join public.myr_settlement_runs u on u.id = r.run_id
     where r.seller_id = p_seller and public.myr_settlement_row_releasable(r)
     order by u.month, r.product_id
  loop
    v_po := coalesce((v_prior -> hr.product_id::text ->> 'offset')::int, 0);
    v_pr := coalesce((v_prior -> hr.product_id::text ->> 'refunded')::boolean, false);
    select * into oc from public.myr_settlement_offset_calc(hr.product_id, hr.settle, v_po, v_pr);
    v_prior := v_prior || jsonb_build_object(hr.product_id::text, jsonb_build_object('offset', v_po + oc.offset_amount, 'refunded', v_pr or oc.paid_off));
    v_rows := v_rows || jsonb_build_object(
      'product', (select jsonb_build_object('id', p.id, 'code', p.code, 'name', p.name, 'tile', p.tile, 'icon', p.icon, 'thumb_url', p.thumb_url) from public.myr_products p where p.id = hr.product_id),
      'status', 'estimated', 'origin', to_char(hr.origin, 'YYYY-MM'), 'lines', hr.lines, 'pct', hr.pct,
      'sales', hr.sales, 'refund_adj', hr.refund_adj, 'carry_in', hr.carry_in, 'settle', hr.settle,
      'offset', oc.offset_amount, 'deposit_refund', oc.deposit_refund, 'payout', public.myr_settlement_row_payout(hr.settle, oc.offset_amount, oc.deposit_refund),
      'counted', true, 'releasable', false);
  end loop;
  -- 2) 이번 회차 줄 — 같은 상품이면 앞선 줄의 상계 · 환급 뒤로 이어서
  for pr in
    select n.product_id,
           coalesce(sum(n.amount) filter (where n.kind = 'sale'), 0)::integer as sales,
           coalesce(sum(n.amount) filter (where n.kind = 'refund_adj'), 0)::integer as refund_adj,
           count(*) filter (where n.kind = 'sale') as lines
      from public.myr_settlement_candidates(v_end, p_seller) n group by n.product_id
  loop
    select * into pc from public.myr_settlement_product_calc(pr.product_id, pr.sales, pr.refund_adj);
    if pc.held then
      v_offset := null; v_refund := null; v_payout := null;
    else
      v_po := coalesce((v_prior -> pr.product_id::text ->> 'offset')::int, 0);
      v_pr := coalesce((v_prior -> pr.product_id::text ->> 'refunded')::boolean, false);
      select * into oc from public.myr_settlement_offset_calc(pr.product_id, pc.settle, v_po, v_pr);
      v_offset := oc.offset_amount; v_refund := oc.deposit_refund; v_payout := public.myr_settlement_row_payout(pc.settle, oc.offset_amount, oc.deposit_refund);
    end if;
    v_rows := v_rows || jsonb_build_object(
      'product', (select jsonb_build_object('id', p.id, 'code', p.code, 'name', p.name, 'tile', p.tile, 'icon', p.icon, 'thumb_url', p.thumb_url) from public.myr_products p where p.id = pr.product_id),
      'status', case when pc.held then 'held' else 'estimated' end, 'origin', null, 'lines', pr.lines, 'pct', pc.pct,
      'sales', pr.sales, 'refund_adj', pr.refund_adj, 'carry_in', pc.carry_in, 'settle', pc.settle,
      'offset', v_offset, 'deposit_refund', v_refund, 'payout', v_payout, 'counted', not pc.held, 'releasable', false);
  end loop;
  return jsonb_build_object(
    'month', to_char(v_month, 'YYYY-MM'),
    -- 0116: 지금 정산 비율(platform_settings myr_settlement · 예상 줄과 같은 값) — 화면 "정산금 (N%)"
    'pct', public.myr_settlement_pct(),
    'settle_at', v_settle_at,
    'rows', v_rows,
    'total', jsonb_build_object(
      'sales', coalesce((select sum((e ->> 'sales')::int) from jsonb_array_elements(v_rows) e), 0),
      'refund_adj', coalesce((select sum((e ->> 'refund_adj')::int) from jsonb_array_elements(v_rows) e), 0),
      'net_sales', public.myr_settlement_net_sales(coalesce((select sum((e ->> 'sales')::int) from jsonb_array_elements(v_rows) e), 0)::int,
                                                   coalesce((select sum((e ->> 'refund_adj')::int) from jsonb_array_elements(v_rows) e), 0)::int),
      'settle', coalesce((select sum((e ->> 'settle')::int) from jsonb_array_elements(v_rows) e), 0),
      'offset', coalesce((select sum((e ->> 'offset')::int) from jsonb_array_elements(v_rows) e), 0),
      'deposit_refund', coalesce((select sum((e ->> 'deposit_refund')::int) from jsonb_array_elements(v_rows) e), 0),
      'payout', coalesce((select sum((e ->> 'payout')::int) from jsonb_array_elements(v_rows) e), 0),
      'held', (select count(*) from jsonb_array_elements(v_rows) e where e ->> 'status' = 'held')),
    -- 아직 배송 완료가 아닌 판매(결제됨 · 취소 아님 · 남은 수량) — 배송 완료되면 그 회차에 들어간다
    'undelivered', (select jsonb_build_object('lines', count(*), 'amount', coalesce(sum(public.myr_line_net(i)), 0))
                      from public.myr_order_items i join public.myr_orders o on o.id = i.order_id
                     where i.seller_id = p_seller and public.myr_line_paid(o, i)
                       and public.myr_line_live(i) and i.delivered_at is null));
end;
$$;
revoke all on function public.myr_settlement_preview(uuid, timestamptz) from public, anon, authenticated;
grant execute on function public.myr_settlement_preview(uuid, timestamptz) to service_role;

-- 다음 정산(정산월 · 시각 · 남은 날 수) — 운영 콘솔 원장 머리 "다음 정산 … · D-n". 정산월 · 시각은 myr_settlement_next 그대로(크리에이터 정산 미리보기와 같은 값)
--   남은 날 수는 한국 날짜 차이 — myr_days_since 를 앞뒤 바꿔 부른다
create or replace function public.myr_admin_settle_next(p_now timestamptz default now())
returns jsonb
language sql
stable
set search_path = public
as $$
  select jsonb_build_object('month', to_char(n.month, 'YYYY-MM'), 'at', n.settle_at, 'days', public.myr_days_since(p_now, n.settle_at))
    from public.myr_settlement_next(p_now) n
$$;
revoke all on function public.myr_admin_settle_next(timestamptz) from public, anon, authenticated;

-- ── 2. 응답 ─────────────────────────────────────────────

create or replace function public.myr_admin_ledger_summary(p_product_id uuid)
returns jsonb
language sql
stable
set search_path = public
as $$
  select case when public.myr_mfg_has_ledger(p_product_id) then jsonb_build_object(
           'total', public.myr_mfg_total(p_product_id), 'offset', public.myr_mfg_offset_total(p_product_id), 'remaining', public.myr_mfg_remaining(p_product_id),
           'pct', public.myr_mfg_repaid_pct(p_product_id),   -- 갚은 비율(0103 · 크리에이터 정산 탭 원장 카드와 같은 함수)
           'paid_off', public.myr_mfg_repay_state(p_product_id) = 'done',
           'deposit', (select jsonb_build_object('total', d.total, 'held', d.held, 'refunded', d.refunded, 'state', d.state) from public.myr_mfg_deposits(p_product_id) d)) end
$$;
revoke all on function public.myr_admin_ledger_summary(uuid) from public, anon, authenticated;

-- 0132 정의 → 원장 요약을 myr_admin_ledger_summary 로(결과 같음 · 나머지 그대로)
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
  -- 0146: 원장 요약은 원장 화면과 같은 함수(없으면 null)
  l := public.myr_admin_ledger_summary(p.id);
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

create or replace function public.myr_admin_ledger_row(p public.myr_products, s public.sellers)
returns jsonb
language sql
stable
set search_path = public
as $$
  select jsonb_build_object(
    'id', p.id, 'code', p.code, 'name', p.name, 'status', p.status, 'tile', p.tile, 'icon', p.icon, 'thumb_url', p.thumb_url,
    'seller', jsonb_build_object('id', s.id, 'name', s.name, 'handle', s.handle),
    'state', public.myr_admin_ledger_state(p),
    'ledger', public.myr_admin_ledger_summary(p.id),
    'held', public.myr_settlement_held_of(p.id))
$$;
revoke all on function public.myr_admin_ledger_row(public.myr_products, public.sellers) from public, anon, authenticated;

-- 목록 — 탭 숫자는 검색과 관계없이 전체 · 정렬: 제조금액 없음 → 상환 중 → 상환 완료 · 남은 제조금액 큰 순 · 상품코드
create or replace function public.myr_app_admin_ledgers(p_tab text default 'repay', p_q text default null, p_now timestamptz default now())
returns jsonb
language plpgsql
stable
security definer set search_path = public
as $$
declare
  v_tab text := lower(btrim(coalesce(p_tab, '')));
  v_q   text := nullif(btrim(coalesce(p_q, '')), '');
begin
  if v_tab not in ('repay', 'done', 'none', 'all') then return jsonb_build_object('ok', false, 'code', 'BAD_TAB'); end if;
  return (
    with x as (
      select public.myr_admin_ledger_row(p, s) as r,
             v_q is null or p.name ilike '%' || v_q || '%' or s.name ilike '%' || v_q || '%' or s.handle ilike '%' || v_q || '%' as hit
        from public.myr_products p
        join public.sellers s on s.id = p.seller_id
       where p.deleted_at is null and public.myr_product_ledger_shown(p)
    )
    select jsonb_build_object(
      'ok', true,
      'tabs', jsonb_build_object(
                'repay', (select count(*) from x where x.r ->> 'state' = 'repay'),
                'done',  (select count(*) from x where x.r ->> 'state' = 'done'),
                'none',  (select count(*) from x where x.r ->> 'state' = 'none'),
                'all',   (select count(*) from x)),
      'rows', coalesce((
        select jsonb_agg(x.r order by
                 array_position(array['none', 'repay', 'done'], x.r ->> 'state'),
                 (x.r -> 'ledger' ->> 'remaining')::integer desc nulls last,
                 x.r ->> 'code')
          from x where x.hit and (v_tab = 'all' or x.r ->> 'state' = v_tab)), '[]'::jsonb),
      'next', public.myr_admin_settle_next(p_now))
  );
end;
$$;
revoke all on function public.myr_app_admin_ledgers(text, text, timestamptz) from public, anon, authenticated;
grant execute on function public.myr_app_admin_ledgers(text, text, timestamptz) to service_role;

-- 상세 — 없는 · 삭제된 상품이면 NOT_FOUND. 원장이 없는 상품도 줄은 돌려준다(state none · 화면이 "제조금액이 없어요")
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
    'batches', coalesce((select jsonb_agg(public.myr_mfg_batch_json(b) || jsonb_build_object('state', public.myr_mfg_batch_state(b)) order by b.seq)
                           from public.myr_mfg_batches b where b.product_id = p.id), '[]'::jsonb),
    'offsets', public.myr_mfg_offsets(p.id),
    -- 보증금 비율(운영 설정 · 표 머리 "보증금 (25%)" — 화면이 숫자를 따로 갖지 않는다)
    'deposit_pct', public.myr_deposit_pct(),
    'next', public.myr_admin_settle_next(p_now));
end;
$$;
revoke all on function public.myr_app_admin_ledger(uuid, timestamptz) from public, anon, authenticated;
grant execute on function public.myr_app_admin_ledger(uuid, timestamptz) to service_role;

-- 홈 칩 "제조금액 미입력" · 정산 메뉴 배지 — 제조금액 없음 탭 건수
create or replace function public.myr_app_admin_ledger_counts()
returns jsonb
language sql
stable
security definer set search_path = public
as $$
  select jsonb_build_object('none', (select count(*) from public.myr_products p where p.deleted_at is null and public.myr_admin_ledger_state(p) = 'none'))
$$;
revoke all on function public.myr_app_admin_ledger_counts() from public, anon, authenticated;
grant execute on function public.myr_app_admin_ledger_counts() to service_role;
