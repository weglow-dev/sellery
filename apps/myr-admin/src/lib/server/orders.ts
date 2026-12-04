/**
 * 운영 콘솔 주문(0133) — 목록 · 상세 · 홈/메뉴 숫자 · 수취인 원문(열람 기록). service role 로 부른다 —
 * **부르기 전에 호출자가 requireOperator · apiOperator 로 운영자를 확인한다**(RPC 는 service_role 만).
 * 응답 판정 값은 그대로 넘기고, 화면 모양은 `$lib/order-view`(순수)가 만든다.
 */
import './env';
import { admin } from '@sellery/myr-core/server/admin';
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
		ebut_fail: (r.ebut_fail as AdminOrderDetail['ebut_fail']) ?? null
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
