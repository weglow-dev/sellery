import { json } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import { hasAdmin } from '$lib/server/admin';
import { rejectCron } from '$lib/server/cron';
import { runEbutStockSync } from '$lib/server/ebut-stock';

/**
 * GET|POST /api/cron/ebut-stock — 5분마다 이벗 재고(stockstatus)를 가져와 DB(myr_ebut_stock)에 넣는다(0139 · vercel.json `*\/5 * * * *` · CRON_SECRET).
 *   바인허브 EbutStockService 의 5분 캐시와 같은 역할 — 판매 가능 재고(이벗 재고 − 안 나간 수량)는 DB 가 그 순간 계산한다(myr_product_left).
 *   이벗이 응답하지 않으면 저장하지 않는다(마지막 성공 값이 남는다) · 이벗 계정 키가 없으면 { ok, skipped: 'disabled' }.
 */
const handle: RequestHandler = async ({ request }) => {
	const rejected = rejectCron(request);
	if (rejected) return rejected;
	if (!hasAdmin()) return json({ ok: false, code: 'NO_SERVICE_KEY' }, { status: 503 });
	try {
		return json(await runEbutStockSync());
	} catch (e) {
		console.error('[cron/ebut-stock] failed:', e instanceof Error ? e.message : e);
		return json({ ok: false, code: 'FAILED' }, { status: 500 });
	}
};
export const GET = handle;
export const POST = handle;
