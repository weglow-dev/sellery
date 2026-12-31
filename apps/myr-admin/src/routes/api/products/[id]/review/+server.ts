import { json } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import { hasAdmin } from '@sellery/myr-core/server/admin';
import { parseReviewInput, reviewMessage } from '$lib/product-actions';
import { apiOperator } from '$lib/server/operator';
import { checkEbutStockCode } from '$lib/server/ebut-stock';
import { reviewProduct } from '$lib/server/products';

/**
 * POST /api/products/[id]/review { decision, stock?, ebut?, mfg?, items? } — 신규 심사 승인 · 반려 · 일시중지 · 다시 판매 · 판매 종료(0130 `myr_app_admin_review_product`).
 *   - 운영자 세션만(apiOperator — 401 · 403 JSON). 승인한 운영자(p_reviewer)는 세션의 user id(백엔드 원칙 6).
 *   - 어떤 상태에서 어떤 처리가 되는지 · 재고 한도 · 이벗 코드 형식 · 원장은 서버가 정한다. 여기서는 입력 형식만(parseReviewInput).
 *   - 이벗 상품코드로 승인하면 먼저 이벗에 그 코드를 물어본다(0139 checkEbutStockCode) — 없는 코드면 승인하지 않는다(EBUT_CODE_NOT_FOUND) ·
 *     있으면 재고를 가져와 저장 · 이벗이 응답하지 않으면 승인하고 5분 크론이 다시 가져온다 · 응답에 ebut_check(창 안내 글자).
 * 응답: 서버 응답 그대로 + message | { ok:false, code, message, max? }
 */
export const POST: RequestHandler = async (event) => {
	const op = await apiOperator(event);
	if (op instanceof Response) return op;
	if (!hasAdmin()) return json({ ok: false, code: 'NO_SERVICE_KEY', message: reviewMessage('NO_SERVICE_KEY') }, { status: 503 });
	const parsed = parseReviewInput(await event.request.json().catch(() => null));
	if (!parsed.ok) return json({ ok: false, code: 'BAD_INPUT', message: parsed.message }, { status: 400 });
	const check = parsed.value.decision === 'approve' && parsed.value.ebut ? await checkEbutStockCode(parsed.value.ebut) : null;
	if (check?.state === 'missing') return json({ ok: false, code: 'EBUT_CODE_NOT_FOUND', message: reviewMessage('EBUT_CODE_NOT_FOUND') }, { status: 409 });
	const r = await reviewProduct(event.params.id, parsed.value, op.userId);
	if (!r.ok) return json({ ...r, message: reviewMessage(r.code, r.max, r.min) }, { status: r.code === 'NOT_FOUND' ? 404 : 409 });
	return json({ ...r, ebut_check: check });
};
