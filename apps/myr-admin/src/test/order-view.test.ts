import { describe, expect, it } from 'vitest';
import { deliverFailText, detailView, exceptionRefundEbutNote, exceptionRefundFailText, exceptionRefundToast, kstDay, kstToday, lineFromJson, listView, orderCountsFromJson, orderLogText, orderLogView, statusChip, type AdminOrderConsole, type AdminOrderDetail, type AdminOrderLine, type AdminOrderRow } from '../lib/order-view';

const con = (x: Partial<AdminOrderConsole> = {}): AdminOrderConsole => ({
	tab: 'paid', can: { ship: true, fix_ship: false, deliver: false }, overdue: false, overdue_days: null, preparing: false, claim: null, partial_refund: false, net: 54000, ebut_fail: null, ...x
});
const row = (x: Partial<AdminOrderRow> = {}): AdminOrderRow => ({
	id: 'o1', code: 'myr1534', status: 'PAID', paid_at: '2026-11-17T00:48:00Z', created_at: '2026-11-17T00:48:00Z', deposit_due_at: null,
	amount: 54000, refund_amount: 0, buyer: '강*아',
	first: { name: '포도 젤리', option: '', qty: 1, tile: null, icon: 'jelly', thumb_url: null }, more: 1,
	seller: { id: 's1', name: '민지', handle: '@minji' }, seller_more: 0,
	courier: null, tracking_no: null, shipped_at: null, delivered_at: null, refunded_at: null, console: con(), ...x
});
const line = (x: Record<string, unknown> = {}): AdminOrderLine =>
	lineFromJson({
		id: 'i1', product_code: 'p1', name: '포도 젤리', option: '', qty: 1, unit_price: 32000, amount: 32000, status: 'PAID', refunded_qty: 0, valid: true,
		tile: 'x', icon: 'jelly', creator: '민지', creator_handle: '@minji', ship_status: 'SHIPPING', courier: 'CJ대한통운', tracking_no: '561233449087', shipped_at: '2026-11-15T09:00:00Z',
		left_qty: 1, live: true, refund_amount: 0, has_refund: false, seller_id: 's1', ebut: true, overdue: false, in_transit: true, ...x
	})!;
const detail = (r: AdminOrderRow, x: Partial<AdminOrderDetail> = {}): AdminOrderDetail => ({
	row: r,
	order: { payment_method: '카드', items_amount: 54000, shipping_fee: 0, net: 54000, refund_reason: null, memo: null },
	recipient: { name: '강*아', phone: '010-****-7780', address: '서울 마포구 ****' },
	lines: [line()],
	claims: [],
	log: [],
	ebut_fail: null,
	refund: null,
	...x
});

describe('공통 글자', () => {
	it('한국 날짜', () => {
		expect(kstDay('2026-11-16T15:30:00Z')).toBe('11월 17일');
		expect(kstDay(null)).toBe('—');
	});
	it('상태 칩 — 서버 탭 그대로 · 배송 준비 중 · 취소', () => {
		expect(statusChip(con())).toEqual({ label: '결제 완료', tone: 'orange' });
		expect(statusChip(con({ preparing: true }))).toEqual({ label: '배송 준비 중', tone: 'orange' });
		expect(statusChip(con({ tab: 'shipping' }))).toEqual({ label: '배송 중', tone: 'mint' });
		expect(statusChip(con({ tab: null }))).toEqual({ label: '주문 취소', tone: 'grey' });
	});
});

