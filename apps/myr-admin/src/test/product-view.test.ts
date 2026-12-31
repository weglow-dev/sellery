import { describe, expect, it } from 'vitest';
import type { SellerProductPayload } from '@sellery/myr-core/seller-products';
import { kstStamp, listView, logText, logView, manageView, revisionView, reviewView, sectionItems, type AdminProductConsole, type AdminProductDetail, type AdminProductRow } from '../lib/product-view';

const con = (x: Partial<AdminProductConsole> = {}): AdminProductConsole => ({
	tabs: ['live'], counted: ['live'], kind: 'etc', waiting: false, wait_since: null, wait_days: null, since: '2026-12-01T01:00:00Z', since_days: 3, rev_open: false, sold_out_live: false,
	can: { review: false, pause: true, resume: false, stock: true, end: true }, stock_locked: false, was_approved: true, has_ledger: false, show_ledger: true, ...x
});
const row = (x: Partial<AdminProductRow> = {}): AdminProductRow => ({
	id: '11111111-1111-4111-8111-111111111111', code: 'm101', name: '포도 젤리', status: 'listed', category: 'inner', unit: '14포', price: 32000, tile: 'linear-gradient(1deg,#a,#b)', icon: 'jelly',
	thumb_url: null, stock: 100, stock_left: 90, sold_out: false, ebut_goods_code: null, reject_reason: null, reject_items: [], submitted_at: '2026-11-01T01:00:00Z', reviewed_at: '2026-11-02T01:00:00Z',
	seller: { id: 's1', name: '민지', handle: '@minji', platform: 'instagram', avatar_url: null }, groupbuy_pct: null, revision: null, console: con(), ...x
});
const pl = (x: Partial<SellerProductPayload> = {}): SellerProductPayload => ({
	name: '포도 젤리', price: 32000, unit: '14포', category: 'inner', tile: null, icon: 'jelly', image_urls: [], chips: [], note: '하루 한 포', story_title: '왜', story: '첫 문단\n\n둘째 문단',
	ingredient_rows: [{ name: '글루타치온', why: '맑게', amount: '250mg' }], howto_steps: [], faq: [{ q: '언제?', a: '식후' }], form: '젤리', pack: '', shelf_life: '', storage_method: '', ...x
});
const detail = (r: AdminProductRow, x: Partial<AdminProductDetail> = {}): AdminProductDetail => ({ row: r, product: pl(), revision: null, revisions: [], ledger: null, log: [], ...x });

describe('kstStamp — 한국 시각 글자', () => {
	it('오후 · 분 두 자리', () => expect(kstStamp('2026-11-16T05:40:00Z')).toBe('11월 16일 오후 2:40'));
	it('자정은 오전 12시', () => expect(kstStamp('2026-11-16T15:05:00Z')).toBe('11월 17일 오전 12:05'));
	it('없으면 —', () => expect(kstStamp(null)).toBe('—'));
});

