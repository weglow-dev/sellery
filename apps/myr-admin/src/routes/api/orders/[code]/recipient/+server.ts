import { json } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import { hasAdmin } from '@sellery/myr-core/server/admin';
import { apiOperator } from '$lib/server/operator';
import { revealRecipient } from '$lib/server/orders';

/**
 * POST /api/orders/[code]/recipient — 주문 상세 수취인 · 연락처 · 주소 [보기](0133 `myr_app_admin_order_recipient`).
 *   - 운영자 세션만 · 열람한 운영자(p_admin)는 세션의 user id — 서버가 운영 처리 기록(0132)에 recipient_view 를 남긴다.
 *   - 원문은 이 응답에만 싣고 화면이 몇 초 보여 준 뒤 가린다(목록 · 상세 응답에는 가린 값만).
 */
export const POST: RequestHandler = async (event) => {
	const op = await apiOperator(event);
	if (op instanceof Response) return op;
	if (!hasAdmin()) return json({ ok: false, code: 'NO_SERVICE_KEY' }, { status: 503 });
	const r = await revealRecipient(event.params.code, op.userId);
	if (!r.ok) return json(r, { status: r.code === 'NOT_FOUND' ? 404 : 500 });
	return json(r, { headers: { 'cache-control': 'no-store' } });
};