describe('목록 — 칩 · 메타 · 제목 · 설명은 서버 값으로', () => {
	const list = (rows: AdminOrderRow[]) => listView({ tabs: { paid: 2, wait: 1, shipping: 3, delivered: 4, refunded: 0, all: 10 }, rows });
	it('탭 이름 · 숫자는 서버 숫자', () => {
		expect(list([]).tabs).toEqual([
			{ id: 'paid', name: '결제 완료', count: 2 },
			{ id: 'wait', name: '입금 대기', count: 1 },
			{ id: 'shipping', name: '배송 중', count: 3 },
			{ id: 'delivered', name: '배송 완료', count: 4 },
			{ id: 'refunded', name: '환불', count: 0 },
			{ id: 'all', name: '전체', count: 10 }
		]);
		expect(list([]).empty).toBe('해당하는 주문이 없어요');
	});
	it('결제 완료 줄 — 첫 상품 외 N개 · 주문번호 대문자 · 송장 입력 전', () => {
		const r = list([row()]).rows[0];
		expect(r.meta).toBe('MYR1534 · 11월 17일 결제 · 강*아');
		expect(r.title).toBe('포도 젤리 외 1개');
		expect(r.sub).toBe('민지 · 송장 입력 전');
		expect(r.right).toBe('₩54,000');
		expect(r.href).toBe('/orders/myr1534');
	});
	it('한 줄이면 × 수량 · 크리에이터 여럿이면 외 N명 · 배송 준비 중', () => {
		const r = list([row({ more: 0, first: { name: '레몬 스틱', option: '', qty: 3, tile: null, icon: 'stick', thumb_url: null }, seller_more: 1, console: con({ preparing: true }) })]).rows[0];
		expect(r.title).toBe('레몬 스틱 × 3');
		expect(r.sub).toBe('민지 외 1명 · 이벗 발주됨 · 송장 대기');
		expect(r.chips[0].label).toBe('배송 준비 중');
	});
	it('배송 완료 예외 칩 — 발송 N일째는 서버 날 수', () => {
		const r = list([row({ courier: '한진택배', tracking_no: '441022317765', console: con({ tab: 'shipping', overdue: true, overdue_days: 7 }) })]).rows[0];
		expect(r.chips).toEqual([{ label: '배송 중', tone: 'mint' }, { label: '배송 완료 예외 · 발송 7일째', tone: 'red' }]);
		expect(r.sub).toBe('민지 · 한진택배 441022317765');
	});
	it('입금 대기 — 주문일 · 입금 기한', () => {
		const r = list([row({ paid_at: null, deposit_due_at: '2026-11-18T14:59:00Z', console: con({ tab: 'wait' }) })]).rows[0];
		expect(r.meta).toBe('MYR1534 · 11월 17일 주문 · 강*아');
		expect(r.sub).toBe('민지 · 11월 18일까지 입금');
	});
	it('부분 환불 · 교환/환불 요청 칩', () => {
		const r = list([row({ console: con({ tab: 'delivered', partial_refund: true, claim: 'progress' }) })]).rows[0];
		expect(r.chips.map((c) => c.label)).toEqual(['배송 완료', '교환 · 환불 요청', '부분 환불']);
		expect(list([row({ console: con({ tab: 'refunded' }) })]).rows[0].chips.map((c) => c.label)).toEqual(['환불']);
	});
});