describe('목록 — 칩 · 처리 시점 · 재고 · 링크는 서버 값으로', () => {
	const list = (rows: AdminProductRow[], tab: 'review' | 'live' | 'ended') => listView({ ok: true, tabs: { review: 2, live: 5, ended: 1 }, rows }, tab);
	it('탭 숫자 · 요약은 서버 tabs 그대로', () => {
		const v = list([], 'review');
		expect(v.tabs.map((t) => [t.id, t.count])).toEqual([['review', 2], ['live', 5], ['ended', 1]]);
		expect(v.summary).toEqual({ reviewN: 2, liveN: 5 });
		expect(v.empty).toBe('심사를 기다리는 상품이 없어요');
	});
	it('신규 심사 — 칩 · "심사 N일째 · 제출 시각"', () => {
		const r = list([row({ status: 'pending', stock_left: null, console: con({ kind: 'new', wait_days: 3 }) })], 'review').rows[0];
		expect(r.chips).toEqual([{ label: '신규 심사', tone: 'orange' }]);
		expect(r.meta).toBe('심사 3일째 · 11월 1일 오전 10:00 제출');
		expect([r.stockText, r.stockTone]).toEqual(['—', 'dim']);
		expect(r.href).toBe('/products/11111111-1111-4111-8111-111111111111');
	});
	it('수정 심사 — 수정본 제출 시각 · 수정 심사 링크 · 오늘이면 "오늘 요청"', () => {
		const r = list([row({ revision: { id: 'r', status: 'pending', submitted_at: '2026-12-07T01:00:00Z', reviewed_at: null, reject_reason: null }, console: con({ kind: 'rev', wait_days: 0, rev_open: true }) })], 'review').rows[0];
		expect(r.chips).toEqual([{ label: '수정 심사', tone: 'orange' }]);
		expect(r.meta).toBe('오늘 요청 · 12월 7일 오전 10:00');
		expect(r.href).toBe('/products/11111111-1111-4111-8111-111111111111/revision');
	});
	it('판매 중 탭 — 상태 칩 · 공구 · 수정 심사 중 · 품절(빨강) · "N일 전 승인"', () => {
		const r = list([row({ groupbuy_pct: 15, sold_out: true, stock_left: 0, console: con({ rev_open: true, kind: 'rev', sold_out_live: true }) })], 'live').rows[0];
		expect(r.chips.map((c) => c.label)).toEqual(['판매 중', '공구 중 15%', '수정 심사 중', '품절']);
		expect(r.meta).toBe('3일 전 승인');
		expect([r.stockText, r.stockTone]).toEqual(['0개', 'red']);
		expect(r.href).toBe('/products/11111111-1111-4111-8111-111111111111');
	});
});

describe('상품 관리 — 버튼 · 원장 · 이벗 · 보낸 의견', () => {
	it('버튼 · 재고 잠금은 서버 console 그대로', () => {
		const v = manageView(detail(row({ ebut_goods_code: 'EB-1', console: con({ stock_locked: true }) })));
		expect(v.can).toEqual({ review: false, pause: true, resume: false, stock: true, end: true });
		expect(v.stockLock).toBe('이벗 상품코드가 등록돼 있어서 재고는 이벗에서 가져와요');
		expect(v.ebut?.code).toBe('EB-1');
		expect(v.backTab).toBe('live');
		expect(manageView(detail(row({ status: 'rejected', console: con({ tabs: ['review'] }) }))).backTab).toBe('review');
		expect(manageView(detail(row({ status: 'draft', console: con({ tabs: [] }) }))).backTab).toBe('review');
	});
	it('원장 요약 — 상환 · 보증금 칩 · 막대', () => {
		const v = manageView(detail(row(), { ledger: { total: 600000, offset: 300000, remaining: 300000, pct: 50, paid_off: false, deposit: { total: 150000, held: 150000, refunded: 0, state: 'held' } } }));
		expect(v.ledger?.chips.map((c) => c.label)).toEqual(['상환 중', '보증금 보관 중']);
		expect(v.ledger?.rows).toEqual([['제조금액 합', '₩600,000'], ['보증금', '₩150,000'], ['남은 제조금액', '₩300,000']]);
		expect(v.ledger?.barText).toBe('50% 상계');
		// [원장 열기] → 제조금액 원장 상세(0146)
		expect(v.ledger?.href).toBe(`/settle/ledger/${v.id}`);
	});
	it('심사 전 상품은 이벗 줄 없음 · 반려는 보낸 의견(섹션 의견이 없으면 사유를 전체로)', () => {
		const v = manageView(detail(row({ status: 'rejected', reject_reason: '표현 보완', console: con({ was_approved: false, show_ledger: false, can: { review: false, pause: false, resume: false, stock: false, end: false } }) })));
		expect(v.ebut).toBeNull();
		expect(v.sent).toEqual([{ h: '전체', t: '표현 보완' }]);
		expect(v.sideNote).toBe('크리에이터가 고쳐서 다시 요청하면 신규 심사에 올라와요');
		const w = manageView(detail(row({ status: 'rejected', reject_items: [{ step: 2, msg: '노트 고쳐 주세요' }], reject_reason: '사유' })));
		expect(w.sent).toEqual([{ h: '2 레시피 노트', t: '노트 고쳐 주세요' }]);
	});
});

