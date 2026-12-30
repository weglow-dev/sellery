/** 환불 순수 규칙 — 입력 검증 · 화면 판정 · RPC 파서 · 토스 Idempotency-Key (테스트 src/test/refund-rules.test.ts). docs/myr.md §6.3. */
import { ORDER_CODE_RE } from './checkout-rules';
import { QTY_INT_MAX } from './constants';
import { charLength, cleanMultiline, cleanText, sliceChars } from './text';
import type { OrderItem, OrderView } from './order-view';

/** note = 제품별 상세 내용(선택 · 크리에이터에게 전달 · 0067 줄 refund_reason 에 "사유 — 상세") · photos = 올린 사진 경로(0068 · 줄당 3장) — 금액·Idempotency-Key 에는 쓰지 않는다 */
export type RefundLine = { item_id: string; qty: number; note?: string; photos?: string[] };
export const UUID_RE = /^[0-9a-f-]{36}$/;
const obj = (v: unknown): Record<string, unknown> | null => (v && typeof v === 'object' && !Array.isArray(v) ? (v as Record<string, unknown>) : null);

export const REFUND_REASONS = ['단순 변심', '주문 실수', '배송 지연', '상품 불량·파손', '기타'] as const;
/** 환불 사유 한도(입력 형식 — 서버 myr_refund_reason_max · 0145: 환불 기록 myr_app_refund_record 가 자르는 길이 · 예외 환불 거절 BAD_REASON 의 max) */
export const REASON_MAX = 200;
export const REFUND_NOTE_MAX = 300;

/** 운영 예외 환불 사유(0145 · 입력 형식 규칙 — 서버 myr_app_admin_order_refund_check 가 최종 판정 · 한도는 서버 myr_refund_reason_max 와 같은 REASON_MAX).
 *  한 줄로 정리한다 — 토스 취소 사유 · 고객 · 크리에이터 환불 메일에 그대로 실린다 */
export function parseExceptionRefundReason(v: unknown): { ok: true; reason: string } | { ok: false; code: 'REASON_REQUIRED' | 'BAD_REASON' } {
	const reason = cleanText(v);
	if (!reason) return { ok: false, code: 'REASON_REQUIRED' };
	if (charLength(reason) > REASON_MAX) return { ok: false, code: 'BAD_REASON' };
	return { ok: true, reason };
}

/* ---- 사진(0068) — 버킷 myr-refunds · 경로 <order id>/<item id>/<uuid>.<ext> ---- */
export const REFUND_PHOTO_MAX = 3;
/** 버킷 한도 5MB · Vercel 서버리스 본문 4.5MB 가 먼저 막는다 → 4MB */
export const REFUND_PHOTO_MAX_BYTES = 4 * 1024 * 1024;
export const REFUND_PHOTO_TYPES: Readonly<Record<string, string>> = { 'image/jpeg': 'jpg', 'image/png': 'png', 'image/webp': 'webp' };
export const REFUND_PHOTO_ACCEPT = Object.keys(REFUND_PHOTO_TYPES).join(',');
const PHOTO_PATH_RE = /^[0-9a-f-]{36}\/[0-9a-f-]{36}\/[0-9a-f-]{36}\.(jpg|png|webp)$/;
export const refundPhotoPath = (orderId: string, itemId: string, ext: string, rand: string = crypto.randomUUID()): string => `${orderId}/${itemId}/${rand}.${ext}`;
/** 형식 + (주면) 그 주문(·줄) 아래인지 */
export function isRefundPhotoPath(path: string, orderId?: string, itemId?: string): boolean {
	if (!PHOTO_PATH_RE.test(path)) return false;
	if (orderId && !path.startsWith(`${orderId}/`)) return false;
	if (itemId && !path.startsWith(`${orderId}/${itemId}/`)) return false;
	return true;
}
/** 매직 바이트로 jpeg/png/webp 판별 — 브라우저가 준 MIME 은 믿지 않는다 */
export function sniffImageType(b: Uint8Array): { type: string; ext: string } | null {
	if (b.length >= 3 && b[0] === 0xff && b[1] === 0xd8 && b[2] === 0xff) return { type: 'image/jpeg', ext: 'jpg' };
	if (b.length >= 8 && b[0] === 0x89 && b[1] === 0x50 && b[2] === 0x4e && b[3] === 0x47 && b[4] === 0x0d && b[5] === 0x0a && b[6] === 0x1a && b[7] === 0x0a) return { type: 'image/png', ext: 'png' };
	if (b.length >= 12 && b[0] === 0x52 && b[1] === 0x49 && b[2] === 0x46 && b[3] === 0x46 && b[8] === 0x57 && b[9] === 0x45 && b[10] === 0x42 && b[11] === 0x50) return { type: 'image/webp', ext: 'webp' };
	return null;
}

