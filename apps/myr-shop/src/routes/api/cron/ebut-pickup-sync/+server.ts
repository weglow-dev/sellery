import { json } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import { hasAdmin } from '$lib/server/admin';
import { rejectCron } from '$lib/server/cron';
import { runClaimPickupSync } from '$lib/server/ebut-pickup';

/**
 * GET|POST /api/cron/ebut-pickup-sync — 매일 오전 10시(KST) 이벗에 접수된 회수의 회수 운송장을 받아 온다(exprtbstatus · 0142 · vercel.json `0 1 * * *` UTC · CRON_SECRET).
 *   바인허브 AssignPickupReturnNumber 와 같다 — 운송장이 아직 없거나 이벗이 실패하면 기록 없이 다음 날 다시.
 *   회수 도착은 판정하지 않는다 — 운영이 택배 조회로 확인하고 [회수 완료(운영 확인)].
 */
const handle: RequestHandler = async ({ request }) => {
	const rejected = rejectCron(request);
	if (rejected) return rejected;
	if (!hasAdmin()) return json({ ok: false, code: 'NO_SERVICE_KEY' }, { status: 503 });
	try {
		return json({ ok: true, ...(await runClaimPickupSync()) });
	} catch (e) {
		console.error('[cron/ebut-pickup-sync] failed:', e instanceof Error ? e.message : e);
		return json({ ok: false, code: 'FAILED' }, { status: 500 });
	}
};
export const GET = handle;
export const POST = handle;
