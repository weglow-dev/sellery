// 운영 콘솔 교환 · 환불 화면 모양(0143 · 0144 교환 재발송) — apps/myr-admin/src/lib/claim-view.ts
import { describe, expect, it } from 'vitest';
import { claimFromJson, type Claim } from '@sellery/myr-core/claim-rules';
import {
	claimBack,
	claimDetailView,
	claimFailText,
	claimListView,
	claimModal,
	claimTodo,
	collectModeOf,
	collectToast,
	decideToast,
	kindChip,
	kstAt,
	pickupToast,
	reshipToast,
	refundToast,
	routeName,
	stateChip,
	type AdminClaimDetail,
	type AdminClaimRow
} from '../lib/claim-view';
import { csCountsFromJson } from '../lib/inquiry-view';

const prod = { id: 'p1', name: '포도 젤리', tile: 'x', icon: 'grape', thumb_url: null };
const seller = { id: 's1', name: '민지', handle: '@minji' };
const NOPICK = { state: null, route: null, code: null, at: null, failed_at: null, tracking_no: null, tracking_at: null };
const NOFAIL = { failed: false, count: 0, at: null, reason: null };
const NORESHIP = { state: null, route: null, courier: null, tracking_no: null, next_run: null };
const row = (x: Partial<AdminClaimRow> = {}): AdminClaimRow => ({
	kind: 'claim', code: 'rq120', claim_kind: 'refund', status: 'progress', reason: '파손 · 누액', qty: 1, waiting: false, overdue: false, rejected: false,
	due: null, buyer: '박*', order_code: 'myr2461', created_at: '2026-12-04T01:00:00Z', decided_at: '2026-12-04T03:00:00Z', product: prod, option: '30포', seller,
	phase: 'pickup', home_tab: 'refunds', resolution: 'refund', needs_refund: true, needs_collect: true, needs_reship: false, decided_role: 'seller', done_at: null,
	amount: 32000, refund_amount: null, courier: 'CJ대한통운', pickup: NOPICK, refund_fail: NOFAIL, reship: NORESHIP, ...x
});

/** 서버 견적(refundQuote) 모양 — 금액 줄만 쓴다 */
const quote = (amount: number) => ({ amount, paid: amount, goods: amount, shippingBack: 0, deduction: 0 }) as never;
const ITEM = '22222222-2222-4222-8222-222222222222';
const claimJson = (o: Record<string, unknown> = {}) => ({
	id: 'c1', code: 'rq120', status: 'progress', step: 'collect', kind: 'refund', reason: '파손 · 누액', qty: 1, note: '터졌어요', photos: [],
	options: ['refund', 'partial', 'reship'], option_collects: { refund: false, partial: true, reship: false }, option_deductions: { refund: 0, partial: 6000 },
	resolution: 'refund', message: null, decided_at: '2026-12-04T03:00:00Z', decided_role: 'seller', needs_collect: true, collected_at: null,
	pickup: { state: null }, needs_reship: false, reship_courier: null, reship_tracking_no: null, reshipped_at: null, needs_refund: true, deduction: 0, return_fee: 6000,
	refund_amount: null, refunded_at: null, refund_fail: { failed: false, count: 0 }, done_at: null, created_at: '2026-12-04T01:00:00Z', amount: 32000,
	buyer_name: '박*', buyer_phone: null,
	order: { id: 'o1', code: 'myr2461', paid_at: '2026-12-01T00:00:00Z', is_member: true, item: { id: ITEM, name: '포도 젤리', option: '30포', qty: 1, unit_price: 32000, refunded_qty: 0, status: 'PAID', ship_status: 'DELIVERED', courier: 'CJ대한통운', tracking_no: '1111' } },
	product: { id: 'p1', code: 'g', name: '포도 젤리', tile: null, icon: 'grape', thumb_url: null },
	seller: { id: 's1', name: '민지', handle: '@minji' },
	...o
});
const detail = (r: Partial<AdminClaimRow>, c: Record<string, unknown> = {}, x: Partial<AdminClaimDetail> = {}): AdminClaimDetail => ({
	row: row(r), claim: claimFromJson(claimJson(c)) as Claim, messageMax: 300, collectMode: null, optionNext: {}, reshipTypable: false, log: [], photoUrls: [], quotes: { current: quote(32000), options: {} }, ...x
});

describe('처리 방법 이름 — 서버 값(환불이 나가나 · 회수가 필요한가)', () => {
	it('환불 · 반품 · 재발송 · 회수 후 재발송', () => {
		expect([routeName(true, false), routeName(true, true), routeName(false, false), routeName(false, true)]).toEqual(['환불', '반품', '재발송', '회수 후 재발송']);
	});
	it('첫 칩 — 승인 전 · 반려는 요청 종류 · 승인 뒤는 처리 방법(환불 쪽 주황)', () => {
		expect(kindChip(row({ phase: 'waiting', claim_kind: 'exchange' }))).toEqual({ label: '교환', tone: 'plain' });
		expect(kindChip(row({ phase: 'rejected' }))).toEqual({ label: '환불', tone: 'orange' });
		expect(kindChip(row({ phase: 'collect' }))).toEqual({ label: '반품', tone: 'orange' });
		expect(kindChip(row({ phase: 'reship', claim_kind: 'refund', needs_refund: false, needs_collect: false, needs_reship: true }))).toEqual({ label: '재발송', tone: 'plain' });
	});
});

