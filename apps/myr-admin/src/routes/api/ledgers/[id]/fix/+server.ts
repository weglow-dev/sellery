import { json } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import { hasAdmin } from '@sellery/myr-core/server/admin';
import { ledgerMessage, parseLedgerFixInput } from '$lib/ledger-actions';
import { fixLedger } from '$lib/server/ledgers';
import { apiOperator } from '$lib/server/operator';

/**
 * POST /api/ledgers/[id]/fix { seq, amount, note? } — [정정](0147 `myr_app_admin_ledger_fix`).
 *   - 운영자 세션만 · 처리한 운영자(p_admin)는 세션의 user id(처리 기록 mfg_fix · mfg_note).
 *   - 금액을 바꾸면 잘못된 차수는 무효로 남기고 새 차수 · 금액이 같고 메모만 다르면 그 차수의 메모만. 바뀐 게 없으면 SAME.
 *   - 무효 · 환급된 차수(ALREADY_VOIDED · REFUNDED) · 이미 상계한 금액보다 작은 금액(USED · shortfall) · 금액 범위는 서버가 정한다.
 */
export const POST: RequestHandler = async (event) => {
	const op = await apiOperator(event);
	if (op instanceof Response) return op;
	if (!hasAdmin()) return json({ ok: false, code: 'NO_SERVICE_KEY', message: ledgerMessage('NO_SERVICE_KEY') }, { status: 503 });
	const parsed = parseLedgerFixInput(await event.request.json().catch(() => null));
	if (!parsed.ok) return json({ ok: false, code: 'BAD_INPUT', message: parsed.message }, { status: 400 });
	const r = await fixLedger(event.params.id, parsed.value.seq, parsed.value.amount, parsed.value.note, op.userId);
	if (!r.ok) return json({ ...r, message: ledgerMessage(r.code, r) }, { status: r.code === 'NOT_FOUND' ? 404 : 409 });
	return json(r);
};
