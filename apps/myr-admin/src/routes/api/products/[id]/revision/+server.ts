import { json } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import { hasAdmin } from '@sellery/myr-core/server/admin';
import { parseRevisionInput, reviewMessage } from '$lib/product-actions';
import { apiOperator } from '$lib/server/operator';
import { reviewRevision } from '$lib/server/products';

/**
 * POST /api/products/[id]/revision { decision: approve|reject, items? } — 판매 중 상품 수정본 반영 승인 · 반려(0074 · 0120 `myr_app_admin_review_revision`).
 *   - 운영자 세션만 · 처리한 운영자(p_reviewer)는 세션의 user id. 그사이 수정본이 정리됐거나 상품 상태가 바뀌면 서버가 NOT_FOUND · WRONG_STATUS 로 거절한다.
 */
export const POST: RequestHandler = async (event) => {
	const op = await apiOperator(event);
	if (op instanceof Response) return op;
	if (!hasAdmin()) return json({ ok: false, code: 'NO_SERVICE_KEY', message: reviewMessage('NO_SERVICE_KEY') }, { status: 503 });
	const parsed = parseRevisionInput(await event.request.json().catch(() => null));
	if (!parsed.ok) return json({ ok: false, code: 'BAD_INPUT', message: parsed.message }, { status: 400 });
	const r = await reviewRevision(event.params.id, parsed.value.decision, parsed.value.items, op.userId);
	if (!r.ok) return json({ ...r, message: reviewMessage(r.code, r.max) }, { status: r.code === 'NOT_FOUND' ? 404 : 409 });
	return json(r);
};
