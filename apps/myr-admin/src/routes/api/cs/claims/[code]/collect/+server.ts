import { json } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import { hasAdmin } from '@sellery/myr-core/server/admin';
import { claimFailText, collectToast } from '$lib/claim-view';
import { apiOperator } from '$lib/server/operator';
import { collectClaim } from '$lib/server/claims';

/**
 * POST /api/cs/claims/[code]/collect — [회수 완료](0143 myr_app_admin_claim_collected · 운영 처리 기록).
 *   - 버튼과 같은 서버 판정(myr_claim_collect_mode): 회수 운송장이 나왔거나 직접 회수 주문이면 그대로.
 *   - 본문 { noTracking: true } = [운송장 없이 회수 완료] — 회수 신청 실패 · 운송장 대기에서만(아니면 NO_TRACKING · PICKUP_FAILED · 신청 중 BUSY).
 *   - 환불할 차례가 되면 바로 환불(실패는 1번으로 세고 샵 크론이 이어서 · 3번이면 환불 실패).
 */
export const POST: RequestHandler = async (event) => {
	const op = await apiOperator(event);
	if (op instanceof Response) return op;
	if (!hasAdmin()) return json({ ok: false, code: 'NO_SERVICE_KEY', message: claimFailText('NO_SERVICE_KEY') }, { status: 503 });
	const body = (await event.request.json().catch(() => null)) as { noTracking?: unknown } | null;
	const r = await collectClaim(event.params.code, op.userId, body?.noTracking === true);
	if (!r.ok) return json({ ...r, message: claimFailText(r.code) }, { status: r.code === 'NOT_FOUND' ? 404 : r.code === 'DB_ERROR' ? 500 : 409 });
	return json({ ok: true, toast: collectToast(r) });
};
