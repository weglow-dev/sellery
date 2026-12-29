import { json } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import { hasAdmin } from '@sellery/myr-core/server/admin';
import { claimFailText, pickupToast } from '$lib/claim-view';
import { apiOperator } from '$lib/server/operator';
import { requestClaimPickup } from '$lib/server/claims';

/**
 * POST /api/cs/claims/[code]/pickup — [회수 다시 신청](0142 myr_app_claim_pickup_begin · 크론과 같은 묶음 · 같은 이벗 호출).
 *   - 접수 전(신청할 차례 · 실패)일 때만 — 거부 코드는 서버(NOT_FOUND · NOT_PENDING · BUSY) · 이벗 키 없으면 EBUT_DISABLED.
 *   - 이벗이 거절하면 ok · requested false + 이유(요청은 다시 회수 신청 실패로 남는다).
 *   - 결과는 운영 처리 기록에 pickup(접수 코드) · pickup_fail(이유) · 처리한 운영자는 세션에서(0143).
 */
export const POST: RequestHandler = async (event) => {
	const op = await apiOperator(event);
	if (op instanceof Response) return op;
	if (!hasAdmin()) return json({ ok: false, code: 'NO_SERVICE_KEY', message: claimFailText('NO_SERVICE_KEY') }, { status: 503 });
	const r = await requestClaimPickup(event.params.code, op.userId);
	if (!r.ok) return json({ ...r, message: claimFailText(r.code) }, { status: r.code === 'NOT_FOUND' ? 404 : r.code === 'DB_ERROR' ? 500 : r.code === 'EBUT_DISABLED' ? 503 : 409 });
	return json({ ok: true, toast: pickupToast(r) });
};