describe('신규 심사 · 수정 심사 미리보기', () => {
	it('본문 → 섹션(빈 섹션은 빈 배열 · 이야기 첫 문단에 제목)', () => {
		const s = sectionItems(pl());
		expect(s[2]).toEqual([{ h: '', t: '하루 한 포' }]);
		expect(s[3]).toEqual([{ h: '왜', t: '첫 문단' }, { h: '', t: '둘째 문단' }]);
		expect(s[4]).toEqual([{ h: '글루타치온', t: '250mg · 맑게' }]);
		expect(s[5]).toEqual([]);
		expect(s[6]).toEqual([{ h: '제형', t: '젤리' }]);
		expect(s[7]).toEqual([{ h: '언제?', t: '식후' }]);
	});
	it('빈 줄(이름 없는 성분 · 제목 없는 단계 · 빈 FAQ)은 공용 comparablePayload 규칙으로 빠진다', () => {
		const s = sectionItems(pl({ ingredient_rows: [{ name: '', why: '', amount: '1g' }], howto_steps: [{ t: '', d: '설명만' }], faq: [{ q: '질문만', a: '' }] }));
		expect([s[4], s[5], s[7]]).toEqual([[], [], []]);
	});
	it('신규 심사는 kind new 일 때만 · 빈 섹션은 empty', () => {
		expect(reviewView(detail(row()))).toBeNull();
		const v = reviewView(detail(row({ status: 'pending', console: con({ kind: 'new' }) })), [2]);
		expect(v?.secs.map((s) => [s.k, s.kind])).toEqual([[2, 'note'], [3, 'story'], [4, 'rows'], [5, 'empty'], [6, 'rows'], [7, 'faq']]);
		expect(v?.secs[0].on).toBe(true);
		expect(v?.phone).toBeNull();
	});
	it('수정 심사 — 바뀐 섹션만 두 쪽 · 바뀐 줄 표시 · 가격 바뀜', () => {
		const d = detail(row({ console: con({ kind: 'rev', rev_open: true }) }), {
			revision: { id: 'r', submittedAt: '2026-12-07T01:00:00Z', fields: pl({ price: 30000, faq: [{ q: '언제?', a: '식후' }, { q: '저녁?', a: '괜찮아요' }] }) },
			revisions: [{ status: 'rejected', submitted_at: '2026-11-20T01:00:00Z', reviewed_at: '2026-11-21T01:00:00Z', reject_reason: '문구' }]
		});
		const v = revisionView(d)!;
		expect(v.revSum).toBe('바뀐 섹션 2개 · 그대로 5개');
		expect(v.secs.filter((s) => !s.same).map((s) => s.k)).toEqual([1, 7]);
		const faq = v.secs.find((s) => s.k === 7)!;
		if (faq.same) throw new Error('faq changed');
		expect(faq.sides[1].items.map((i) => i.changed)).toEqual([false, true]);
		const basic = v.secs.find((s) => s.k === 1)!;
		if (basic.same) throw new Error('basic changed');
		expect(basic.sides[1].bPrice).toEqual({ t: '₩30,000', changed: true });
		expect(v.history).toEqual(['11월 21일 오전 10:00 반려 · 문구']);
	});
	it('수정 심사 줄이 아니면 null', () => expect(revisionView(detail(row()))).toBeNull());
});

