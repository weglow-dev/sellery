/**
 * 운영 콘솔 주문(0133) — 목록 · 상세 · 홈/메뉴 숫자 · 수취인 원문(열람 기록). service role 로 부른다 —
 * **부르기 전에 호출자가 requireOperator · apiOperator 로 운영자를 확인한다**(RPC 는 service_role 만).
 * 응답 판정 값은 그대로 넘기고, 화면 모양은 `$lib/order-view`(순수)가 만든다.
 */
import './env';
import { admin } from '@sellery/myr-core/server/admin';
import { refundItems } from '@sellery/myr-core/server/refund';
import { lineFromJson, orderCountsFromJson, type AdminOrderCounts, type AdminOrderDetail, type AdminOrderLine, type AdminOrderList, type OrderTab } from '$lib/order-view';

/** 목록 — 탭 · 검색(주문번호 · 주문자 · 상품 · 크리에이터 — 서버에서 찾는다) · 탭 숫자는 검색과 관계없이 전체 */
export async function listOrders(tab: OrderTab, q: string): Promise<AdminOrderList> {
	const { data, error } = await admin().rpc('myr_app_admin_orders', { p_tab: tab, p_q: q || null });
	if (error) throw new Error(`admin orders failed: ${error.message}`);
	const r = data as { ok: boolean; code?: string } & Partial<AdminOrderList>;
	if (!r?.ok) throw new Error(`admin orders rejected: ${r?.code}`);
	return { tabs: r.tabs as AdminOrderList['tabs'], rows: r.rows ?? [] };
}

/** 상세 — 없는 주문이면 null. 주소의 주문번호는 대소문자를 가리지 않는다(서버가 소문자로) */
export async function getOrder(code: string): Promise<AdminOrderDetail | null> {
	if (!code || code.length > 40) return null;
	const { data, error } = await admin().rpc('myr_app_admin_order', { p_code: code });
	if (error) throw new Error(`admin order failed: ${error.message}`);
	const r = data as { ok: boolean; lines?: unknown[] } & Partial<Omit<AdminOrderDetail, 'lines'>>;
	if (!r?.ok || !r.row) return null;
	return {
		row: r.row,
		order: r.order as AdminOrderDetail['order'],
		recipient: r.recipient as AdminOrderDetail['recipient'],
		lines: (r.lines ?? []).map(lineFromJson).filter((l): l is AdminOrderLine => !!l),
		claims: r.claims ?? [],
		log: r.log ?? [],
		ebut_fail: (r.ebut_fail as AdminOrderDetail['ebut_fail']) ?? null,
		refund: (r.refund as AdminOrderDetail['refund']) ?? null
	};
}

/** 수취인 원문 — 운영자 [보기] 때만 · 서버가 열람 기록(0132 myr_admin_actions recipient_view)을 남긴다 · adminId = 세션 운영자 */
export async function revealRecipient(code: string, adminId: string): Promise<{ ok: true; recipient: { name: string | null; phone: string | null; address: string | null } } | { ok: false; code: string }> {
	const { data, error } = await admin().rpc('myr_app_admin_order_recipient', { p_code: code, p_admin: adminId });
	if (error) {
		console.error('[orders] recipient failed:', error.message);
		return { ok: false, code: 'DB_ERROR' };
	}
	const r = data as { ok: boolean; code?: string; recipient?: { name: string | null; phone: string | null; address: string | null } };
	return r?.ok && r.recipient ? { ok: true, recipient: r.recipient } : { ok: false, code: r?.code ?? 'DB_ERROR' };
}

export type ExceptionRefundResult = { ok: true; already: boolean; amount: number; /** 환불 직전 이벗에 발주돼 있던 줄 수 — 이벗 관리자에서 따로 취소해야 한다 */ ebutWaiting: number } | { ok: false; code: string; claim?: string | null; max?: number; message?: string };

/** 예외 환불(0145) — 교환 · 환불 요청 없이 운영이 그 주문의 남은 줄 전부를 바로 환불한다.
 *  ① 확인 `myr_app_admin_order_refund_check`(허용 = 버튼과 같은 myr_admin_order_refund_state · 진행 중 요청이면 CLAIM_OPEN · 사유)
 *  ② 돈은 refundItems 하나(actor admin · 줄 비움 = 남은 줄 전부 · 금액은 precheck · 고객 · 크리에이터 환불 메일에 사유)
 *  ③ 새로 환불했으면 운영 처리 기록 exception_refund(실제 돌려준 금액 · 사유 · 운영자 · 이벗 발주 줄 수). 기록이 실패해도 돈은 나갔으니 성공으로 돌려주고 로그만 남긴다.
 *  이벗에 이미 발주된 줄은 환불해도 이벗 주문이 취소되지 않는다(취소 API 없음) — 확인 응답의 ebut_waiting(환불 직전 값)을 기록 · 성공 알림에 싣는다.
 *  reason 은 라우트가 parseExceptionRefundReason 으로 정리한 값 · adminId = 세션 운영자 */
export async function exceptionRefund(code: string, reason: string, adminId: string): Promise<ExceptionRefundResult> {
	const { data, error } = await admin().rpc('myr_app_admin_order_refund_check', { p_code: code, p_reason: reason });
	if (error) {
		console.error('[orders] refund check failed:', error.message);
		return { ok: false, code: 'DB_ERROR' };
	}
	const c = data as { ok: boolean; code?: string; order_id?: string; order_code?: string; claim?: string | null; max?: number; ebut_waiting?: number };
	if (!c?.ok || !c.order_id || !c.order_code) return { ok: false, code: c?.code ?? 'DB_ERROR', claim: c?.claim ?? null, max: c?.max };
	let out: Awaited<ReturnType<typeof refundItems>>;
	try {
		out = await refundItems({ actor: 'admin', actorId: null, orderId: c.order_id, items: [], reason });
	} catch (e) {
		console.error('[orders] exception refund failed:', e instanceof Error ? e.message : e);
		return { ok: false, code: 'DB_ERROR' };
	}
	if (!out.ok) return { ok: false, code: out.code, message: out.message };
	if (!out.already) {
		const { error: logError } = await admin().rpc('myr_app_admin_order_refund_log', { p_code: c.order_code, p_reason: reason, p_amount: out.refunded, p_admin: adminId, p_ebut_waiting: c.ebut_waiting ?? 0 });
		if (logError) console.error(`[orders] exception refund log failed ${c.order_code}:`, logError.message);
	}
	return { ok: true, already: out.already, amount: out.refunded, ebutWaiting: out.already ? 0 : (c.ebut_waiting ?? 0) };
}

/** 홈 · 메뉴 숫자 — 실패해도 화면은 살린다(null · 로그만) */
export async function orderCounts(): Promise<AdminOrderCounts | null> {
	try {
		const { data, error } = await admin().rpc('myr_app_admin_order_counts', {});
		if (error) throw new Error(error.message);
		return orderCountsFromJson(data);
	} catch (e) {
		console.error('[orders] counts failed:', e instanceof Error ? e.message : e);
		return null;
	}
}
