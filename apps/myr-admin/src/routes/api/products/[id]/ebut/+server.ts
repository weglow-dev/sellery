import { json } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import { hasAdmin } from '@sellery/myr-core/server/admin';
import { parseEbutInput, reviewMessage } from '$lib/product-actions';
import { apiOperator } from '$lib/server/operator';
import { setEbutCode } from '$lib/server/products';

/**
 * POST /api/products/[id]/ebut { code } — 상품 관리 [이벗 상품코드] 입력 · 수정 · 지우기(0130 `myr_app_admin_set_ebut_code`).
 *   - 운영자 세션만 · 처리한 운영자(p_admin)는 세션의 user id(처리 기록 0132). 빈 값이면 지운다(재고 수정 잠금이 풀린다 — 이벗 코드로 잘못 승인한 상품을 되돌리는 길).
 *   - 판매 중 · 일시중지가 아니면 WRONG_STATUS · 형식이 틀리면 BAD_EBUT_CODE · 그대로면 NO_CHANGE — 서버가 정한다.
 */
export const POST: RequestHandler = async (event) => {
	const op = await apiOperator(event);
	if (op instanceof Response) return op;
	if (!hasAdmin()) return json({ ok: false, code: 'NO_SERVICE_KEY', message: reviewMessage('NO_SERVICE_KEY') }, { status: 503 });
	const parsed = parseEbutInput(await event.request.json().catch(() => null));
	if (!parsed.ok) return json({ ok: false, code: 'BAD_INPUT', message: parsed.message }, { status: 400 });
	const r = await setEbutCode(event.params.id, parsed.value.code, op.userId);
	if (!r.ok) return json({ ...r, message: reviewMessage(r.code, r.max) }, { status: r.code === 'NOT_FOUND' ? 404 : 409 });
	return json(r);
};