describe('상세 — 버튼 · 송장 · 예외 · 가림', () => {
	it('버튼은 서버 can 그대로', () => {
		expect(detailView(detail(row())).actions).toEqual(['ship']);
		expect(detailView(detail(row({ console: con({ tab: 'shipping', can: { ship: false, fix_ship: true, deliver: true } }) }))).actions).toEqual(['fixShip', 'delivered']);
		expect(detailView(detail(row({ console: con({ tab: 'delivered', can: { ship: false, fix_ship: false, deliver: false } }) }))).actions).toEqual([]);
	});
	it('송장 상자 — 공용 shipBoxes · 배송 완료 칸은 주문 값 · 예외면 빨강', () => {
		const v = detailView(detail(row({ console: con({ tab: 'shipping', overdue: true, overdue_days: 12 }) })));
		expect(v.ship).toEqual([{ carrier: 'CJ대한통운', tracking: '561233449087', shippedText: '11월 15일', names: null }]);
		expect(v.done).toEqual({ text: '기록 없음 · 발송 12일째', tone: 'red' });
		expect(v.overdue?.title).toBe('자동으로 배송 완료되지 않는 주문이에요');
		expect(v.headChips.map((c) => c.label)).toEqual(['배송 중', '배송 완료 예외']);
		expect(detailView(detail(row({ delivered_at: '2026-11-16T05:00:00Z', console: con({ tab: 'delivered' }) }))).done).toEqual({ text: '11월 16일', tone: 'plain' });
	});
	it('송장이 둘이면 상자마다 담긴 상품', () => {
		const v = detailView(detail(row(), { lines: [line(), line({ id: 'i2', name: '레몬 스틱', tracking_no: '999988887777' })] }));
		expect(v.ship.map((b) => [b.tracking, b.names])).toEqual([
			['561233449087', '포도 젤리'],
			['999988887777', '레몬 스틱']
		]);
	});
	it('송장 없음 — 결제 완료는 주황 · 배송 준비 중은 송장 수집 안내', () => {
		const none = [line({ tracking_no: null, courier: null, ship_status: 'PAID' })];
		expect(detailView(detail(row(), { lines: none })).noShip).toEqual({ text: '아직 입력하지 않았어요', tone: 'orange' });
		expect(detailView(detail(row({ console: con({ preparing: true }) }), { lines: none })).noShip).toEqual({ text: '이벗 발주됨 · 오후 6시 송장 수집', tone: 'grey' });
	});
	it('수취인은 서버 가린 값 · 없으면 —', () => {
		const v = detailView(detail(row(), { recipient: { name: '강*아', phone: null, address: '서울 마포구 ****' } }));
		expect(v.recipient.map((r) => [r.k, r.masked, r.field])).toEqual([
			['수취인', '강*아', 'name'],
			['연락처', '—', 'phone'],
			['주소', '서울 마포구 ****', 'address']
		]);
	});
	it('부분 환불 — 남은 금액은 서버 net · 줄 환불 수량', () => {
		const v = detailView(detail(row({ refund_amount: 32000, console: con({ tab: 'delivered', partial_refund: true, net: 22000 }) }), { lines: [line({ qty: 2, refunded_qty: 1, has_refund: true })] }));
		expect(v.refund).toBe('환불 ₩32,000 · 남은 금액 ₩22,000');
		expect(v.lines[0].qtyText).toBe('2개 · 환불 1');
	});
	it('크리에이터가 여럿이면 줄마다 크리에이터', () => {
		const v = detailView(detail(row({ seller_more: 1 }), { lines: [line(), line({ id: 'i2', name: '레몬 스틱', creator: '하늘', creator_handle: '@haneul', seller_id: 's2' })] }));
		expect(v.lines.map((l) => l.name)).toEqual(['포도 젤리 · 민지', '레몬 스틱 · 하늘']);
		expect(v.creators).toBe('민지 @minji, 하늘 @haneul');
	});
});

describe('처리 이력 — 서버 기록 그대로 글자만', () => {
	it('자동 기록', () => {
		expect(orderLogText({ action: 'paid', detail: { method: '카드', amount: 54000 } })).toBe('카드 결제 완료 · ₩54,000');
		expect(orderLogText({ action: 'deposit_wait', detail: { due: '2026-11-18T14:59:00Z' } })).toBe('무통장 입금 주문 · 11월 18일까지 입금');
		expect(orderLogText({ action: 'ebut_registered', detail: { lines: 2 } })).toBe('이벗 발주 · 배송 준비 중');
		expect(orderLogText({ action: 'shipped', detail: { courier: '롯데택배', tracking_no: '238077145502', ebut: true } })).toBe('이벗 송장 수집 · 롯데택배 238077145502');
		expect(orderLogText({ action: 'shipped', detail: { courier: '한진택배', tracking_no: '441022317765', ebut: false } })).toBe('송장 입력 · 한진택배 441022317765');
		expect(orderLogText({ action: 'claim', detail: { code: 'r-0314', kind: 'exchange' } })).toBe('교환 요청 r-0314 접수');
		expect(orderLogText({ action: 'refund', detail: { qty: 1, amount: 36000 } })).toBe('1개 환불 · ₩36,000');
		// 토스 취소 기록(취소 한 번 = 한 줄)은 금액 · 사유
		expect(orderLogText({ action: 'refund', detail: { amount: 30000, reason: '단순 변심' } })).toBe('환불 · ₩30,000 · 단순 변심');
	});
	it('운영 기록 · 모르는 동작', () => {
		expect(orderLogText({ action: 'recipient_view', detail: {} })).toBe('수취인 정보 열람');
		expect(orderLogText({ action: 'something_new', detail: {} })).toBe('something_new');
	});
	it('순서 그대로 · 누가', () => {
		expect(orderLogView([{ at: '2026-11-17T00:48:00Z', by: 'auto', action: 'delivered', detail: {} }, { at: '2026-11-17T01:05:00Z', by: 'operator', action: 'recipient_view', detail: {} }])).toEqual([
			{ at: '11월 17일 오전 9:48', text: '배송 완료', who: '자동' },
			{ at: '11월 17일 오전 10:05', text: '수취인 정보 열람', who: '운영' }
		]);
	});
});

