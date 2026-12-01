import { json } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import { hasAdmin } from '@sellery/myr-core/server/admin';
import { parseReviewInput, reviewMessage } from '$lib/product-actions';
import { apiOperator } from '$lib/server/operator';
import { reviewProduct } from '$lib/server/products';

/**
 * POST /api/products/[id]/review { decision, stock?, ebut?, mfg?, items? } — 신규 심사 승인 · 반려 · 일시중지 · 다시 판매 · 판매 종료(0130 `myr_app_admin_review_product`).
 *   - 운영자 세션만(apiOperator — 401 · 403 JSON). 승인한 운영자(p_reviewer)는 세션의 user id(백엔드 원칙 6).
 *   - 어떤 상태에서 어떤 처리가 되는지 · 재고 한도 · 이벗 코드 형식 · 원장은 서버가 정한다. 여기서는 입력 형식만(parseReviewInput).
 * 응답: 서버 응답 그대로 + message | { ok:false, code, message, max? }
 */
export const POST: RequestHandler = async (event) => {
	const op = await apiOperator(event);
	if (op instanceof Response) return op;
	if (!hasAdmin()) return json({ ok: false, code: 'NO_SERVICE_KEY', message: reviewMessage('NO_SERVICE_KEY') }, { status: 503 });
	const parsed = parseReviewInput(await event.request.json().catch(() => null));
	if (!parsed.ok) return json({ ok: false, code: 'BAD_INPUT', message: parsed.message }, { status: 400 });
	const r = await reviewProduct(event.params.id, parsed.value, op.userId);
	if (!r.ok) return json({ ...r, message: reviewMessage(r.code, r.max) }, { status: r.code === 'NOT_FOUND' ? 404 : 409 });
	return json(r);
};
