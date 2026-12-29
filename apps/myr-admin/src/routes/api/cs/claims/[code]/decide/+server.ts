import { json } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import { hasAdmin } from '@sellery/myr-core/server/admin';
import { parseClaimDecideBody } from '@sellery/myr-core/claim-rules';
import { claimFailText, decideToast } from '$lib/claim-view';
import { apiOperator } from '$lib/server/operator';
import { decideClaimAsAdmin } from '$lib/server/claims';

/**
 * POST /api/cs/claims/[code]/decide { decision, resolution, message } — 교환 · 환불 [승인] [반려] 운영 대행(0143 myr_app_admin_claim_decide).
 *   - 운영자 세션만 · 처리한 운영자는 세션에서(본문에서 받지 않는다) · 처리한 쪽 admin · 운영 처리 기록.
 *   - 크리에이터 승인과 같은 본문 · 같은 고객 메일 · 처리 대기일 때만(NOT_PENDING) · 메시지 한도는 서버(BAD_MESSAGE · max).
 *   - 승인 뒤 서버 값대로 회수 없는 환불은 바로 환불 · 회수가 필요하면 바로 이벗 회수 신청.
 */
export const POST: RequestHandler = async (event) => {
	const op = await apiOperator(event);
	if (op instanceof Response) return op;
	if (!hasAdmin()) return json({ ok: false, code: 'NO_SERVICE_KEY', message: claimFailText('NO_SERVICE_KEY') }, { status: 503 });
	const body = parseClaimDecideBody(await event.request.json().catch(() => null));
	if (!body) return json({ ok: false, code: 'BAD_REQUEST', message: claimFailText('BAD_REQUEST') }, { status: 400 });
	const r = await decideClaimAsAdmin(op.userId, event.params.code, body);
	if (!r.ok) return json({ ...r, message: claimFailText(r.code, r.max) }, { status: r.code === 'NOT_FOUND' ? 404 : r.code === 'DB_ERROR' ? 500 : 409 });
	return json({ ok: true, toast: decideToast(body.decision, r) });
};
