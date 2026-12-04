import { json } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import { hasAdmin } from '@sellery/myr-core/server/admin';
import { answerFailText } from '$lib/inquiry-view';
import { apiOperator } from '$lib/server/operator';
import { answerAdminCs } from '$lib/server/cs';

/**
 * POST /api/cs/inquiries/[code]/answer { body } — 고객 문의 [대행 답변 보내기](0140 · 기존 myr_app_cs_reply · actor admin).
 *   - 운영자 세션만 · 메시지 actor_user_id 는 세션 운영자 · 고객에게는 크리에이터 이름으로(sender seller · actor_role admin).
 *   - 답변 대기일 때만(ANSWERED · 답변은 한 번) · 한도는 문의 답변 한도 하나(myr_cs_body_max · 2000자 — 거절 BAD_BODY) — 서버가 정한다.
 *   - 성공하면 크리에이터 답변과 같은 고객 답변 메일(받을 이메일이 있는 고객만).
 */
export const POST: RequestHandler = async (event) => {
	const op = await apiOperator(event);
	if (op instanceof Response) return op;
	if (!hasAdmin()) return json({ ok: false, code: 'NO_SERVICE_KEY', message: answerFailText('NO_SERVICE_KEY') }, { status: 503 });
	const b = (await event.request.json().catch(() => null)) as { body?: unknown } | null;
	if (!b || typeof b.body !== 'string') return json({ ok: false, code: 'BAD_BODY', message: answerFailText('BAD_BODY') }, { status: 400 });
	const r = await answerAdminCs(op.userId, event.params.code, b.body);
	if (!r.ok) return json({ ...r, message: answerFailText(r.code) }, { status: r.code === 'NOT_FOUND' ? 404 : r.code === 'DB_ERROR' ? 500 : 409 });
	return json({ ok: true, mailed: r.mailed });
};
