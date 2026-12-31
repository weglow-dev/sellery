import { json } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import { hasAdmin } from '@sellery/myr-core/server/admin';
import { ledgerMessage } from '$lib/ledger-actions';
import { getLedger } from '$lib/server/ledgers';
import { apiOperator } from '$lib/server/operator';

/**
 * GET /api/ledgers/[id] — 제조금액 입력 창을 열 때 필요한 값(0147 `myr_app_admin_ledger` 의 form · can · 상품 · 크리에이터 이름).
 *   원장 목록의 [제조금액 입력] · 상품 관리의 [제조금액 입력] 이 창을 열기 직전에 읽는다(원장 상세는 화면 데이터에 이미 있다). 운영자 세션만.
 */
export const GET: RequestHandler = async (event) => {
	const op = await apiOperator(event);
	if (op instanceof Response) return op;
	if (!hasAdmin()) return json({ ok: false, code: 'NO_SERVICE_KEY', message: ledgerMessage('NO_SERVICE_KEY') }, { status: 503 });
	const d = await getLedger(event.params.id);
	if (!d || !d.form) return json({ ok: false, code: 'NOT_FOUND', message: ledgerMessage('NOT_FOUND') }, { status: 404 });
	return json({ ok: true, product: d.row.name, creator: d.row.seller.name, can: d.can ?? { add: false, fix: false }, form: d.form });
};
