/**
 * 발송 처리 — 운영 콘솔 주문 상세 [송장 입력] · [송장 정정] · [배송 완료](myr-admin `/api/orders/[code]/ship` · `/deliver` · 0134).
 *   shipOrder(input, adminId, mode, from)  `myr_app_admin_ship` — mode ship = 안 보낸 줄만(다른 상자는 그대로) · fix = 고른 상자(from 송장)를 단 줄만 → 새로 기록했을 때만 고객 배송 시작 메일(넣은 송장 · 정정도 다시)
 *   deliverOrder(input, adminId) `myr_app_admin_deliver` — 배송 완료 수동 기록(정산 0087 의 선행 조건 · 메일 없음)
 * 허용(버튼과 같은 myr_admin_order_can)과 운영 처리 기록(0132)은 RPC 가 한다. 운영자 확인은 라우트가(apiOperator) · adminId 는 세션 user id.
 */
import { parseShipResult, type DeliverInput, type ShipInput, type ShipResult } from '../ship-rules';
import { admin } from './admin.server';
import { notifyOrderShipped } from './mail-events.server';

export type ShipMode = 'ship' | 'fix';
export async function shipOrder(input: ShipInput, adminId: string | null = null, mode: ShipMode | null = null, from: string | null = null): Promise<ShipResult> {
	const { data, error } = await admin().rpc('myr_app_admin_ship', { p_order_code: input.orderCode, p_courier: input.courier, p_tracking_no: input.trackingNo, p_admin: adminId, p_mode: mode, p_from: from });
	if (error) {
		console.error('[ship] myr_app_admin_ship failed:', error.message);
		return { ok: false, code: 'DB_ERROR' };
	}
	const res = parseShipResult(data);
	// 정정(다른 운송장으로 다시)도 새 기록이라 메일을 다시 보낸다 — 멱등 키가 운송장을 포함해 같은 운송장으로는 한 번만
	if (res.ok && !res.already) await notifyOrderShipped(res.orderId, { courier: res.courier, trackingNo: res.trackingNo });
	return res;
}

/** 배송 완료 수동 기록(0088) — 운영이 택배사 조회로 확인한 뒤. 메일은 보내지 않는다(배송 완료 메일은 없다) */
export type DeliverResult = { ok: true; already: boolean; orderCode: string; delivered: number; deliveredAt: string | null } | { ok: false; code: string; status?: string; shippedAt?: string | null };
export async function deliverOrder(input: DeliverInput, adminId: string | null = null): Promise<DeliverResult> {
	const { data, error } = await admin().rpc('myr_app_admin_deliver', { p_order_code: input.orderCode, p_delivered_at: input.deliveredAt, p_admin: adminId });
	if (error) {
		console.error('[ship] myr_app_admin_deliver failed:', error.message);
		return { ok: false, code: 'DB_ERROR' };
	}
	const r = (data ?? {}) as { ok?: boolean; code?: string; status?: string; already?: boolean; order_code?: string; delivered?: number; delivered_at?: string; shipped_at?: string | null };
	// BAD_DATE 면 발송 시각(0134 · 화면 문구 "발송일(11월 5일) 이후")
	if (!r.ok) return { ok: false, code: r.code ?? 'DB_ERROR', status: r.status, shippedAt: r.shipped_at ?? null };
	return { ok: true, already: r.already === true, orderCode: r.order_code ?? input.orderCode, delivered: r.delivered ?? 0, deliveredAt: r.delivered_at ?? null };
}
