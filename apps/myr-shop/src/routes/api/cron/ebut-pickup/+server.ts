import { json } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import { hasAdmin } from '$lib/server/admin';
import { rejectCron } from '$lib/server/cron';
import { runClaimPickups } from '$lib/server/ebut-pickup';

/**
 * GET|POST /api/cron/ebut-pickup — 5분마다 승인된 교환 · 환불 요청 중 회수가 필요한 것을 이벗에 회수 신청(exprtakeback · 0142 · vercel.json `*\/5 * * * *` · CRON_SECRET).
 *   같은 묶음 · 같은 원 송장은 한 번 · 실패하면 "회수 신청 실패"로 남고 다시 시도하지 않는다(운영 콘솔 [회수 다시 신청]).
 *   이벗 계정 키가 없으면 { skipped: 'disabled' }.
 */
const handle: RequestHandler = async ({ request }) => {
	const rejected = rejectCron(request);
	if (rejected) return rejected;
	if (!hasAdmin()) return json({ ok: false, code: 'NO_SERVICE_KEY' }, { status: 503 });
	try {
		return json({ ok: true, ...(await runClaimPickups()) });
	} catch (e) {
		console.error('[cron/ebut-pickup] failed:', e instanceof Error ? e.message : e);
		return json({ ok: false, code: 'FAILED' }, { status: 500 });
	}
};
export const GET = handle;
export const POST = handle;
