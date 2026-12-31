import { describe, expect, it } from 'vitest';
import { detailView, isLedgerTab, ledgerCountsFromJson, listView, nextText, type AdminLedgerDetail, type AdminLedgerList, type AdminLedgerRow } from '../lib/ledger-view';

const LEDGER = { total: 600000, offset: 300000, remaining: 300000, pct: 50, paid_off: false, deposit: { total: 150000, held: 150000, refunded: 0, state: 'held' as const } };
const row = (x: Partial<AdminLedgerRow> = {}): AdminLedgerRow => ({
	id: 'p1', code: 'minji-jelly', name: '포도 젤리', status: 'listed', tile: 'grape', icon: 'grape', thumb_url: null,
	seller: { id: 's1', name: '민지 루틴', handle: '@minji' }, state: 'repay', ledger: LEDGER, held: null, ...x
});
const list = (rows: AdminLedgerRow[], x: Partial<AdminLedgerList> = {}): AdminLedgerList => ({ tabs: { repay: 1, done: 2, none: 3, all: 6 }, rows, next: { month: '2026-11', at: '2026-12-01T04:00:00+00:00', days: 14 }, ...x });
const detail = (x: Partial<AdminLedgerDetail> = {}): AdminLedgerDetail => ({
	row: row(),
	batches: [
		{ seq: 1, amount: 200000, deposit_amount: 50000, note: '잘못 넣음', created_at: '2026-11-10T05:03:18Z', state: 'void' },
		{ seq: 2, amount: 600000, deposit_amount: 150000, note: null, created_at: '2026-11-11T01:00:00Z', state: 'held' }
	],
	offsets: [{ month: '2026-11', offset: 300000, after: 300000 }],
	deposit_pct: 25,
	next: null,
	...x
});

describe('제조금액 원장 목록(0146) — 탭 · 금액 · 칩은 서버 값 그대로', () => {
	it('탭 — 서버 건수 · 제조금액 없음만 빨강 · 탭 값 검사', () => {
		const v = listView(list([]), 'repay');
		expect(v.tabs).toEqual([
			{ id: 'repay', name: '상환 중', count: 1, hot: false },
			{ id: 'done', name: '상환 완료', count: 2, hot: false },
			{ id: 'none', name: '제조금액 없음', count: 3, hot: true },
			{ id: 'all', name: '전체', count: 6, hot: false }
		]);
		expect([isLedgerTab('none'), isLedgerTab('nope'), isLedgerTab(null)]).toEqual([true, false, false]);
	});
	it('다음 정산 — 서버 시각 · 남은 날 수 · 오늘이면 "오늘"', () => {
		expect(listView(list([]), 'repay').summary).toBe('다음 정산 12월 1일 오후 1시 · D-14');
		expect(nextText({ month: '2026-11', at: '2026-12-01T04:00:00+00:00', days: 0 })).toBe('다음 정산 12월 1일 오후 1시 · 오늘');
		expect(nextText(null)).toBe('');
	});
	it('원장 줄 — 칩(상환 · 보증금) · 제조금액 · 상계 · 막대 · 남은 금액 · 상세 링크', () => {
		const r = listView(list([row()]), 'repay').rows[0];
		expect(r.chips.map((c) => c.label)).toEqual(['상환 중', '보증금 보관 중']);
		expect(r.sub).toBe('민지 루틴 · 제조금액 ₩600,000 · 상계 ₩300,000');
		expect(r.bar).toEqual({ pct: 50, text: '50%' });
		expect([r.right, r.rightTone, r.rightSub, r.href]).toEqual(['₩300,000', 'plain', '남은 제조금액', '/settle/ledger/p1']);
	});
	it('다 갚은 줄 — 서버 paid_off 로 흐리게 · 보증금 환급 완료', () => {
		const r = listView(list([row({ state: 'done', ledger: { ...LEDGER, offset: 600000, remaining: 0, pct: 100, paid_off: true, deposit: { total: 0, held: 0, refunded: 150000, state: 'refunded' } } })]), 'done').rows[0];
		expect(r.chips.map((c) => c.label)).toEqual(['상환 완료', '보증금 환급 완료']);
		expect([r.right, r.rightTone]).toEqual(['₩0', 'grey']);
	});
	it('제조금액 없는 줄 — 빨간 칩 · 상세 없음 · 보류된 정산이 있으면 정산월 · 금액', () => {
		const none = row({ state: 'none', ledger: null });
		const a = listView(list([none]), 'none').rows[0];
		expect(a.chips).toEqual([{ label: '제조금액 확인 중', tone: 'red' }]);
		expect([a.sub, a.href, a.right, a.bar]).toEqual(['민지 루틴 · 제조금액이 없어요 · 정산이 보류돼요', null, undefined, undefined]);
		expect(listView(list([{ ...none, held: { months: ['2026-10'], settle: 30000 } }]), 'none').rows[0].sub).toBe('민지 루틴 · 제조금액이 없어요 · 10월분 정산금 ₩30,000 보류 중');
		expect(listView(list([{ ...none, held: { months: ['2026-10', '2026-11'], settle: 42000 } }]), 'none').rows[0].sub).toBe('민지 루틴 · 제조금액이 없어요 · 10월 · 11월분 정산금 ₩42,000 보류 중');
	});
	it('주황 띠 — 제조금액 없음 탭이고 서버 건수가 있을 때만', () => {
		expect(listView(list([]), 'none').band).toContain('정산이 보류돼요');
		expect(listView(list([]), 'repay').band).toBeNull();
		expect(listView(list([], { tabs: { repay: 1, done: 0, none: 0, all: 1 } }), 'none').band).toBeNull();
	});
});