describe('상태 칩 · 운영 할 일 — 서버 phase 그대로', () => {
	it('칩', () => {
		const chip = (x: Partial<AdminClaimRow>) => stateChip(row(x));
		expect([chip({ phase: 'waiting' }), chip({ phase: 'waiting', overdue: true })]).toEqual([{ label: '크리에이터 답변 대기', tone: 'grey' }, { label: '답변 기한 지남', tone: 'red' }]);
		expect([chip({ phase: 'pickup_failed' }), chip({ phase: 'collect' }), chip({ phase: 'refund_failed' }), chip({ phase: 'reship' })].map((c) => c?.label)).toEqual(['회수 신청 실패', '회수 확인 필요', '환불 실패', '자동 발송']);
		expect([chip({ phase: 'done' }), chip({ phase: 'done', needs_refund: false })].map((c) => c?.label)).toEqual(['환불 완료', '교환 완료']);
		// 회수 운송장 전 · 환불 진행 중은 칩 없음(운영 할 일 없음)
		expect([chip({ phase: 'pickup' }), chip({ phase: 'refund' }), chip({ phase: 'progress' })]).toEqual([null, null, null]);
	});
	it('할 일 — 빨강 막힘 · 주황 확인 · 기한 지난 처리 대기는 대행', () => {
		const todo = (x: Partial<AdminClaimRow>) => claimTodo(row(x))?.t ?? null;
		expect([todo({ phase: 'pickup_failed' }), todo({ phase: 'collect' }), todo({ phase: 'refund_failed' }), todo({ phase: 'waiting', overdue: true })]).toEqual(['회수 다시 신청', '회수 확인', '환불 다시', '대신 승인 · 반려']);
		expect([todo({ phase: 'waiting' }), todo({ phase: 'pickup' }), todo({ phase: 'refund' }), todo({ phase: 'done' })]).toEqual([null, null, null, null]);
	});
});

describe('목록', () => {
	const res = (rows: AdminClaimRow[]) => ({ tabs: { exchanges: 1, refunds: 2, collect: 3, done: 4, all: 5 }, collect: 3, collect_refund: 2, collect_reship: 1, rows });
	it('탭 이름 · 건수 · 요약(회수 확인 필요 중 환불 · 재발송)', () => {
		const v = claimListView(res([]), 'exchanges', '');
		expect(v.tabs.map((t) => [t.name, t.count])).toEqual([['교환', 1], ['환불', 2], ['회수 확인 필요', 3], ['완료', 4], ['전체', 5]]);
		expect(v.summary).toBe('회수 확인 필요 3건(환불 2 · 재발송 1)');
		expect([v.empty, claimListView(res([]), 'collect', '').empty, claimListView(res([]), 'all', '포도').empty]).toEqual(['진행 중인 교환이 없어요', '회수 확인을 기다리는 요청이 없어요', '검색 결과가 없어요']);
	});
	it('줄 — 칩 · 메타 · 회수 운송장 · 오른쪽 할 일 · 상세 주소(탭 유지)', () => {
		const r = claimListView(res([row({ phase: 'collect', pickup: { ...NOPICK, state: 'tracking', route: 'ebut', tracking_no: '5551' } })]), 'collect', '').rows[0];
		expect(r.chips).toEqual([{ label: '반품', tone: 'orange' }, { label: '회수 확인 필요', tone: 'orange' }]);
		expect([r.title, r.right, r.rightSub, r.rightSubTone, r.href]).toEqual(['포도 젤리 · 30포 × 1', '₩32,000', '택배 조회 후 회수 확인', 'orange', '/cs/rq120?tab=collect']);
		expect(r.meta.startsWith('RQ120 · MYR2461 · ')).toBe(true);
		expect(r.sub).toBe('민지 · 파손 · 누액 · 회수 운송장 CJ대한통운 5551');
		const f = claimListView(res([row({ phase: 'refund_failed', refund_fail: { ...NOFAIL, failed: true, count: 3 } })]), 'refunds', '').rows[0];
		expect([f.sub, f.rightSub, f.rightSubTone]).toEqual(['민지 · 파손 · 누액 · 환불 3번 실패', '환불 다시', 'red']);
		// 진행 문구가 없으면 승인한 날 · 처리한 쪽(운영 대행이면 운영)
		expect(claimListView(res([row({ phase: 'refund', decided_role: 'admin' })]), 'refunds', '').rows[0].sub).toBe('민지 · 파손 · 누액 · 12월 4일(금) 운영 승인');
	});
	it('회수 진행 문구는 서버 회수 상태 — 칸이 차 있어도 상태를 따른다', () => {
		const sub = (pickup: Partial<AdminClaimRow['pickup']>, phase: AdminClaimRow['phase'] = 'pickup') => {
			const r = claimListView(res([row({ phase, pickup: { ...NOPICK, route: 'ebut', ...pickup } })]), 'all', '').rows[0];
			return [r.sub.split(' · ').slice(3).join(' · '), r.rightSub];
		};
		expect(sub({ state: 'due' })).toEqual(['이벗 회수 신청 대기', '회수 운송장 수집 대기']);
		expect(sub({ state: 'requested', at: '2026-12-04T05:00:00Z' })).toEqual(['회수 접수됨', '회수 운송장 수집 대기']);
		expect(sub({ state: 'requested', at: '2026-12-04T05:00:00Z', code: 'TB9' })[0]).toBe('회수 접수 TB9');
		// 접수 시각이 남아 있어도 서버가 due 라고 하면 신청 대기(화면이 칸으로 다시 가르지 않는다)
		expect(sub({ state: 'due', at: '2026-12-04T05:00:00Z' })[0]).toBe('이벗 회수 신청 대기');
		expect(sub({ state: 'manual', route: 'manual' }, 'collect')).toEqual(['운영 직접 회수', '직접 회수 후 확인']);
		expect(sub({ state: 'tracking', tracking_no: '5551' }, 'collect')).toEqual(['회수 운송장 CJ대한통운 5551', '택배 조회 후 회수 확인']);
	});
});