describe('숫자 · 줄 읽기', () => {
	it('홈 숫자', () => {
		expect(orderCountsFromJson({ overdue: 2, overdue_oldest: 12 })).toEqual({ overdue: 2, overdueOldest: 12, ebutFail: 0 });
		expect(orderCountsFromJson({ overdue: 0, overdue_oldest: null })).toEqual({ overdue: 0, overdueOldest: null, ebutFail: 0 });
		expect(orderCountsFromJson(null)).toBeNull();
	});
	it('줄 — 운영 칸', () => {
		const l = line({ overdue: true, ebut: false, has_refund: true, refund_amount: 32000 });
		expect([l.overdue, l.ebut, l.hasRefund, l.refundAmount, l.sellerId, l.inTransit]).toEqual([true, false, true, 32000, 's1', true]);
		expect(lineFromJson(null)).toBeNull();
	});
});

describe('쓰기 창(0134) — 안내 · 거절 문구 · 처리 기록 글자', () => {
	it('정정 창의 고칠 상자 — 송장 칸 상자 그대로(같은 순서 · 담긴 상품)', () => {
		const two = [line(), line({ id: 'i2', name: '레몬 스틱', tracking_no: '999988887777', courier: '한진택배' })];
		expect(detailView(detail(row(), { lines: two })).fixBoxes).toEqual([
			{ carrier: 'CJ대한통운', tracking: '561233449087', names: '포도 젤리' },
			{ carrier: '한진택배', tracking: '999988887777', names: '레몬 스틱' }
		]);
		expect(detailView(detail(row())).fixBoxes).toEqual([{ carrier: 'CJ대한통운', tracking: '561233449087', names: '포도 젤리' }]);
		expect(detailView(detail(row(), { lines: [line({ tracking_no: null, courier: null, ship_status: 'PAID' })] })).fixBoxes).toEqual([]);
		// 배송 완료된 상자(서버 in_transit false)는 빠진다
		const mixed = [line({ in_transit: false, ship_status: 'DELIVERED' }), line({ id: 'i2', name: '레몬 스틱', tracking_no: '999988887777', courier: '한진택배' })];
		expect(detailView(detail(row(), { lines: mixed })).fixBoxes).toEqual([{ carrier: '한진택배', tracking: '999988887777', names: '레몬 스틱' }]);
		expect(detailView(detail(row(), { lines: mixed })).ship).toHaveLength(2);
	});
	it('배송 준비 중 주문이면 송장 입력 창에 이벗 안내', () => {
		expect(detailView(detail(row({ console: con({ preparing: true }) }))).ebutNote).toBe('이벗에 이미 발주된 주문이에요 · 이벗 송장이 오면 그 송장으로 바뀌어요');
		expect(detailView(detail(row())).ebutNote).toBeNull();
	});
	it('오늘 — 한국 날짜', () => {
		expect(kstToday(new Date('2026-12-01T15:30:00Z'))).toBe('2026-12-02');
		expect(kstToday(new Date('2026-12-01T14:59:00Z'))).toBe('2026-12-01');
	});
	it('배송 완료 거절 — 날짜가 틀리면 서버가 준 발송일', () => {
		expect(deliverFailText({ code: 'BAD_DATE', message: '배송일은 발송일 이후 · 오늘 이전이어야 해요', shippedAt: '2026-11-05T09:00:00Z' })).toBe('배송일은 발송일(11월 5일) 이후 · 오늘 이전이어야 해요');
		expect(deliverFailText({ code: 'NOT_SHIPPED', message: '배송 중인 줄이 없어요 — 먼저 송장을 넣어 주세요' })).toBe('배송 중인 줄이 없어요 — 먼저 송장을 넣어 주세요');
		expect(deliverFailText({})).toBe('잠시 후 다시 시도해주세요');
	});
	it('처리 기록 글자 — 송장 입력 · 정정 · 배송 완료 기록', () => {
		expect(orderLogText({ action: 'ship', detail: { courier: 'CJ대한통운', tracking_no: '561200001001' } })).toBe('송장 입력 · CJ대한통운 561200001001');
		expect(orderLogText({ action: 'fix_ship', detail: { courier: 'CJ대한통운', tracking_no: '561200009999', before: '561200001001', before_courier: 'CJ대한통운' } })).toBe('송장 정정 · 561200001001 → 561200009999');
		expect(orderLogText({ action: 'fix_ship', detail: { courier: '한진택배', tracking_no: '441000001001', before: '561200001001', before_courier: 'CJ대한통운' } })).toBe('송장 정정 · CJ대한통운 561200001001 → 한진택배 441000001001');
		expect(orderLogText({ action: 'deliver', detail: { delivered_at: '2026-11-16T03:00:00Z', lines: 1 } })).toBe('배송 완료 기록 (11월 16일)');
	});
});

