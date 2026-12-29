// CS 관리 › 교환 · 환불(7번 · 0078) — apps/myr-influencer/src/lib/claims.ts (탭 · 기한 · 승인 버튼 · 메시지 칩 · 처리 내역)
import { describe, expect, it } from 'vitest';
import { claimFromJson, type Claim } from '@sellery/myr-core/claim-rules';
import { approveLabel, claimOrderedAmount, claimShipping, claimTabCounts, consoleTimeline, decideConfirm, dueText, filterClaims, isUrgentPending, replyChips, resolutionOptions } from '../lib/claims';

const NOW = new Date('2026-11-06T12:00:00Z');
const claim = (o: Record<string, unknown> = {}) =>
	claimFromJson({
		id: 'c1',
		code: 'rq2001',
		status: 'pending',
		// open · waiting = 서버 값(0099 · 0116) — 픽스처는 서버가 그 상태에 주는 값
		open: !['done', 'rejected'].includes(String(o.status ?? 'pending')),
		waiting: (o.status ?? 'pending') === 'pending',
		step: 'decide',
		kind: 'refund',
		reason: '단순 변심',
		qty: 1,
		photos: [],
		options: ['partial', 'refund'],
		return_fee: 6000,
		deduction: 0,
		amount: 32000,
		created_at: '2026-11-06T10:00:00Z',
		buyer_name: '홍길동',
		order: { id: 'o', code: 'myr1001', is_member: true, item: { id: 'i', name: '포도 젤리', option: '', qty: 1, unit_price: 32000, refunded_qty: 0, status: 'PAID', ship_status: 'DELIVERED' } },
		...o
	}) as Claim;

describe('탭 — 서버 값 waiting · open(0116 myr_claim_waiting · 0099 myr_claim_status_open)', () => {
	it('처리 대기 = waiting · 진행 중 = 열렸지만 기다리지 않음 · 완료 = 닫힘(반려 포함) · 전체 = 모두', () => {
		const list = [
			claim(),
			claim({ id: 'c2', status: 'progress', waiting: false }),
			claim({ id: 'c3', status: 'done', open: false, waiting: false }),
			claim({ id: 'c4', status: 'rejected', open: false, waiting: false })
		];
		expect(claimTabCounts(list).map((t) => [t.id, t.count])).toEqual([['pending', 1], ['progress', 1], ['done', 2], ['all', 4]]);
		expect(filterClaims(list, 'done').map((c) => c.id)).toEqual(['c3', 'c4']);
		// 상태 글자로 다시 판정하지 않는다 — 서버가 waiting 이라 하면 처리 대기
		expect(filterClaims([claim({ status: 'progress', waiting: true })], 'pending')).toHaveLength(1);
	});
});

describe('답변 기한 — 서버 값 due(0116 myr_claim_due_json · 설정 myr_claim_answer)', () => {
	const due = (days: number) => ({ at: '2026-11-08T10:00:00Z', days, overdue: days === 0, urgent: days <= 1 });
	it('문구만 고른다 — N일 안 · 오늘 안 · 지났어요 · 급함은 서버 urgent', () => {
		expect(claim({ due: due(2) }).due).toEqual(due(2));
		expect(dueText(claim({ due: due(2) }))).toBe('2일 안에 답변');
		expect(dueText(claim({ due: due(1) }))).toBe('오늘 안에 답변해주세요');
		expect(dueText(claim({ due: due(0) }))).toBe('답변 기한이 지났어요');
		expect([isUrgentPending(claim({ due: due(1) })), isUrgentPending(claim({ due: due(2) }))]).toEqual([true, false]);
		// 기다리지 않는 요청은 서버가 due 를 싣지 않는다 — 문구 · 강조 없음
		expect([claim({ status: 'progress', waiting: false }).due, dueText(claim()), isUrgentPending(claim())]).toEqual([null, '', false]);
	});
});