describe('운송장 없이 [회수 완료] — 서버 collect_mode 그대로(2026-12-29 결정)', () => {
	it('응답 해석 — ready · no_tracking 말고는 null', () => {
		expect([collectModeOf('ready'), collectModeOf('no_tracking'), collectModeOf('tracking'), collectModeOf(null), collectModeOf(1)]).toEqual(['ready', 'no_tracking', null, null, null]);
	});
	it('회수 신청 실패 — [회수 다시 신청] 그대로 + 아래에 [운송장 없이 회수 완료](교환이면 교환 발송 안내)', () => {
		const v = claimDetailView(
			detail({ phase: 'pickup_failed', claim_kind: 'exchange', needs_refund: false, needs_reship: true, pickup: { ...NOPICK, state: 'failed', route: 'ebut', failed_at: '2026-12-05T01:00:00Z' } },
				{ kind: 'exchange', needs_refund: false, needs_reship: true, pickup: { state: 'failed', route: 'ebut', failed_at: '2026-12-05T01:00:00Z' } }, { collectMode: 'no_tracking' })
		);
		expect(v.action).toBe('retry');
		expect(v.noTrack).toEqual({ label: '운송장 없이 회수 완료', sure: '정말 운송장 없이 회수 완료하기', note: '회수 운송장 없이 넘겨요 — 물건을 받은 걸 확인했을 때만 눌러 주세요 · 회수를 확인하면 교환 발송 단계로 넘어가요' });
	});
	it('운송장 대기 — 버튼은 [운송장 없이 회수 완료]만 · 반품이면 환불 금액', () => {
		const v = claimDetailView(detail({ phase: 'pickup', pickup: { ...NOPICK, state: 'requested', route: 'ebut', code: 'RP1', at: '2026-12-05T01:00:00Z' } }, { pickup: { state: 'requested', route: 'ebut', code: 'RP1', at: '2026-12-05T01:00:00Z' } }, { collectMode: 'no_tracking' }));
		expect([v.action, v.armed]).toEqual([null, null]);
		expect(v.noTrack?.note).toBe('회수 운송장 없이 넘겨요 — 물건을 받은 걸 확인했을 때만 눌러 주세요 · 회수를 확인하면 바로 환불돼요 · ₩32,000');
	});
	it('운송장이 나오면 [회수 완료]만(운송장 없이 버튼 없음) · 서버가 못 누른다고 하면(신청 중 · null) 없음', () => {
		const pick = { state: 'tracking', route: 'ebut' as const, code: 'TB1', at: '2026-12-04T05:00:00Z', tracking_no: '5551', tracking_at: '2026-12-05T01:00:00Z' };
		const v = claimDetailView(detail({ phase: 'collect', pickup: { ...NOPICK, ...pick } }, { pickup: pick }, { collectMode: 'ready' }));
		expect([v.action, v.armed?.label, v.noTrack]).toEqual(['collect', '회수 완료', null]);
		const busy = claimDetailView(detail({ phase: 'pickup_failed', pickup: { ...NOPICK, state: 'failed', route: 'ebut' } }, { pickup: { state: 'failed', route: 'ebut' } }, { collectMode: null }));
		expect([busy.action, busy.noTrack]).toEqual(['retry', null]);
	});
	it('타임라인 — 운송장 없이 넘긴 회수 완료는 운영 기록 그대로 표시', () => {
		const v = claimDetailView(
			detail({ phase: 'refund', pickup: { ...NOPICK, route: 'ebut' } }, { step: 'refund', collected_at: '2026-12-06T01:00:00Z', pickup: { state: null, route: 'ebut' } },
				{ log: [{ at: '2026-12-06T01:00:00Z', action: 'collected', detail: { no_tracking: true } }] })
		);
		expect(v.timeline.find((t) => t.text.startsWith('회수 완료'))).toMatchObject({ text: '회수 완료(운영 확인 · 운송장 없이)', who: '운영' });
	});
});