describe('이벗 발주 · 송장 수집 실패(0138)', () => {
	const fail = (kind: 'prepare' | 'sync') => ({
		kind, at: '2026-12-02T02:05:00Z', reason: '이벗 서버 오류(HTTP 500)', tries: 3,
		items: [{ id: 'i1', name: '포도 젤리', option: '30포', code: 'grape-jelly' }, { id: 'i2', name: '레몬 스틱', option: null, code: 'lemon-stick' }]
	});
	it('목록 — 빨간 칩 · 둘째 줄(확인 필요) · 종류별 이름', () => {
		const p = listView({ tabs: { paid: 1, wait: 0, shipping: 0, delivered: 0, refunded: 0, all: 1 }, rows: [row({ console: con({ ebut_fail: 'prepare' }) })] }).rows[0];
		expect(p.chips).toContainEqual({ label: '이벗 발주 실패', tone: 'red' });
		expect(p.sub).toContain('이벗 발주 실패(확인 필요)');
		const s = listView({ tabs: { paid: 1, wait: 0, shipping: 0, delivered: 0, refunded: 0, all: 1 }, rows: [row({ console: con({ ebut_fail: 'sync' }) })] }).rows[0];
		expect(s.chips).toContainEqual({ label: '이벗 송장 수집 실패', tone: 'red' });
	});
	it('상세 — 머리 칩 · 빨간 상자(시안 세 줄 · 이유 · 상품코드)', () => {
		const v = detailView(detail(row({ console: con({ ebut_fail: 'prepare' }) }), { ebut_fail: fail('prepare') }));
		expect(v.headChips).toContainEqual({ label: '이벗 발주 실패', tone: 'red' });
		expect(v.ebutFail?.lines).toEqual(['이벗 발주가 3번 실패했어요(12월 2일 오전 11:05)', '이벗 관리자에서 아래 상품코드로 상품이 등록돼 있는지 확인해 주세요', '해결하면 다음 영업일 11시에 다시 발주돼요']);
		expect(v.ebutFail?.reason).toBe('이벗 서버 오류(HTTP 500)');
		expect(v.ebutFail?.items).toEqual([{ id: 'i1', name: '포도 젤리 · 30포', code: 'grape-jelly' }, { id: 'i2', name: '레몬 스틱', code: 'lemon-stick' }]);
		const s = detailView(detail(row({ console: con({ ebut_fail: 'sync' }) }), { ebut_fail: fail('sync') }));
		expect(s.ebutFail?.lines[0]).toBe('이벗 송장 수집이 3번 실패했어요(12월 2일 오전 11:05)');
		expect(s.ebutFail?.lines[2]).toContain('[송장 입력]');
		expect(detailView(detail(row())).ebutFail).toBeNull();
	});
	it('처리 이력 · 홈 숫자', () => {
		expect(orderLogText({ action: 'ebut_fail', detail: { kind: 'prepare', tries: 3, reason: '이벗이 1줄을 받지 않았어요(응답 success 아님)' } })).toBe('이벗 발주 실패(3번) · 이벗이 1줄을 받지 않았어요(응답 success 아님)');
		expect(orderLogText({ action: 'ebut_fail', detail: { kind: 'sync', tries: 3 } })).toBe('이벗 송장 수집 실패(3번)');
		expect(orderCountsFromJson({ overdue: 1, overdue_oldest: 12, ebut_fail: 2 })?.ebutFail).toBe(2);
		expect(orderCountsFromJson({ overdue: 1 })?.ebutFail).toBe(0);
	});
});