/** POST /api/payments/cancel 본문 `{ orderCode, items?: [{ itemId, qty, note?, photos? }], reason? }` — items 비우면 전체 · note 는 정리해 300자(비면 뺀다) · photos 는 경로 형식 3장까지(비면 뺀다). 형식 틀리면 null */
export function parseCancelBody(v: unknown): { orderCode: string; items: RefundLine[]; reason: string } | null {
	const b = obj(v);
	if (!b) return null;
	const orderCode = typeof b.orderCode === 'string' ? b.orderCode.trim().toLowerCase() : '';
	if (!ORDER_CODE_RE.test(orderCode)) return null;
	const items: RefundLine[] = [];
	if (b.items !== undefined && b.items !== null) {
		if (!Array.isArray(b.items) || b.items.length > 50) return null;
		for (const raw of b.items) {
			const l = obj(raw);
			if (!l || typeof l.itemId !== 'string' || !UUID_RE.test(l.itemId) || !Number.isInteger(l.qty) || (l.qty as number) < 1 || (l.qty as number) > QTY_INT_MAX)
				return null;
			if (l.note !== undefined && l.note !== null && typeof l.note !== 'string') return null;
			// 상세 내용은 여러 줄 글 — 줄바꿈 · 이모지를 지우지 않는다
			const note = sliceChars(cleanMultiline(l.note), REFUND_NOTE_MAX);
			const line: RefundLine = { item_id: l.itemId, qty: l.qty as number };
			if (note) line.note = note;
			if (l.photos !== undefined && l.photos !== null) {
				if (!Array.isArray(l.photos) || l.photos.length > REFUND_PHOTO_MAX || !l.photos.every((p) => typeof p === 'string' && isRefundPhotoPath(p))) return null;
				if (l.photos.length) line.photos = [...new Set(l.photos as string[])];
			}
			items.push(line);
		}
	}
	const reason = cleanText(typeof b.reason === 'string' ? b.reason : '').slice(0, REASON_MAX);
	return { orderCode, items, reason };
}

/** 고객이 이 주문의 [교환 · 환불 신청] 페이지를 열 수 있나 — 서버가 줄마다 준 신청 길(refundPath · 0109 myr_line_customer_path)이 하나라도 있을 때.
 *  줄마다 길이 갈린다: instant = 셀프 바로 환불(서버 `myr_app_refund_precheck` 가 다시 막는다) · claim = 교환·환불 요청(`myr_app_claim_open` 도).
 *  열린 교환·환불 요청은 그 줄만 막는다(2026-11-13 결정 · 서버가 그 줄의 길을 비운다) — 같은 주문의 다른 상품은 신청할 수 있다.
 *  여기서는 판정하지 않는다 — 열 수 있는지는 서버 값(refundPath)이 먼저 정하고, 주문 상태는 입금 전 취소 표시(deposit)와 **안내 문구만** 고른다 */
export function customerCanRefund(
	o: Pick<OrderView, 'status' | 'items'> & { claimStatus?: OrderView['claimStatus'] }
): { ok: true; deposit: boolean } | { ok: false; reason: string; claimOpen?: true } {
	// 열 수 있는지는 서버 값 하나 — 주문 상태는 아래에서 문구(입금 전 취소 · 이미 환불 · 취소)만 고른다
	if (o.items.some((i) => i.refundPath !== null)) return { ok: true, deposit: o.status === 'WAITING_DEPOSIT' };
	if (o.status === 'REFUNDED') return { ok: false, reason: '이미 환불된 주문이에요' };
	if (o.status === 'CANCELED') return { ok: false, reason: '취소된 주문이에요' };
	// 신청할 수 있는 상품이 없고 열린 요청(0078 myr_order_claim_status)이 있으면 — 남은 상품이 모두 요청 중이다. 버튼은 비활성 · 안내만
	if (o.claimStatus) return { ok: false, reason: '진행 중인 교환 · 환불 요청이 끝나면 다시 신청할 수 있어요', claimOpen: true };
	return { ok: false, reason: '환불할 수 있는 상품이 없어요' };
}