describe('상세 — 단계 · 물류 칸 · 안내 · 버튼은 서버 phase · 금액은 서버 견적', () => {
	it('회수 확인 필요 — [택배 조회](회수 운송장 · 원 주문 택배사) + [회수 완료] · 회수하면 바로 환불 금액', () => {
		const v = claimDetailView(detail({ phase: 'collect', pickup: { ...NOPICK, state: 'tracking', route: 'ebut', code: 'TB1', at: '2026-12-04T05:00:00Z', tracking_no: '5551', tracking_at: '2026-12-05T01:00:00Z' } }, { pickup: { state: 'tracking', route: 'ebut', code: 'TB1', at: '2026-12-04T05:00:00Z', tracking_no: '5551', tracking_at: '2026-12-05T01:00:00Z' } }));
		expect([v.action, v.armed?.label, v.armed?.note]).toEqual(['collect', '회수 완료', '회수를 확인하면 바로 환불돼요 · ₩32,000']);
		expect(v.track).toContain('5551');
		expect(v.side.find((s) => s.k === '운영 할 일')).toMatchObject({ v: '회수 확인', tone: 'orange' });
		expect(v.side.find((s) => s.k === '처리 방법')?.v).toBe('반품');
		expect(v.logi?.chip).toEqual({ label: '운송장 확인 필요', tone: 'orange' });
		expect(v.logi?.steps.map((s) => s.state)).toEqual(['done', 'done', 'now']);
		expect(v.order.find((o) => o.k === '회수 운송장')?.v).toBe('CJ대한통운 5551');
	});
	it('직접 회수(이벗 아닌 주문) — 택배 조회 없음 · 안내 다름', () => {
		const v = claimDetailView(detail({ phase: 'collect', pickup: { ...NOPICK, state: 'manual', route: 'manual' } }, { pickup: { state: 'manual', route: 'manual' } }));
		expect([v.action, v.track, v.notes[0].text?.startsWith('이벗 발송이 아닌 주문')]).toEqual(['collect', null, true]);
		expect(v.logi?.steps.map((s) => s.label)).toEqual(['회수(운영 직접)', '회수 완료(운영 확인)']);
	});
	it('직접 회수를 마친 요청 — 회수 상태는 비어도 서버 회수 방법(route)으로 물류 칸을 그린다', () => {
		// 회수가 끝나면 서버 pickup.state 는 null — 회수 방법이 없으면 이벗 단계로 잘못 그려진다
		const v = claimDetailView(
			detail({ phase: 'refund', pickup: { ...NOPICK, route: 'manual' } }, { step: 'refund', collected_at: '2026-12-06T01:00:00Z', pickup: { state: null, route: 'manual' } })
		);
		expect(v.logi?.steps.map((s) => [s.label, s.state])).toEqual([['회수(운영 직접)', 'todo'], ['회수 완료(운영 확인)', 'done']]);
		expect(v.logi?.rows[0]).toMatchObject({ k: '회수', v: '이벗 발송이 아닌 주문이라 운영이 직접 회수해요' });
		expect(v.logi?.chip).toEqual({ label: '회수 완료', tone: 'grey' });
	});
	it('회수 접수 · 운송장 대기 안내도 서버 회수 상태', () => {
		const note = (state: string) => claimDetailView(detail({ phase: 'pickup', pickup: { ...NOPICK, state, route: 'ebut' } }, { pickup: { state, route: 'ebut' } })).notes[0].text;
		expect([note('due'), note('requested')]).toEqual(['이벗 회수 신청을 기다리고 있어요(5분마다 자동)', '회수 운송장이 나오면 택배 조회로 도착을 확인해요']);
	});
	it('회수 신청 실패 — [회수 다시 신청] · 빨간 상자 · 단계 첫 칸 실패', () => {
		const v = claimDetailView(detail({ phase: 'pickup_failed', pickup: { ...NOPICK, state: 'failed', route: 'ebut', failed_at: '2026-12-04T05:00:00Z' } }, { pickup: { state: 'failed', route: 'ebut', failed_at: '2026-12-04T05:00:00Z', fail_reason: '주소 오류' } }));
		expect(v.action).toBe('retry');
		expect(v.notes[0]).toMatchObject({ tone: 'red' });
		expect(v.notes[0].lines?.[1]).toBe('[회수 다시 신청]을 눌러 다시 신청해 주세요');
		expect(v.logi?.steps[0]).toMatchObject({ label: '회수 접수 실패', state: 'fail' });
		expect(v.timeline.some((t) => t.text === '이벗 회수 신청 실패 · 주소 오류')).toBe(true);
	});
	it('환불 실패(3번) — [환불 다시] · 서버 이유 · 견적 금액', () => {
		const v = claimDetailView(detail({ phase: 'refund_failed', needs_collect: false }, { step: 'refund', needs_collect: false, refund_fail: { failed: true, count: 3, at: '2026-12-05T01:00:00Z', reason: '토스 환불 실패 · 잔액 부족' } }));
		expect([v.action, v.armed?.sure, v.armed?.note]).toEqual(['refund', '정말 환불 다시 하기', '결제 수단으로 ₩32,000을 다시 환불해요']);
		expect(v.notes[0]).toEqual({ tone: 'red', text: '환불이 3번 실패했어요 · 토스 환불 실패 · 잔액 부족' });
		// 회수 없는 환불은 물류 칸이 없다
		expect(v.logi).toBeNull();
	});
	it('처리 대기 — 운영 대행 [반려] [승인] · 답변 기한 · 버튼 없는 단계', () => {
		const v = claimDetailView(detail({ phase: 'waiting', status: 'pending', decided_at: null, resolution: null, needs_refund: false, needs_collect: false, due: { at: '2026-12-06T01:00:00Z', days: 2, overdue: true, urgent: true }, overdue: true }, { status: 'pending', step: 'decide', decided_at: null, resolution: null, needs_collect: false, needs_refund: false }));
		expect([v.action, v.notes[0].text, v.logi]).toEqual(['decide', '운영이 대신 처리해요 — 고객 메일은 크리에이터가 처리할 때와 같아요', null]);
		expect(v.side.find((s) => s.k === '답변 기한')).toMatchObject({ v: '12월 6일(일)까지 · 지남', tone: 'red' });
		expect(claimDetailView(detail({ phase: 'pickup' }, { pickup: { state: 'due' } })).action).toBeNull();
		expect(claimDetailView(detail({ phase: 'refund' }, { step: 'refund' })).action).toBeNull();
	});
	it('타임라인 — 시각 순 · 운영 대행 승인 · 운영이 한 환불은 운영', () => {
		const v = claimDetailView(
			detail({ phase: 'done', decided_role: 'admin' }, { status: 'done', step: null, decided_role: 'admin', collected_at: '2026-12-06T01:00:00Z', refunded_at: '2026-12-06T01:01:00Z', refund_amount: 32000, done_at: '2026-12-06T01:01:00Z' }, { log: [{ at: '2026-12-06T01:01:00Z', action: 'refund', detail: { amount: 32000 } }] })
		);
		expect(v.timeline.map((t) => [t.text, t.who])).toEqual([['환불 요청 접수 · 파손 · 누액', '고객'], ['승인 · 반품', '운영'], ['회수 완료(운영 확인)', '운영'], ['환불 완료 ₩32,000', '운영']]);
	});
	it('타임라인 — 이벗 회수 접수 · 실패는 운영 기록이 그 시각에 있으면 운영([회수 다시 신청]) · 아니면 자동(크론)', () => {
		const at = '2026-12-05T02:00:00Z';
		const pickup = { state: 'requested', route: 'ebut', code: 'RPX1', at };
		const ops = claimDetailView(detail({ phase: 'pickup' }, { pickup }, { log: [{ at: '2026-12-05T02:00:01Z', action: 'pickup', detail: { code: 'RPX1' } }] }));
		expect(ops.timeline.find((t) => t.text.startsWith('이벗 회수 접수'))).toMatchObject({ text: '이벗 회수 접수 · RPX1', who: '운영' });
		const auto = claimDetailView(detail({ phase: 'pickup' }, { pickup }, { log: [{ at: '2026-12-04T02:00:00Z', action: 'pickup', detail: {} }] }));
		expect(auto.timeline.find((t) => t.text.startsWith('이벗 회수 접수'))?.who).toBe('자동');
		const failed = claimDetailView(detail({ phase: 'pickup_failed' }, { pickup: { state: 'failed', route: 'ebut', failed_at: at, fail_reason: '주소 오류' } }, { log: [{ at, action: 'pickup_fail', detail: { reason: '주소 오류' } }] }));
		expect(failed.timeline.find((t) => t.text.startsWith('이벗 회수 신청 실패'))?.who).toBe('운영');
	});
});

