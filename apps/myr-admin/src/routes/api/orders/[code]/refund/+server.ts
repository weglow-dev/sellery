import { json } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import { hasAdmin } from '@sellery/myr-core/server/admin';
import { parseExceptionRefundReason } from '@sellery/myr-core/refund-rules';
import { exceptionRefundFailText } from '$lib/order-view';
import { apiOperator } from '$lib/server/operator';
import { exceptionRefund } from '$lib/server/orders';

/**
 * POST /api/orders/[code]/refund { reason } — 주문 상세 [예외 환불](0145 · 교환 · 환불 요청 없이 그 주문의 남은 줄 전부를 바로 환불).
 *   - 운영자 세션만 · 처리한 운영자는 세션의 user id(운영 처리 기록 exception_refund).
 *   - 허용은 버튼과 같은 서버 판정(myr_admin_order_refund_state) — 진행 중인 교환 · 환불 요청이 있으면 CLAIM_OPEN(+ 요청 코드).
 *   - 돈은 refundItems 하나(actor admin · 금액은 precheck · 사유는 토스 취소 사유 · 고객 · 크리에이터 환불 메일에 그대로).
 *   - 성공 응답 ebutWaiting = 환불 직전 이벗에 발주돼 있던 줄 수(myr_order_ebut_waiting) — 이벗 주문은 취소되지 않으니 화면이 "이벗 관리자에서 취소" 를 알린다.
 *   - 거부: BAD_INPUT(사유 비움 · 200자 넘음 — 화면도 같은 규칙) · NOT_FOUND · REASON_REQUIRED · BAD_REASON · CLAIM_OPEN · WRONG_STATUS · 환불 함수 거절(TOSS_ERROR · CANCEL_UNCERTAIN · NOTHING_LEFT …)
 */
export const POST: RequestHandler = async (event) => {
	const op = await apiOperator(event);
	if (op instanceof Response) return op;
	if (!hasAdmin()) return json({ ok: false, code: 'NO_SERVICE_KEY', message: exceptionRefundFailText({ code: 'NO_SERVICE_KEY' }) }, { status: 503 });
	const body = (await event.request.json().catch(() => null)) as Record<string, unknown> | null;
	const parsed = parseExceptionRefundReason(body?.reason);
	if (!parsed.ok) return json({ ok: false, code: 'BAD_INPUT', field: 'reason', message: exceptionRefundFailText({ code: parsed.code }) }, { status: 400 });
	const r = await exceptionRefund(event.params.code, parsed.reason, op.userId);
	if (!r.ok) return json({ ...r, message: exceptionRefundFailText(r) }, { status: r.code === 'NOT_FOUND' ? 404 : r.code === 'DB_ERROR' ? 500 : 409 });
	return json(r);
};