describe('처리 방법 · 승인 버튼 · 메시지', () => {
	it('선택지는 서버 options 순서 · 승인 라벨은 고른 방법(선택지 밖이면 안내)', () => {
		const c = claim();
		expect(resolutionOptions(c).map((o) => o.title)).toEqual(['부분 환불 (왕복 배송비 차감)', '전액 환불']);
		// 금액은 서버 예상 금액(claimQuotes) — 처리 방법마다 그 칸의 금액
		const quotes = { options: { partial: { amount: 33000, paid: 39000, goods: 36000, shippingBack: 3000, deduction: 6000, full: true, deposit: false, lines: [] }, refund: { amount: 39000, paid: 39000, goods: 36000, shippingBack: 3000, deduction: 0, full: true, deposit: false, lines: [] } } };
		expect(resolutionOptions(c, quotes).map((o) => o.desc)).toEqual(['₩33,000 (상품 ₩36,000 + 배송비 ₩3,000 − 왕복 배송비 ₩6,000) · 회수 확인 뒤 환불', '₩39,000 (상품 ₩36,000 + 배송비 ₩3,000) · 회수 확인 뒤 환불']);
		expect(approveLabel(c, 'partial')).toBe('부분 환불 (왕복 배송비 차감) 승인');
		expect(approveLabel(c, null)).toBe('처리 방법을 선택하세요');
		expect(approveLabel(c, 'reship')).toBe('처리 방법을 선택하세요');
		// 서버가 고를 수 없다고 한 처리(0105 option_deductions null — 차감 뒤 0원 이하)는 선택지에서 뺀다 · 차감 0 은 그대로
		expect(resolutionOptions(claim({ option_deductions: { partial: null, refund: 0 } })).map((o) => o.id)).toEqual(['refund']);
		expect(resolutionOptions(claim({ option_deductions: { partial: 0, refund: 0 } })).map((o) => o.id)).toEqual(['partial', 'refund']);
	});
	it('승인 · 반려 전 한 번 더 확인 — 버튼만 [정말 반려하기] · [정말 승인하기]', () => {
		const c = claim();
		expect(decideConfirm(c, 'reject', null)).toEqual({ button: '정말 반려하기' });
		expect(decideConfirm(c, 'approve', 'partial')).toEqual({ button: '정말 승인하기' });
		// 처리 방법을 안 골랐거나 선택지 밖이면 확인 단계로 가지 않는다
		expect([decideConfirm(c, 'approve', null), decideConfirm(c, 'approve', 'reship')]).toEqual([null, null]);
	});
	it('메시지 칩 — 고른 방법 안내 + 반려 안내', () => {
		expect(replyChips(null).map((r) => r.name)).toEqual(['반려 안내']);
		expect(replyChips('reship').map((r) => r.name)).toEqual(['재발송 안내', '반려 안내']);
		expect(replyChips('partial')[0].text).toContain('왕복 배송비');
	});
});

describe('처리 내역', () => {
	it('처리 대기 → 접수(상대 시각) + 확인 대기 중 · 마지막 줄 표시', () => {
		const rows = consoleTimeline(claim(), NOW);
		expect(rows.map((r) => [r.title, r.when, r.done, r.last])).toEqual([
			['요청 접수', '2시간 전', true, false],
			['크리에이터 확인', '대기 중', false, true]
		]);
	});
	it('부분 환불 끝 → 승인 메시지 · 환불 금액(차감)', () => {
		const rows = consoleTimeline(
			claim({ status: 'done', step: null, resolution: 'partial', message: '확인했어요', decided_at: '2026-11-06T11:00:00Z', needs_collect: true, collected_at: '2026-11-06T11:30:00Z', needs_refund: true, deduction: 6000, refund_amount: 26000, refund_paid: 32000, shipping_back: 0, refunded_at: '2026-11-06T11:59:30Z' }),
			NOW
		);
		expect(rows[1].when).toBe('1시간 전 · 확인했어요');
		// 운영이 대신 처리(0143 decided_role admin) — 승인 줄에만 "운영팀이 처리"
		const proxy = consoleTimeline(claim({ status: 'rejected', step: null, message: '개봉 제품이라 어려워요', decided_at: '2026-11-06T11:00:00Z', decided_role: 'admin' }), NOW);
		expect(proxy.map((r) => r.when)).toEqual(['2시간 전', '1시간 전 · 운영팀이 처리 · 개봉 제품이라 어려워요']);
		expect(rows[3]).toEqual({ title: '환불 완료', when: '방금 · ₩26,000 (상품 ₩32,000 − 왕복 배송비 ₩6,000)', done: true, last: true });
	});
});

