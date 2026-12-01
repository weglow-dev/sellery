// 내 제품 — DB 행 → 화면(상태 · 보조 문구 · 비주얼) · 탭 · 홈 카운트 (0071 · docs/myr.md §4.2.1 3번)
import { describe, expect, it } from 'vitest';
import type { SellerProductConsole, SellerProductRow } from '@sellery/myr-core/seller-products';
import { STATUS_FROM_DB, productFromRow, productMeta, relativeTime, revisionFromRow } from '../lib/product-row';
import { PRODUCT_TABS, filterProducts, homeProductCounts, productTabCounts, showsStock } from '../lib/rules';

const NOW = new Date('2026-11-05T12:00:00Z');
const ago = (ms: number) => new Date(NOW.getTime() - ms).toISOString();
const H = 3_600_000;
const D = 24 * H;
// console = 서버 값(0116 myr_seller_product_console) — 픽스처는 서버가 그 상태에 주는 값(pgTAP myr_console_server_values 가 고정)
const C = (tabs: SellerProductConsole['tabs'], homeLive: boolean, homePending: boolean): SellerProductConsole => ({ tabs, homeLive, homePending, actions: [], opensReview: false, editMode: null, soldOutLive: false });
const CONSOLE_OF = {
	listed: C(['live'], true, false),
	paused: C(['live'], false, false),
	pending: C(['review'], false, true),
	rejected: C(['review'], false, true),
	draft: C(['draft'], false, true),
	ended: C(['ended'], false, false)
} as const;
const row = (o: Partial<SellerProductRow> = {}): SellerProductRow => ({
	id: 'p1', code: 'minji-jelly', name: '포도 젤리', status: 'listed', rejectReason: null, rejectItems: [], category: 'diet', price: 32000, optionCount: 0,
	stock: 100, soldQty: 30, stockLeft: 70, soldOut: false, editable: false, approved: true, tile: 'linear-gradient(145deg,#a,#b)', icon: 'grape', thumbUrl: null,
	submittedAt: ago(20 * D), reviewedAt: ago(14 * D), reviewDay: null, createdAt: ago(20 * D), updatedAt: ago(2 * H), revision: null, console: CONSOLE_OF[o.status ?? 'listed'], ...o
});

describe('relativeTime', () => {
	it('방금 → 분 → 시간 → 어제 → 일 → 주 → 개월', () => {
		expect([30_000, 5 * 60_000, 3 * H, 30 * H, 3 * D, 14 * D, 65 * D].map((ms) => relativeTime(ago(ms), NOW))).toEqual(['방금', '5분 전', '3시간 전', '어제', '3일 전', '2주 전', '2개월 전']);
		expect(relativeTime(null, NOW)).toBe('');
		expect(relativeTime(new Date(NOW.getTime() + H).toISOString(), NOW)).toBe('방금'); // 시계 차이로 미래면 방금
	});
	it('심사 N일차는 서버 값(0129 myr_review_day) — 화면이 날짜로 세지 않는다', () => {
		expect(productMeta(row({ status: 'pending', submittedAt: ago(30 * D), reviewDay: 3 }), NOW)).toBe('심사 3일차');
		expect(productMeta(row({ status: 'pending', reviewDay: null }), NOW)).toBe('심사 1일차');
		expect(revisionFromRow(row({ revision: { status: 'pending', rejectReason: null, rejectItems: [], submittedAt: ago(30 * D), reviewedAt: null, reviewDay: 2 } }), NOW)).toEqual({ state: 'review', meta: '수정 심사 2일차' });
	});
});

describe('productFromRow · productMeta', () => {
	it('DB 상태 여섯 개 → 화면 상태', () => {
		expect(STATUS_FROM_DB).toEqual({ listed: 'live', paused: 'paused', pending: 'review', rejected: 'rejected', draft: 'draft', ended: 'ended' });
	});
	it('판매 중 — 승인 시각 · 재고는 남은 재고 · 샵과 같은 비주얼', () => {
		const p = productFromRow(row(), NOW);
		expect(p).toMatchObject({ id: 'p1', code: 'minji-jelly', status: 'live', stock: 70, sold: 30, price: 32000, bg: 'linear-gradient(145deg,#a,#b)', iconId: 'grape', meta: '2주 전 승인' });
	});
	it('상태별 보조 문구', () => {
		expect(productMeta(row({ status: 'listed', reviewedAt: null, soldQty: 1234 }), NOW)).toBe('누적 1,234개 판매');
		expect(productMeta(row({ status: 'pending', submittedAt: ago(2 * D + H), reviewDay: 3 }), NOW)).toBe('심사 3일차');
		expect(productMeta(row({ status: 'draft', updatedAt: ago(30 * H) }), NOW)).toBe('어제 저장');
		expect(productMeta(row({ status: 'paused', updatedAt: ago(3 * H) }), NOW)).toBe('3시간 전 일시중지');
		expect(productMeta(row({ status: 'rejected', rejectReason: '성분 표기 보완', reviewedAt: ago(2 * H) }), NOW)).toBe('오늘 반려 · 1건 수정 필요'); // 의견이 없으면 사유 한 줄 = 1건
		expect(productMeta(row({ status: 'rejected', rejectReason: null }), NOW)).toBe('2주 전 반려'); // 의견 · 사유가 없으면 건수 없이
		expect(productMeta(row({ status: 'ended' }), NOW)).toBe('판매 종료');
	});
	it('이름이 비면 자리표시', () => expect(productFromRow(row({ name: '' }), NOW).name).toBe('이름 없는 제품'));
});