/** 바로 환불할 수 있는 줄 — 서버 refundPath = instant */
export const customerRefundableItems = (items: OrderItem[]): OrderItem[] => items.filter((i) => i.refundPath === 'instant');
/** 줄의 남은 수량 — 서버 값(0097 myr_line_left · 환불 가드 TOO_MANY 와 같은 함수) 그대로 */
export const remainingQty = (i: Pick<OrderItem, 'leftQty'>): number => i.leftQty;


/** 토스 Idempotency-Key — 같은 주문·같은 줄 묶음의 재시도는 같은 키(토스가 같은 응답) · 다른 묶음은 다른 키. ≤ 300자.
 *  tag = 교환·환불 요청 코드(0078) — 요청에서 나간 환불은 요청마다 키가 달라야 한다(같은 줄 · 같은 수량이라도 차감 금액이 다를 수 있다) */
export function refundIdempotencyKey(orderId: string, items: RefundLine[], tag?: string): string {
	const part = [...items]
		.map((i) => `${i.item_id.slice(0, 8)}.${i.qty}`)
		.sort()
		.join('_');
	return `${orderId}:${part || 'all'}${tag ? `:${tag}` : ''}`.slice(0, 300);
}

/** 환불 금액 한 벌 — amount = 돌려줄 돈 · paid = 이번 환불의 결제 금액(상품 + 함께 돌려주는 처음 배송비 = precheck amount) · goods = 줄 합 ·
 *  shippingBack = 이번에 함께 돌려주는 처음 배송비(마지막 줄일 때) · deduction = 뺀 왕복 배송비. paid · goods · shippingBack 은 서버 precheck 값 그대로(0099).
 *  입금 전 취소(deposit)는 돈이 오가지 않아 amount 0 */
export type RefundQuoteLine = { itemId: string; qty: number; amount: number };
export type RefundQuote = {
	amount: number;
	paid: number;
	goods: number;
	shippingBack: number;
	deduction: number;
	full: boolean;
	deposit: boolean;
	/** 줄마다 요청 수량의 금액(precheck items · 서버 myr_line_amount) — 신청 화면의 줄 금액이 이 값을 쓴다 */
	lines: RefundQuoteLine[];
};

/** precheck 결과 → 환불 금액 한 벌. 실제 환불(refundItems)과 화면 예상 금액(refundQuote → 샵 신청 화면 · 콘솔 · 승인 메일)이 이 함수 하나를 쓴다(백엔드 원칙 1).
 *  금액은 전부 서버 값(0105 precheck — 차감 뒤 금액 myr_refund_after_deduction · 입금 전 취소 0원) — 여기서는 모양만 바꾼다 */
export function quoteFromPrecheck(pre: Pick<PrecheckOk, 'amount' | 'goods' | 'shippingBack' | 'deposit' | 'full' | 'items' | 'deduction' | 'refundAmount'>): RefundQuote {
	const lines = pre.items.map((i) => ({ itemId: i.item_id, qty: i.qty, amount: i.amount }));
	return { amount: pre.refundAmount, paid: pre.amount, goods: pre.goods, shippingBack: pre.shippingBack, deduction: pre.deduction, full: pre.full, deposit: pre.deposit, lines };
}

/** 신청 화면 줄 금액 — 서버 값만 고른다(화면이 단가 × 수량을 계산하지 않는다 · 0099).
 *  고르지 않았거나 남은 수량 전부면 줄의 leftAmount · 일부만 골랐으면 예상 금액 응답의 그 줄 금액 · 아직 응답이 없으면 null(화면은 수량만 보여 준다) */
export function refundLineAmount(it: Pick<OrderItem, 'id' | 'leftQty' | 'leftAmount'>, qty: number, quote: Pick<RefundQuote, 'lines'> | null): number | null {
	if (qty <= 0 || qty === it.leftQty) return it.leftAmount;
	const l = quote?.lines.find((x) => x.itemId === it.id && x.qty === qty);
	return l ? l.amount : null;
}