describe('판정은 서버 값으로 — 화면이 상태로 다시 정하지 않는다', () => {
	it('품절 칩 · 재고 빨강은 sold_out_live 만 본다(상태 · sold_out 조합 안 함)', () => {
		const list = (r: AdminProductRow) => listView({ ok: true, tabs: { review: 0, live: 1, ended: 0 }, rows: [r] }, 'live').rows[0];
		const paused = list(row({ status: 'paused', sold_out: true, stock_left: 0, console: con({ sold_out_live: false }) }));
		expect(paused.chips.map((c) => c.label)).toEqual(['일시중지']);
		expect(paused.stockTone).toBe('plain');
		expect(list(row({ sold_out: false, console: con({ sold_out_live: true }) })).stockTone).toBe('red');
	});
	it('공구 칩은 서버가 보낸 할인율이 있을 때만(판매 중 판정은 서버)', () => {
		const r = listView({ ok: true, tabs: { review: 0, live: 1, ended: 0 }, rows: [row({ status: 'paused', groupbuy_pct: 20 })] }, 'live').rows[0];
		expect(r.chips.map((c) => c.label)).toEqual(['일시중지', '공구 중 20%']);
	});
	it('상품 관리 재고 칸의 품절 표시도 sold_out_live(목록과 같은 값) — 일시중지 · 재고 0 은 "0개"', () => {
		const paused = manageView(detail(row({ status: 'paused', sold_out: true, stock_left: 0, console: con({ sold_out_live: false }) })));
		expect(paused.info.find((x) => x.k === '재고')).toEqual({ k: '재고', v: '0개', red: false });
		const live = manageView(detail(row({ sold_out: true, stock_left: 0, console: con({ sold_out_live: true }) })));
		expect(live.info.find((x) => x.k === '재고')).toEqual({ k: '재고', v: '품절 · 0개', red: true });
	});
	it('이벗 줄은 was_approved(판매 종료도 읽기 전용으로)', () => {
		const ended = manageView(detail(row({ status: 'ended', console: con({ was_approved: true, can: { review: false, pause: false, resume: false, stock: false, end: false } }) })));
		expect(ended.ebut?.canEdit).toBe(false);
	});
	it('보낸 의견은 상태와 관계없이 서버 반려 의견 · 사유를 그대로(비었으면 없음)', () => {
		expect(manageView(detail(row({ status: 'listed', reject_items: [], reject_reason: null }))).sent).toEqual([]);
		expect(manageView(detail(row({ status: 'listed', reject_reason: '사유' }))).sent).toEqual([{ h: '전체', t: '사유' }]);
	});
});

