import { json } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import { hasAdmin } from '@sellery/myr-core/server/admin';
import { settleCheckMessage, settleNoteError } from '$lib/creator-view';
import { apiOperator } from '$lib/server/operator';
import { checkSettle } from '$lib/server/creators';

/**
 * POST /api/creators/[id]/settle { decision, at, note? } — 크리에이터 상세 사업자 · 정산 정보 [확인 완료](verify) · [다시 입력 요청](reject · 사유 필수)(0136).
 *   - 운영자 세션만 · 처리한 운영자(p_admin)는 세션의 user id — 서버가 운영 처리 기록(0132 · settle_verify · settle_reject)을 남긴다.
 *   - at = 화면에 띄운 제출 시각(그사이 크리에이터가 다시 냈으면 STALE) · 허용은 버튼과 같은 서버 판정(myr_admin_creator_can — 아니면 NOT_PENDING).
 *   - verify 는 승인 때 토스에 반영할 할 일이 있으면 토스에 한 번 반영한 뒤 확인(실패하면 확인 중 그대로 · TOSS_FAILED).
 *   - 입력 형식(사유 있음 · 300자)은 여기서 먼저 보고 서버가 최종(NOTE_REQUIRED).
 */
export const POST: RequestHandler = async (event) => {
	const op = await apiOperator(event);
	if (op instanceof Response) return op;
	if (!hasAdmin()) return json({ ok: false, code: 'NO_SERVICE_KEY', message: settleCheckMessage('NO_SERVICE_KEY') }, { status: 503 });
	const body = (await event.request.json().catch(() => null)) as Record<string, unknown> | null;
	const decision = body?.decision === 'verify' || body?.decision === 'reject' ? body.decision : null;
	const at = typeof body?.at === 'string' ? body.at.trim() : '';
	if (!decision || !at) return json({ ok: false, code: 'BAD_REQUEST', message: settleCheckMessage('BAD_REQUEST') }, { status: 400 });
	const note = decision === 'reject' && typeof body?.note === 'string' ? body.note.trim() : null;
	if (decision === 'reject') {
		const bad = settleNoteError(note ?? '');
		if (bad) return json({ ok: false, code: 'NOTE_REQUIRED', message: bad }, { status: 400 });
	}
	const r = await checkSettle(event.params.id, decision, at, note, op.userId);
	if (!r.ok) return json({ ...r, message: settleCheckMessage(r.code) }, { status: r.code === 'NOT_FOUND' ? 404 : r.code === 'DB_ERROR' ? 500 : 409 });
	return json(r);
};