describe('주문 · 배송 — 문의 상세와 같은 표(0080)', () => {
	const ord = (status: string, item: Record<string, unknown>) => ({ id: 'o', code: 'myr1001', status, paid_at: '2026-11-01T00:00:00Z', is_member: true, item: { id: 'i', name: '포도 젤리', option: '', qty: 1, unit_price: 32000, refunded_qty: 0, status: 'PAID', ...item } });
	it('배송 완료 줄 → 운송장(조회 링크) · 발송일 · 배송 완료', () => {
		const s = claimShipping(claim({ order: ord('PAID', { ship_status: 'DELIVERED', courier: 'CJ대한통운', tracking_no: '612300000010', shipped_at: '2026-11-02T00:00:00Z', delivered_at: '2026-11-03T00:00:00Z' }) }));
		expect(s.label).toBe('배송 완료');
		// 이 칸은 요청이 걸린 줄 하나 — "주문 상품" 이 아니라 "요청 상품"(같은 주문의 다른 상품은 없다)
		expect(s.rows.map((r) => r.k)).toEqual(['요청 상품', '결제일', '운송장', '발송일', '배송 완료']);
		expect(s.rows.find((r) => r.k === '운송장')).toMatchObject({ v: 'CJ대한통운 612300000010' });
		expect(s.rows.find((r) => r.k === '운송장')!.href).toBeTruthy();
	});
	it('배송 준비중 줄 → 송장 없이 출고 안내 · 부분 환불 주문이어도 줄 배송 상태', () => {
		const s = claimShipping(claim({ order: ord('PARTIAL_REFUNDED', { ship_status: 'PREPARING' }) }));
		expect(s.label).toBe('부분 환불');
		expect(s.rows.find((r) => r.k === '출고')!.v).toBe('MYR 물류센터에서 준비 중');
		expect(s.rows.some((r) => r.k === '운송장')).toBe(false);
	});
	it('상품 금액(그 줄 전체 수량) · 주문 배송비(0090) — 무료배송이면 "무료배송"', () => {
		const paid = claimShipping(claim({ order: { ...ord('PAID', { ship_status: 'PREPARING', qty: 2, amount: 64000 }), shipping_fee: 3000 } })); // 줄 금액은 서버 값(0099 item.amount)
		// 같은 주문의 내 다른 상품(0100) — 요청 상품 바로 아래 "함께 주문한 상품" · 줄 상태는 주문 탭과 같은 문구
		const withOthers = claimShipping(claim({ order: { ...ord('PAID', { ship_status: 'DELIVERED' }), others: [
			{ id: 'x1', name: '포도 젤리', option: '', qty: 1, ship_status: 'DELIVERED', live: true, left_qty: 1 },
			{ id: 'x2', name: '레몬', option: '2개 세트', qty: 2, ship_status: 'DELIVERED', live: true, left_qty: 1, refunded_qty: 1, has_refund: true }
		] } }));
		expect(withOthers.rows.slice(0, 3)).toEqual([
			{ k: '요청 상품', v: '포도 젤리 × 1' },
			{ k: '함께 주문한 상품', v: '포도 젤리 × 1 · 배송 완료' },
			{ k: '', v: '레몬 (2개 세트) × 2 · 1개 환불' }
		]);
		expect(paid.rows.find((r) => r.k === '상품 금액')!.v).toBe('₩64,000 (2개)');
		// 제품 카드도 같은 값 — 요청 수량(1개)이 아니라 주문 수량 전체
		expect(claimOrderedAmount(claim({ qty: 1, order: { ...ord('PAID', { ship_status: 'PREPARING', qty: 2, amount: 64000 }), shipping_fee: 3000 } }))).toBe(64000); // 줄 금액은 서버 값(0099 item.amount)
		expect(paid.rows.find((r) => r.k === '배송비')!.v).toBe('₩3,000');
		const free = claimShipping(claim({ order: { ...ord('PAID', { ship_status: 'PREPARING' }), shipping_fee: 0 } }));
		expect(free.rows.find((r) => r.k === '배송비')!.v).toBe('무료배송');
		// 옛 응답(0090 전 · shipping_fee 없음) — 금액 칸을 그리지 않는다(무료배송으로 잘못 보이지 않게)
		expect(claimShipping(claim({ order: ord('PAID', { ship_status: 'PREPARING' }) })).rows.some((r) => r.k === '배송비' || r.k === '상품 금액')).toBe(false);
	});
	it('옛 응답(주문 상태 · 송장 없음) → 결제 완료 주문 · 줄 배송 상태로', () => {
		const c = claim();
		expect([c.order.status, c.order.item.courier, c.order.item.trackingNo]).toEqual(['PAID', null, null]);
		expect(claimShipping(c).label).toBe('배송 완료');
	});
});