describe('처리 이력(0132) — 서버 기록 그대로 글자만', () => {
	it('승인 — 처음 재고 · 이벗 코드 · 제조금액 중 서버가 남긴 것만', () => {
		expect(logText({ action: 'approve', detail: { stock_left: 300, mfg_amount: 1200000 } })).toBe('승인 · 재고 300개 · 제조금액 ₩1,200,000');
		expect(logText({ action: 'approve', detail: { ebut_code: 'EB-77', mfg_amount: 500000 } })).toBe('승인 · 이벗 상품코드 EB-77 · 제조금액 ₩500,000');
	});
	it('반려 — 의견 수 · 의견이 없으면 사유', () => {
		expect(logText({ action: 'reject', detail: { items: 2, reason: '레시피 노트' } })).toBe('반려 · 의견 2개');
		expect(logText({ action: 'reject', detail: { items: 0, reason: '표현 보완' } })).toBe('반려 · 표현 보완');
		expect(logText({ action: 'revision_reject', detail: { items: 1 } })).toBe('수정 심사 반려 · 의견 1개');
	});
	it('재고 · 이벗 코드 — 전후 값', () => {
		expect(logText({ action: 'stock', detail: { before: 1200, after: 30 } })).toBe('재고 수정 · 1,200개 → 30개');
		expect(logText({ action: 'ebut_code', detail: { after: 'EB-1' } })).toBe('이벗 상품코드 입력 · EB-1');
		// 0147 제조금액 원장 기록 — 서버가 남긴 차수 · 금액 · 보증금 그대로
		expect(logText({ action: 'mfg_add', detail: { seq: 1, amount: 400000, deposit: 100000, first: true } })).toBe('제조금액 입력 · 1차 ₩400,000 · 보증금 ₩100,000');
		expect(logText({ action: 'mfg_add', detail: { seq: 2, amount: 200000, deposit: 50000, first: false } })).toBe('제조 차수 추가 · 2차 ₩200,000 · 보증금 ₩50,000');
		expect(logText({ action: 'mfg_add', detail: { seq: 1, amount: 10000, deposit: 2500, first: true, held_confirmed: 2 } })).toBe('제조금액 입력 · 1차 ₩10,000 · 보증금 ₩2,500 · 보류된 정산 2건 확정');
		expect(logText({ action: 'mfg_fix', detail: { from_seq: 2, seq: 3, before: 200000, amount: 250000 } })).toBe('제조금액 정정 · 2차 ₩200,000 → 3차 ₩250,000');
		expect(logText({ action: 'mfg_note', detail: { seq: 1 } })).toBe('제조 차수 메모 수정 · 1차');
		expect(logText({ action: 'ebut_code', detail: { before: 'EB-1', after: 'EB-2' } })).toBe('이벗 상품코드 수정 · EB-1 → EB-2');
		expect(logText({ action: 'ebut_code', detail: { before: 'EB-1' } })).toBe('이벗 상품코드 지움 · EB-1');
	});
	it('크리에이터 요청 · 단순 처리 · 모르는 동작은 이름 그대로', () => {
		expect(logText({ action: 'resubmit', detail: {} })).toBe('크리에이터가 고쳐서 다시 심사를 요청했어요');
		expect(logText({ action: 'pause', detail: {} })).toBe('일시중지');
		expect(logText({ action: 'something_new', detail: {} })).toBe('something_new');
	});
	it('서버 순서 그대로 · 시각은 한국 시각 · 누가 했는지', () => {
		const v = logView([
			{ at: '2026-11-16T05:40:00Z', by: 'creator', action: 'submit', detail: {} },
			{ at: '2026-11-17T01:05:00Z', by: 'operator', action: 'pause', detail: {} }
		]);
		expect(v).toEqual([
			{ at: '11월 16일 오후 2:40', text: '크리에이터가 심사를 요청했어요', who: '크리에이터' },
			{ at: '11월 17일 오전 10:05', text: '일시중지', who: '운영' }
		]);
	});
	it('상품 관리 화면 log 는 서버 log 에서', () => {
		const v = manageView(detail(row(), { log: [{ at: '2026-11-17T01:05:00Z', by: 'operator', action: 'end', detail: {} }] }));
		expect(v.log.map((l) => l.text)).toEqual(['판매 종료']);
		expect(manageView(detail(row())).log).toEqual([]);
	});
});

describe('재고 칸 — 이벗 재고를 못 가져온 품절은 이유(0139 재고 출처 · 서버 값)', () => {
	const stockOf = (x: Partial<AdminProductRow>) => manageView(detail(row({ stock_left: 0, ...x, console: con({ sold_out_live: true }) }))).info.find((i) => i.k === '재고');
	it('이벗에 없는 코드 · 확인 전 · 그 밖', () => {
		expect(stockOf({ ebut_goods_code: 'EB-X', ebut_stock: 'missing' })).toEqual({ k: '재고', v: '품절 · 이벗에 없는 코드', red: true });
		expect(stockOf({ ebut_goods_code: 'EB-1', ebut_stock: 'unknown' })?.v).toBe('품절 · 이벗 재고 확인 전');
		expect(stockOf({ ebut_goods_code: 'EB-1', ebut_stock: 'ok' })?.v).toBe('품절 · 0개');
		expect(stockOf({ ebut_stock: 'none' })?.v).toBe('품절 · 0개');
	});
});