/** 예상 금액 API(샵 POST /api/refunds/quote) 본문 — mode instant = 바로 환불(결제완료 줄) · claim = 교환·환불 요청(배송준비중 이후 줄 · 사유로 차감이 정해진다) */
export type RefundQuoteBody = { orderCode: string; mode: 'instant' | 'claim'; reason: string; items: RefundLine[] };
export function parseRefundQuoteBody(body: unknown): RefundQuoteBody | null {
	const b = obj(body);
	if (!b) return null;
	const orderCode = typeof b.orderCode === 'string' ? b.orderCode.trim().toLowerCase() : '';
	if (!ORDER_CODE_RE.test(orderCode)) return null;
	if (b.mode !== 'instant' && b.mode !== 'claim') return null;
	if (!Array.isArray(b.items) || b.items.length === 0 || b.items.length > 50) return null;
	const items: RefundLine[] = [];
	for (const raw of b.items) {
		const x = obj(raw);
		const itemId = x && typeof x.itemId === 'string' ? x.itemId : '';
		const qty = x ? x.qty : null;
		if (!UUID_RE.test(itemId) || typeof qty !== 'number' || !Number.isInteger(qty) || qty < 1 || qty > QTY_INT_MAX) return null;
		if (items.some((i) => i.item_id === itemId)) return null;
		items.push({ item_id: itemId, qty });
	}
	return { orderCode, mode: b.mode, reason: typeof b.reason === 'string' ? b.reason.trim().slice(0, 40) : '', items };
}
/** 예상 금액 API 응답 → RefundQuote(형식이 다르면 null — 화면은 금액 대신 "확인 중") */
export function parseRefundQuote(json: unknown): RefundQuote | null {
	const o = obj(json);
	if (!o || o.ok !== true) return null;
	const n = (k: string) => (typeof o[k] === 'number' && Number.isFinite(o[k] as number) ? (o[k] as number) : null);
	const amount = n('amount');
	const paid = n('paid');
	const goods = n('goods');
	const shippingBack = n('shippingBack');
	if (amount === null || paid === null || goods === null || shippingBack === null) return null;
	const lines = (Array.isArray(o.lines) ? o.lines : [])
		.map(obj)
		.filter((x): x is Record<string, unknown> => !!x && typeof x.itemId === 'string' && Number.isInteger(x.qty) && Number.isInteger(x.amount))
		.map((x) => ({ itemId: x.itemId as string, qty: x.qty as number, amount: x.amount as number }));
	return { amount, paid, goods, shippingBack, deduction: n('deduction') ?? 0, full: o.full === true, deposit: o.deposit === true, lines };
}

/* ---- RPC 파서 ---- */
const str = (o: Record<string, unknown>, k: string): string | null => (typeof o[k] === 'string' ? (o[k] as string) : null);
const num = (o: Record<string, unknown>, k: string): number | null => (typeof o[k] === 'number' && Number.isFinite(o[k] as number) ? (o[k] as number) : null);

