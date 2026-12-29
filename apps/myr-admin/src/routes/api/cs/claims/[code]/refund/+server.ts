import { json } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import { hasAdmin } from '@sellery/myr-core/server/admin';
import { claimFailText, refundToast } from '$lib/claim-view';
import { apiOperator } from '$lib/server/operator';
import { retryClaimRefund } from '$lib/server/claims';

/**
 * POST /api/cs/claims/[code]/refund — [환불 다시](환불할 차례인 요청만 · NOT_READY). 실제 환불은 refundItems 하나(샵 크론 · 고객 환불과 같은 함수 · 같은 금액 계산).
 *   - 성공이면 실패 횟수가 0으로 · 실패면 1 늘고 이유를 남긴다(운영 처리 기록 refund · refund_fail).
 */
export const POST: RequestHandler = async (event) => {
	const op = await apiOperator(event);
	if (op instanceof Response) return op;
	if (!hasAdmin()) return json({ ok: false, code: 'NO_SERVICE_KEY', message: claimFailText('NO_SERVICE_KEY') }, { status: 503 });
	const r = await retryClaimRefund(event.params.code, op.userId);
	if (!r.ok) return json({ ...r, message: claimFailText(r.code) }, { status: r.code === 'NOT_FOUND' ? 404 : r.code === 'DB_ERROR' ? 500 : 409 });
	return json({ ok: true, toast: r.refund ? refundToast(r.refund) : { text: '환불할 차례가 아니에요', tone: 'error' } });
};
