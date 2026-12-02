import { json } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import { hasAdmin } from '@sellery/myr-core/server/admin';
import { parseStockInput, reviewMessage } from '$lib/product-actions';
import { apiOperator } from '$lib/server/operator';
import { setStock } from '$lib/server/products';

/**
 * POST /api/products/[id]/stock { stock } — 상품 관리 [재고 수정](0130 `myr_app_admin_set_stock` · 남은 재고를 stock 으로).
 *   - 운영자 세션만 · 처리한 운영자(p_admin)는 세션의 user id(처리 기록 0132). 판매 중 · 일시중지가 아니면 WRONG_STATUS · 이벗 상품코드가 있으면 STOCK_LOCKED · 한도 밖이면 BAD_STOCK(max) — 서버가 정한다.
 */
export const POST: RequestHandler = async (event) => {
	const op = await apiOperator(event);
	if (op instanceof Response) return op;
	if (!hasAdmin()) return json({ ok: false, code: 'NO_SERVICE_KEY', message: reviewMessage('NO_SERVICE_KEY') }, { status: 503 });
	const parsed = parseStockInput(await event.request.json().catch(() => null));
	if (!parsed.ok) return json({ ok: false, code: 'BAD_INPUT', message: parsed.message }, { status: 400 });
	const r = await setStock(event.params.id, parsed.value.stock, op.userId);
	if (!r.ok) return json({ ...r, message: reviewMessage(r.code, r.max) }, { status: r.code === 'NOT_FOUND' ? 404 : 409 });
	return json(r);
};