export type PrecheckOk = {
	ok: true;
	orderCode: string;
	orderStatus: string;
	paymentKey: string | null;
	/** 환불할 금액(차감 전) = goods + shippingBack — 셋 다 서버가 준다(0099 · 화면이 금액을 다시 나누지 않는다) */
	amount: number;
	goods: number;
	shippingBack: number;
	deposit: boolean;
	full: boolean;
	items: { item_id: string; qty: number; amount: number; seller_id: string | null }[];
	/** 0105 — 적용한 차감(입금 전 취소면 0) · 돌려줄 돈(myr_refund_after_deduction) · 토스 전액 취소 여부(myr_refund_cancel_full) */
	deduction: number;
	refundAmount: number;
	cancelFull: boolean;
	/** 0118 — 크리에이터별 환불 상품 금액(차감 전 · 실적에서 빠지는 금액 · 서버 myr_refund_seller_goods) — 크리에이터 환불 메일이 줄을 다시 더하지 않는다 */
	sellerGoods: Record<string, number>;
};
export type PrecheckResult = PrecheckOk | { ok: false; code: string; status?: string; items?: { item_id: string; reason: string; left: number }[] };
function sellerGoodsFrom(v: unknown): Record<string, number> {
	const o = obj(v);
	const out: Record<string, number> = {};
	if (o) for (const [k, n] of Object.entries(o)) if (typeof n === 'number' && Number.isFinite(n)) out[k] = n;
	return out;
}
export function parsePrecheckResult(json: unknown): PrecheckResult {
	const o = obj(json);
	if (!o) return { ok: false, code: 'BAD_RESULT' };
	if (o.ok === true) {
		const orderCode = str(o, 'order_code');
		const amount = num(o, 'amount');
		const goods = num(o, 'goods');
		const shippingBack = num(o, 'shipping_back');
		const refundAmount = num(o, 'refund_amount');
		if (!orderCode || amount === null || goods === null || shippingBack === null || refundAmount === null) return { ok: false, code: 'BAD_RESULT' };
		const items = (Array.isArray(o.items) ? o.items : [])
			.map(obj)
			.filter((x): x is Record<string, unknown> => !!x && typeof x.item_id === 'string')
			.map((x) => ({ item_id: x.item_id as string, qty: num(x, 'qty') ?? 0, amount: num(x, 'amount') ?? 0, seller_id: str(x, 'seller_id') }));
		return {
			ok: true,
			orderCode,
			orderStatus: str(o, 'order_status') ?? '',
			paymentKey: str(o, 'payment_key'),
			amount,
			goods,
			shippingBack,
			deposit: o.deposit === true,
			full: o.full === true,
			items,
			deduction: num(o, 'deduction') ?? 0,
			refundAmount,
			cancelFull: o.cancel_full === true,
			sellerGoods: sellerGoodsFrom(o.seller_goods)
		};
	}
	const items = (Array.isArray(o.items) ? o.items : [])
		.map(obj)
		.filter((x): x is Record<string, unknown> => !!x && typeof x.item_id === 'string')
		.map((x) => ({ item_id: x.item_id as string, reason: str(x, 'reason') ?? '', left: num(x, 'left') ?? 0 }));
	return { ok: false, code: str(o, 'code') ?? 'BAD_RESULT', status: str(o, 'status') ?? undefined, items };
}

/** mismatch(0105) — 받은 금액(got)과 record 가 precheck 로 다시 계산한 금액(expected · 계산 실패면 null)이 다르다. 기록은 됐다 → 운영 큐로 알린다 */
export type RecordResult =
	| { ok: true; already: boolean; orderCode: string; status: string; amount: number; mismatch: { expected: number | null; got: number | null } | null }
	| { ok: false; code: string };
export function parseRecordResult(json: unknown): RecordResult {
	const o = obj(json);
	if (!o) return { ok: false, code: 'BAD_RESULT' };
	if (o.ok === true)
		return {
			ok: true,
			already: o.already === true,
			orderCode: str(o, 'order_code') ?? '',
			status: str(o, 'status') ?? '',
			amount: num(o, 'amount') ?? 0,
			mismatch: o.mismatch === true ? { expected: num(o, 'expected'), got: num(o, 'got') } : null
		};
	return { ok: false, code: str(o, 'code') ?? 'BAD_RESULT' };
}

/** 실패 code → 고객 문구 */
export const REFUND_MESSAGES: Record<string, string> = {
	NOT_FOUND: '주문을 찾을 수 없어요',
	SHIPPED: '출고 준비가 시작된 상품은 교환·환불 요청으로 신청해주세요',
	WRONG_STATUS: '환불할 수 없는 상태의 주문이에요',
	BAD_ITEMS: '환불 수량을 확인해주세요',
	BAD_DEDUCTION: '차감 금액이 올바르지 않아요',
	DEDUCTION_TOO_BIG: '차감 금액이 환불 금액보다 커요',
	NOTHING_LEFT: '환불할 수 있는 상품이 없어요',
	FORBIDDEN: '본인의 주문만 환불할 수 있어요',
	CANCEL_UNCERTAIN: '결제 취소 결과를 확인하지 못했어요 — 잠시 후 주문 상세에서 상태를 확인해주세요',
	TOSS_ERROR: '결제 취소에 실패했어요 — 잠시 후 다시 시도해주세요',
	NO_SERVICE_KEY: '환불 처리가 아직 설정되지 않았어요',
	BAD_REQUEST: '요청 형식이 올바르지 않습니다',
	UNAUTHORIZED: '로그인이 필요합니다'
};
export const refundMessage = (code: string, fallback?: string | null): string => fallback || REFUND_MESSAGES[code] || '환불 처리에 실패했어요';