describe('예외 환불(0145) — 버튼 · 금액은 서버 refund 그대로', () => {
	it('대상 아님(서버 null) — 버튼 없음', () => {
		expect(detailView(detail(row())).exceptionRefund).toBeNull();
	});
	it('할 수 있음 — 금액은 서버 amount(실제 환불과 같은 precheck) · 잠기지 않음', () => {
		const v = detailView(detail(row(), { refund: { state: 'ok', claim: null, amount: 57000, reason_max: 200 } }));
		expect(v.exceptionRefund).toEqual({ locked: false, claim: null, claimHref: null, amountText: '₩57,000', ebutNote: null, reasonMax: 200 });
	});
	it('진행 중인 교환 · 환불 요청 — 잠그고 그 요청으로 가는 링크', () => {
		const v = detailView(detail(row(), { refund: { state: 'claim', claim: 'rq1234', amount: null, reason_max: 200 } }));
		expect(v.exceptionRefund).toEqual({ locked: true, claim: 'rq1234', claimHref: '/cs/rq1234', amountText: null, ebutNote: null, reasonMax: 200 });
	});
	it('처리 이력 — 운영 기록 exception_refund 는 금액 · 사유', () => {
		expect(orderLogText({ action: 'exception_refund', detail: { amount: 33000, reason: '택배 분실' } })).toBe('예외 환불 · ₩33,000 · 택배 분실');
		expect(orderLogView([{ at: '2026-12-30T03:00:00Z', by: 'operator', action: 'exception_refund', detail: { amount: 33000, reason: '택배 분실' } }])[0].who).toBe('운영');
	});
	it('거절 문구 — 확인 RPC 거절은 운영 문구 · 토스 거절은 환불 문구 · 사유 한도는 서버 max', () => {
		expect(exceptionRefundFailText({ code: 'CLAIM_OPEN' })).toContain('교환 · 환불 화면에서 먼저');
		expect(exceptionRefundFailText({ code: 'REASON_REQUIRED' })).toBe('환불 사유를 적어 주세요');
		expect(exceptionRefundFailText({ code: 'BAD_REASON', max: 200 })).toBe('환불 사유는 200자까지 적을 수 있어요');
		expect(exceptionRefundFailText({ code: 'WRONG_STATUS' })).toContain('새로 고쳐');
		expect(exceptionRefundFailText({ code: 'CANCEL_UNCERTAIN' })).toContain('결제 취소 결과를 확인하지 못했어요');
		expect(exceptionRefundFailText({ code: 'TOSS_ERROR', message: '카드사 거절' })).toBe('카드사 거절');
	});
	it('이벗에 이미 발주된 줄 — 줄 수는 서버 ebut_waiting · 있을 때만 창 안내 · 성공 알림 · 처리 이력', () => {
		const v = detailView(detail(row(), { refund: { state: 'ok', claim: null, amount: 57000, reason_max: 200, ebut_waiting: 2 } }));
		expect(v.exceptionRefund?.ebutNote).toBe('이벗에 이미 발주된 상품이 2건 있어요 · 환불해도 이벗 주문은 취소되지 않으니 이벗 관리자에서 따로 취소해 주세요');
		expect(detailView(detail(row(), { refund: { state: 'ok', claim: null, amount: 57000, reason_max: 200, ebut_waiting: 0 } })).exceptionRefund?.ebutNote).toBeNull();
		expect(exceptionRefundEbutNote(0)).toBeNull();
		expect(exceptionRefundToast('MYR-1534', { already: false, amount: 33000, ebutWaiting: 2 })).toBe('MYR-1534 · ₩33,000을 환불했어요 · 이벗 관리자에서 발주 2건을 취소해 주세요');
		expect(exceptionRefundToast('MYR-1534', { already: true, amount: 0, ebutWaiting: 2 })).toBe('이미 환불된 주문이에요');
		expect(orderLogText({ action: 'exception_refund', detail: { amount: 33000, reason: '택배 분실', ebut_waiting: 2 } })).toBe('예외 환불 · ₩33,000 · 택배 분실 · 이벗 발주된 줄 2건');
	});
	it('성공 알림 — 새로 환불 · 이미 환불', () => {
		expect(exceptionRefundToast('MYR-1534', { already: false, amount: 33000 })).toBe('MYR-1534 · ₩33,000을 환불했어요');
		expect(exceptionRefundToast('MYR-1534', { already: true, amount: 0 })).toBe('이미 환불된 주문이에요');
	});
});