describe('교환 재발송(0144) — 서버 교환 발송 상태 · 방법 · 다음 발주 시각 그대로', () => {
	// 12월 31일(목) 오전 11시 KST = 02:00Z
	const NEXT = '2026-12-31T02:00:00Z';
	const ex = { claim_kind: 'exchange' as const, resolution: 'reship' as const, needs_refund: false, needs_collect: false, needs_reship: true, home_tab: 'exchanges' as const };
	const exClaim = { kind: 'exchange', resolution: 'reship', step: 'reship', needs_refund: false, needs_collect: false, needs_reship: true };
	it('시각 글자 — 서버 시각의 시(오전 · 오후)', () => {
		expect([kstAt(NEXT), kstAt('2026-12-31T09:00:00Z'), kstAt(null)]).toEqual(['12월 31일(목) 오전 11시', '12월 31일(목) 오후 6시', '—']);
	});
	it('목록 — 발주 예정 · 이벗 발주됨 · 배송 중 · 발주 실패(빨강 · 운영 할 일)', () => {
		const one = (x: Partial<AdminClaimRow>) => claimListView({ tabs: { exchanges: 1, refunds: 0, collect: 0, done: 0, all: 1 }, collect: 0, collect_refund: 0, collect_reship: 0, rows: [row({ ...ex, ...x })] }, 'exchanges', '').rows[0];
		const due = one({ phase: 'reship', reship: { ...NORESHIP, state: 'due', next_run: NEXT } });
		expect([due.chips, due.sub.split(' · ').slice(3).join(' · '), due.rightSub]).toEqual([[{ label: '재발송', tone: 'plain' }, { label: '자동 발송', tone: 'mint' }], '12월 31일(목) 오전 11시 이벗 교환 발주', '12월 31일(목) 오전 11시 발주 예정']);
		expect(one({ phase: 'reship', reship: { ...NORESHIP, state: 'registered', route: 'ebut' } }).rightSub).toBe('이벗 발주됨 · 재발송 운송장 대기');
		const ship = one({ phase: 'reship', reship: { ...NORESHIP, state: 'shipping', route: 'ebut', courier: '한진택배', tracking_no: '4400' } });
		expect([ship.sub.split(' · ').slice(3).join(' · '), ship.rightSub]).toEqual(['배송 중 · 한진택배 4400', '배송 중 · 한진택배']);
		const failed = one({ phase: 'reship_failed', reship: { ...NORESHIP, state: 'failed', next_run: NEXT } });
		expect([failed.chips[1], failed.rightSub, failed.rightSubTone]).toEqual([{ label: '교환 발주 실패', tone: 'red' }, '이벗 상품 확인', 'red']);
	});
	it('상세 · 발주 예정 — 물류 칸 "발송 예약" · 발주 단계 시각 = 서버 다음 발주 · [송장 직접 입력]은 서버가 허용할 때만', () => {
		const d = (typable: boolean) =>
			claimDetailView(detail({ ...ex, phase: 'reship', reship: { ...NORESHIP, state: 'due', next_run: NEXT } }, { ...exClaim, reship: { state: 'due', next_run: NEXT } }, { reshipTypable: typable }));
		const v = d(true);
		expect(v.logi?.chip).toEqual({ label: '발송 예약', tone: 'grey' });
		expect(v.logi?.steps.map((s) => [s.label, s.state, s.at])).toEqual([
			['교환 접수', 'done', expect.any(String)],
			['교환 발주', 'now', '12월 31일(목) 오전 11시 예정'],
			['재발송 운송장(오후 6시 자동)', 'todo', ''],
			['배송 완료', 'todo', '']
		]);
		expect(v.logi?.rows).toEqual([
			{ k: '교환 주문', v: '12월 31일(목) 오전 11시에 발주해요', tone: 'grey' },
			{ k: '재발송 운송장', v: '오후 6시에 자동으로 받아와요', tone: 'grey' }
		]);
		expect(v.notes[0].text?.startsWith('이벗이 알아서 보내요')).toBe(true);
		expect(v.reship).toMatchObject({ label: '송장 직접 입력', fix: false });
		expect(d(false).reship).toBeNull();
	});
	it('상세 · 발주 실패 — 빨간 상자(이유 · 다시 발주 시각) · 발주 단계 실패 · 칩 빨강', () => {
		const v = claimDetailView(
			detail({ ...ex, phase: 'reship_failed', reship: { ...NORESHIP, state: 'failed', next_run: NEXT } }, { ...exClaim, reship: { state: 'failed', failed_at: '2026-12-30T02:01:00Z', fail_reason: '이벗 서버 오류(HTTP 500)' } }, { reshipTypable: true })
		);
		expect(v.stageChip).toEqual({ label: '교환 발주 실패', tone: 'red' });
		expect(v.logi?.chip).toEqual({ label: '교환 발주 실패', tone: 'red' });
		expect(v.logi?.steps[1]).toMatchObject({ label: '교환 발주 실패', state: 'fail' });
		expect(v.notes[0].lines?.[0]).toContain('이벗 서버 오류(HTTP 500)');
		expect(v.notes[0].lines?.[2]).toBe('해결하면 12월 31일(목) 오전 11시에 다시 발주돼요 · 이벗이 아닌 곳에서 보냈다면 송장을 직접 입력해 주세요');
		expect(v.side.find((s) => s.k === '운영 할 일')).toMatchObject({ v: '이벗 상품 확인', tone: 'red' });
		expect(v.timeline.at(-1)).toMatchObject({ text: '이벗 교환 발주 실패 · 이벗 서버 오류(HTTP 500)', who: '자동' });
	});
	it('상세 · 이벗 배송 중 → 완료 — 단계 시각은 기록 · 타임라인 자동 · 배송 완료', () => {
		const rs = { state: 'shipping', route: 'ebut', ebut_at: '2026-12-31T02:00:00Z' };
		const v = claimDetailView(
			detail({ ...ex, phase: 'reship', reship: { ...NORESHIP, state: 'shipping', route: 'ebut', courier: '한진택배', tracking_no: '4400' } }, { ...exClaim, reship_courier: '한진택배', reship_tracking_no: '4400', reshipped_at: '2026-12-31T09:00:00Z', reship: rs })
		);
		expect(v.logi?.chip).toEqual({ label: '배송 중', tone: 'mint' });
		expect(v.logi?.steps.map((s) => s.state)).toEqual(['done', 'done', 'done', 'now']);
		expect(v.logi?.rows[0].v.startsWith('이벗 발주 ')).toBe(true);
		expect(v.reship).toBeNull();
		const done = claimDetailView(
			detail({ ...ex, phase: 'done', home_tab: 'done', reship: { ...NORESHIP, route: 'ebut', courier: '한진택배', tracking_no: '4400' } }, { ...exClaim, status: 'done', step: null, reship_courier: '한진택배', reship_tracking_no: '4400', reshipped_at: '2026-12-31T09:00:00Z', reship: { route: 'ebut', ebut_at: '2026-12-31T02:00:00Z', delivered_at: '2027-01-02T09:00:00Z' } })
		);
		expect(done.logi?.chip).toEqual({ label: '배송 완료', tone: 'grey' });
		expect(done.timeline.map((t) => [t.text, t.who]).slice(-3)).toEqual([['이벗 교환 발주', '자동'], ['재발송 운송장 · 한진택배 4400 · 고객에게 알림', '자동'], ['배송 완료 · 교환 완료', '자동']]);
	});
	it('상세 · 송장 직접 입력 — 발주 단계 대신 직접 입력 · 타임라인 운영(운영 처리 기록 reship) · [송장 정정]', () => {
		const at = '2026-12-30T05:00:00Z';
		const v = claimDetailView(
			detail({ ...ex, phase: 'reship', reship: { ...NORESHIP, state: 'shipping', route: 'manual', courier: '우체국택배', tracking_no: '6000' } }, { ...exClaim, reship_courier: '우체국택배', reship_tracking_no: '6000', reshipped_at: at, reship: { state: 'shipping', route: 'manual' } }, { reshipTypable: true, log: [{ at, action: 'reship', detail: {} }] })
		);
		expect(v.logi?.steps.map((s) => s.label)).toEqual(['교환 접수', '송장 직접 입력(운영)', '배송 완료(발송 10일 자동)']);
		expect(v.logi?.rows[0]).toEqual({ k: '교환 주문', v: '이벗이 아닌 곳에서 보냈어요(송장 직접 입력)', tone: 'grey' });
		expect(v.notes[0].text).toBe('직접 입력한 송장으로 배송 중이에요 · 발송 10일이 지나면 교환이 완료돼요');
		expect(v.timeline.at(-1)).toMatchObject({ text: '송장 직접 입력 · 우체국택배 6000 · 고객에게 알림', who: '운영' });
		expect(v.reship).toEqual({ label: '송장 정정', info: '정정하면 고객에게 바뀐 운송장으로 다시 알려요 · 교환 완료 시점(발송 10일)은 그대로예요', fix: true, courier: '우체국택배', trackingNo: '6000' });
	});
	it('결과 · 거절 문구', () => {
		expect(reshipToast({ already: false, mailed: true })).toEqual({ text: '송장을 저장했어요 · 배송 중이에요 · 고객에게 운송장을 알렸어요', tone: 'ok' });
		expect(reshipToast({ already: false, mailed: false }).tone).toBe('error');
		expect(reshipToast({ already: true, mailed: false }).text).toBe('이미 같은 송장이에요');
		expect(claimFailText('EBUT_REGISTERED')).toBe('이벗에 이미 교환 발주가 들어갔어요 — 재발송 운송장은 오후 6시에 자동으로 받아와요');
		expect([claimFailText('BAD_COURIER'), claimFailText('BAD_TRACKING')]).toEqual(['택배사를 골라 주세요', '운송장 번호는 숫자 8~30자리예요']);
		expect(claimFailText('RESHIP_BUSY')).toBe('지금 이벗에 교환 발주를 넣는 중이에요 — 두 번 나가지 않게 잠시 뒤 화면을 새로 고쳐 확인해 주세요');
	});
});

