import { json } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import { hasAdmin } from '@sellery/myr-core/server/admin';
import { ledgerMessage, parseLedgerAddInput } from '$lib/ledger-actions';
import { addLedger } from '$lib/server/ledgers';
import { apiOperator } from '$lib/server/operator';

/**
 * POST /api/ledgers/[id]/add { amount, note? } — [제조금액 입력](원장 없음) · [제조 차수 추가](0147 `myr_app_admin_ledger_add`).
 *   - 운영자 세션만 · 처리한 운영자(p_admin)는 세션의 user id(처리 기록 mfg_add).
 *   - 금액 범위(BAD_AMOUNT · min · max) · 메모 길이(BAD_NOTE) · 대상 상품(WRONG_STATUS)은 서버가 정한다. 보증금은 바로 보관 중 · 보류된 정산이 있으면 같이 확정(응답 held).
 */
export const POST: RequestHandler = async (event) => {
	const op = await apiOperator(event);
	if (op instanceof Response) return op;
	if (!hasAdmin()) return json({ ok: false, code: 'NO_SERVICE_KEY', message: ledgerMessage('NO_SERVICE_KEY') }, { status: 503 });
	const parsed = parseLedgerAddInput(await event.request.json().catch(() => null));
	if (!parsed.ok) return json({ ok: false, code: 'BAD_INPUT', message: parsed.message }, { status: 400 });
	const r = await addLedger(event.params.id, parsed.value.amount, parsed.value.note, op.userId);
	if (!r.ok) return json({ ...r, message: ledgerMessage(r.code, r) }, { status: r.code === 'NOT_FOUND' ? 404 : 409 });
	return json(r);
};