describe('제조금액 원장 상세(0146)', () => {
	it('없는 상품 · 원장 없는 상품 — null(화면이 "제조금액 원장이 없어요")', () => {
		expect(detailView(null)).toBeNull();
		expect(detailView(detail({ row: row({ state: 'none', ledger: null }) }))).toBeNull();
	});
	it('요약 4칸 — 서버 금액 · 보증금 비율은 서버 deposit_pct · 남은 금액 강조는 서버 paid_off', () => {
		const v = detailView(detail())!;
		expect(v.stats).toEqual([
			{ k: '제조금액 합', v: '₩600,000', hot: false },
			{ k: '상계한 금액', v: '₩300,000', hot: false },
			{ k: '남은 제조금액', v: '₩300,000', hot: true },
			{ k: '보증금 (25%)', v: '₩150,000', hot: false }
		]);
		expect([v.depositHead, v.pct, v.barText]).toEqual(['보증금 (25%)', 50, '50% 상계 · 상환 중']);
		expect(detailView(detail({ deposit_pct: 30 }))!.depositHead).toBe('보증금 (30%)');
		const done = detailView(detail({ row: row({ state: 'done', ledger: { ...LEDGER, remaining: 0, pct: 100, paid_off: true } }) }))!;
		expect([done.stats[2].hot, done.barText]).toEqual([false, '100% 상계 · 상환 완료']);
	});
	it('제조 차수 — 입력일(한국 날짜) · 환급 칸은 서버 차수 상태 · 무효는 취소선 · 메모 없으면 "메모 없음"', () => {
		const v = detailView(detail())!;
		expect(v.rounds).toEqual([
			{ n: '1차', entered: '11월 10일', refund: { label: '무효', tone: 'dim' }, memo: '잘못 넣음', amountText: '₩200,000', depositText: '₩50,000', void: true },
			{ n: '2차', entered: '11월 11일', refund: { label: '보관 중', tone: 'grey' }, memo: '메모 없음', amountText: '₩600,000', depositText: '₩150,000', void: false }
		]);
		const states = detailView(detail({ batches: [{ seq: 1, amount: 1, deposit_amount: 1, note: null, created_at: '2026-11-10T05:03:18Z', state: 'refunded' }, { seq: 2, amount: 1, deposit_amount: 1, note: null, created_at: '2026-11-10T05:03:18Z', state: 'unpaid' }] }))!;
		expect(states.rounds.map((r) => r.refund.label)).toEqual(['환급 완료', '입금 전']);
	});
	it('상계 이력 — 서버 순서 그대로 · 정산월 · 상계 · 남은 금액 · 없으면 안내', () => {
		const v = detailView(detail())!;
		expect(v.offsets).toEqual([{ month: '11월분', text: '정산금에서 상계', amountText: '₩300,000', afterText: '₩300,000' }]);
		expect(detailView(detail({ offsets: [] }))!.offsets).toEqual([]);
		expect(v.offsetsEmpty).toContain('첫 정산에서 상계가 시작돼요');
	});
	it('오른쪽 패널 — 칩 · 크리에이터 · 판매 상태', () => {
		const v = detailView(detail({ row: row({ status: 'paused' }) }))!;
		expect(v.chips.map((c) => c.label)).toEqual(['상환 중', '보증금 보관 중']);
		expect([v.creator, v.statusChip.label]).toEqual([{ name: '민지 루틴', handle: '@minji' }, '일시중지']);
	});
});

describe('홈 칩 · 메뉴 배지(0146 myr_app_admin_ledger_counts)', () => {
	it('서버 값 그대로 · 못 읽으면 null', () => {
		expect(ledgerCountsFromJson({ none: 8 })).toEqual({ none: 8 });
		expect([ledgerCountsFromJson(null), ledgerCountsFromJson({}), ledgerCountsFromJson('x')]).toEqual([null, null, null]);
	});
});
