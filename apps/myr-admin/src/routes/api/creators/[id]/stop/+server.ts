import { json } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import { hasAdmin } from '@sellery/myr-core/server/admin';
import { stopMessage, stopNoteError } from '$lib/creator-view';
import { apiOperator } from '$lib/server/operator';
import { stopCreator } from '$lib/server/creators';

/**
 * POST /api/creators/[id]/stop { action, note? } — 크리에이터 상세 [정지](action stop · 사유 필수) · [복구](action restore · 사유 없음)(0137).
 *   - 운영자 세션만 · 처리한 운영자(p_admin)는 세션의 user id — 서버가 운영 처리 기록(0132 · stop · restore)을 남긴다.
 *   - 허용은 버튼과 같은 서버 판정(myr_admin_creator_can — 아니면 WRONG_STATUS) · MYR 크리에이터가 아니면 NOT_FOUND.
 *   - 입력 형식(사유 있음 · 300자)은 여기서 먼저 보고 서버가 최종(NOTE_REQUIRED).
 */
export const POST: RequestHandler = async (event) => {
	const op = await apiOperator(event);
	if (op instanceof Response) return op;
	if (!hasAdmin()) return json({ ok: false, code: 'NO_SERVICE_KEY', message: stopMessage('NO_SERVICE_KEY') }, { status: 503 });
	const body = (await event.request.json().catch(() => null)) as Record<string, unknown> | null;
	const action = body?.action === 'stop' || body?.action === 'restore' ? body.action : null;
	if (!action) return json({ ok: false, code: 'BAD_ACTION', message: stopMessage('BAD_ACTION') }, { status: 400 });
	const note = action === 'stop' && typeof body?.note === 'string' ? body.note.trim() : null;
	if (action === 'stop') {
		const bad = stopNoteError(note ?? '');
		if (bad) return json({ ok: false, code: 'NOTE_REQUIRED', message: bad }, { status: 400 });
	}
	const r = await stopCreator(event.params.id, action, note, op.userId);
	if (!r.ok) return json({ ...r, message: stopMessage(r.code) }, { status: r.code === 'NOT_FOUND' ? 404 : r.code === 'DB_ERROR' ? 500 : 409 });
	return json(r);
};