describe('승인 · 반려 창', () => {
	it('승인 — 서버 선택지 · 막힌 처리(차감 뒤 0원 이하)는 빼고 · 이름 · 두 번째 확인 문구 · 한도는 서버 값', () => {
		const m = claimModal(detail({ phase: 'waiting' }, { status: 'pending', option_deductions: { refund: 0, partial: null } }, { quotes: { options: { refund: quote(32000) } }, optionNext: { refund: 'refund', reship: 'reship' } }), 'approve');
		expect(m.options?.items.map((o) => [o.id, o.title])).toEqual([['refund', '환불'], ['reship', '재발송']]);
		expect([m.sureInfo.refund, m.sureInfo.reship, m.msg.max, m.msg.required]).toEqual(['정말 승인할까요? 바로 환불돼요 · ₩32,000', '정말 승인할까요? 교환 발송 단계로 바로 넘어가요', 300, false]);
		const p = claimModal(detail({ phase: 'waiting' }, { status: 'pending' }, { optionNext: { partial: 'pickup' } }), 'approve');
		expect(p.sureInfo.partial).toBe('정말 승인할까요? 이벗 회수 신청이 바로 들어가요');
	});
	it('승인 뒤 일은 서버 값 — 같은 반품이라도 이벗 아닌 줄은 직접 회수 · 값이 없으면 짐작하지 않는다', () => {
		// 회수 필요(optionCollects)는 같아도 서버 option_next 가 manual 이면 이벗 회수를 안내하지 않는다
		const manual = claimModal(detail({ phase: 'waiting' }, { status: 'pending' }, { optionNext: { partial: 'manual', refund: 'manual' } }), 'approve');
		expect([manual.sureInfo.partial, manual.sureInfo.refund]).toEqual(['정말 승인할까요? 이벗 발송이 아닌 주문이라 운영이 직접 회수해야 해요', '정말 승인할까요? 이벗 발송이 아닌 주문이라 운영이 직접 회수해야 해요']);
		expect(claimModal(detail({ phase: 'waiting' }, { status: 'pending' }), 'approve').sureInfo.partial).toBe('정말 승인할까요?');
		// 처리 방법 이름은 그대로(회수 필요 · 환불 여부 서버 값)
		expect(manual.options?.items.map((o) => o.title)).toEqual(['환불', '반품', '재발송']);
	});
	it('반려 — 메시지 필수 · 빨강', () => {
		const m = claimModal(detail({ phase: 'waiting' }, { status: 'pending' }, { messageMax: 300 }), 'reject');
		expect([m.options, m.msg.required, m.msg.max, m.sureInfo._]).toEqual([undefined, true, 300, '정말 반려할까요? 고객에게 바로 메일이 가요']);
	});
});