describe('탭 · 재고 표시 · 홈 카운트', () => {
	// approved 는 서버 값(0099 myr_product_status_approved = 판매 중 · 일시중지) — 행에 실려 온 대로
	const list = (['listed', 'paused', 'pending', 'rejected', 'draft', 'ended'] as const).map((s, i) => productFromRow(row({ id: `p${i}`, status: s, approved: s === 'listed' || s === 'paused' }), NOW));
	it('탭 다섯 개 — 어느 탭인지는 서버 tabs 그대로(판매 중엔 일시중지, 심사 중엔 반려가 함께)', () => {
		expect(PRODUCT_TABS.map((t) => t.name)).toEqual(['전체', '판매 중', '심사 중', '임시저장', '종료']);
		expect(filterProducts(list, 'live').map((p) => p.status)).toEqual(['live', 'paused']);
		expect(filterProducts(list, 'review').map((p) => p.status)).toEqual(['review', 'rejected']);
		expect(filterProducts(list, 'draft').map((p) => p.status)).toEqual(['draft']);
		expect(filterProducts(list, 'ended').map((p) => p.status)).toEqual(['ended']);
		expect(productTabCounts(list).map((t) => t.count)).toEqual([6, 2, 2, 1, 1]);
	});
	it('재고는 서버가 심사 통과(approved)라고 한 상품만', () => {
		expect(list.filter((p) => showsStock(p)).map((p) => p.status)).toEqual(['live', 'paused']);
	});
	it('홈 — 서버 home_live · home_pending 으로 센다(판매 중 수 · 심사(반려 포함) + 임시저장 수) · 빈 목록은 0', () => {
		expect(homeProductCounts(list)).toEqual({ live: 1, pending: 3 });
		expect(homeProductCounts([])).toEqual({ live: 0, pending: 0 });
	});
});

describe('수정 심사(0074 · 4-2) — 칩 문구 · 탭 · 홈 카운트', () => {
	it('DB 수정본 → 심사 중 "수정 심사 N일차" · 반려 "어제 수정 반려 · N건 수정 필요"(시안) · 없으면 null', () => {
		expect(revisionFromRow(row(), NOW)).toBeNull();
		expect(revisionFromRow(row({ revision: { status: 'pending', rejectReason: null, rejectItems: [], submittedAt: ago(D + H), reviewedAt: null, reviewDay: 2 } }), NOW)).toEqual({ state: 'review', meta: '수정 심사 2일차' });
		expect(revisionFromRow(row({ revision: { status: 'rejected', rejectReason: '효능 표현', rejectItems: [{ step: 2, msg: '효능 표현' }, { step: 4, msg: '함량' }], submittedAt: ago(3 * D), reviewedAt: ago(D), reviewDay: null } }), NOW)).toEqual({ state: 'rejected', meta: '어제 수정 반려 · 2건 수정 필요' });
		expect(productFromRow(row({ revision: { status: 'pending', rejectReason: null, rejectItems: [], submittedAt: ago(H), reviewedAt: null, reviewDay: null } }), NOW).revision?.state).toBe('review');
	});
	it('수정 심사 중인 판매 중 상품은 판매 중 · 심사 중 탭 둘 다 · 홈 심사 수에 포함(서버 console 그대로)', () => {
		const p = productFromRow(
			row({ id: 'r1', status: 'listed', revision: { status: 'pending', rejectReason: null, rejectItems: [], submittedAt: ago(H), reviewedAt: null, reviewDay: null }, console: C(['live', 'review'], true, true) }),
			NOW
		);
		expect(filterProducts([p], 'live')).toHaveLength(1);
		expect(filterProducts([p], 'review')).toHaveLength(1);
		expect(homeProductCounts([p])).toEqual({ live: 1, pending: 1 });
	});
});