describe('뒤로가기 · 결과 · 거절 문구', () => {
	it('뒤로가기 — 주소의 탭 · 없으면 서버 home_tab', () => {
		expect(claimBack('refunds', null, 'collect')).toEqual({ href: '/cs?tab=collect', label: '교환 · 환불 목록으로' });
		expect(claimBack('refunds', 'inq', 'claims').href).toBe('/cs/inquiries?tab=claims');
		expect([claimBack('inq_claims', null, null).href, claimBack('inq_answered', null, null).href, claimBack('done', null, null).href]).toEqual(['/cs/inquiries?tab=claims', '/cs/inquiries?tab=answered', '/cs?tab=done']);
	});
	it('토스트 — 서버 결과대로', () => {
		expect(decideToast('reject', { next: null }).text).toBe('반려했어요 · 고객에게 메일을 보냈어요');
		expect(decideToast('approve', { next: 'pickup', pickup: { ok: true, requested: true } })).toEqual({ text: '승인했어요 · 이벗에 회수를 신청했어요', tone: 'ok' });
		expect(decideToast('approve', { next: 'pickup', pickup: { ok: true, requested: false, reason: '주소 오류' } }).tone).toBe('error');
		expect(decideToast('approve', { next: 'refund', refund: { ok: true, amount: 32000 } }).text).toBe('승인했어요 · 회수 없이 ₩32,000 환불했어요');
		expect(decideToast('approve', { next: 'refund', refund: { ok: false, reason: '잔액 부족' } })).toEqual({ text: '승인했어요 · 환불은 실패했어요 · 잔액 부족', tone: 'error' });
		expect(decideToast('approve', { next: 'reship' }).text).toBe('승인했어요 · 교환 발송 단계로 넘어갔어요');
		// 이벗 아닌 줄의 회수 — 이벗을 부르지 않았으니 "자동 신청"이 아니라 직접 회수 안내
		expect(decideToast('approve', { next: 'manual' }).text).toBe('승인했어요 · 이벗 발송이 아닌 주문이에요 — 직접 회수한 뒤 [회수 완료]를 눌러 주세요');
		expect(decideToast('approve', { next: 'pickup' }).text).toBe('승인했어요 · 이벗 회수는 곧 자동으로 신청돼요');
		expect(collectToast({ already: false, refund: { ok: true, amount: 32000 } }).text).toBe('회수 완료 · ₩32,000 환불했어요');
		expect(collectToast({ already: false }).text).toBe('회수 완료 · 교환 발송 단계로 넘어갔어요');
		expect([pickupToast({ ok: true, requested: true }).tone, pickupToast({ ok: false, code: 'BUSY' }).text]).toEqual(['ok', '회수 신청이 진행 중이에요 — 잠시 뒤 다시 확인해 주세요']);
		expect(refundToast({ ok: true, amount: 1000 }).text).toBe('₩1,000 환불했어요');
	});
	it('거절 문구 — 메시지 한도는 서버 max · 모르는 코드는 기본', () => {
		expect(claimFailText('BAD_MESSAGE', 300)).toBe('고객에게 보낼 메시지는 300자까지 적어 주세요');
		expect(claimFailText('NO_TRACKING').startsWith('회수 운송장이 아직')).toBe(true);
		expect([claimFailText('WHAT'), claimFailText(undefined)]).toEqual(['잠시 후 다시 시도해주세요', '잠시 후 다시 시도해주세요']);
	});
	it('CS 숫자 — 0143 교환 · 환불 칸 · 옛 응답은 0', () => {
		expect(csCountsFromJson({ answer_hours: 48, claim_collect: 3, claim_collect_refund: 2, pickup_failed: 1, refund_failed: 4, reship_failed: 2 })).toMatchObject({ claimCollect: 3, claimCollectRefund: 2, pickupFailed: 1, refundFailed: 4, reshipFailed: 2 });
		expect(csCountsFromJson({ answer_hours: 48 })).toMatchObject({ claimCollect: 0, pickupFailed: 0, refundFailed: 0, claimsTodo: 0, todo: 0, urgent: false });
		// 배지 합계 · 빨강은 서버 값 그대로(화면이 더하지 않는다)
		expect(csCountsFromJson({ claims_todo: 5, inquiries_todo: 4, todo: 9, urgent: true, claim_collect: 1 })).toMatchObject({ claimsTodo: 5, inquiriesTodo: 4, todo: 9, urgent: true });
		expect(csCountsFromJson({ urgent: 'yes' })?.urgent).toBe(false);
	});
});
