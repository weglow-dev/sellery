import { json } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import { hasAdmin } from '@sellery/myr-core/server/admin';
import { partnerFailMessage } from '@sellery/myr-core/partner-talk';
import { apiOperator } from '$lib/server/operator';
import { replyTalk } from '$lib/server/talk';

/**
 * POST /api/talk/[seller] { body } — 파트너팀 톡 답장(0125 `myr_app_admin_partner_reply`).
 *   - 운영자 세션만(apiOperator). 보낸 운영자(p_admin)는 세션 user id(백엔드 원칙 6) · 크리에이터에게는 "MYR 파트너팀"으로 보인다.
 *   - 본문 형식(앞뒤 공백 뺀 1~2000자)은 서버가 최종 판정(BAD_BODY + max). 방이 없던 크리에이터면 답장 때 방이 생긴다.
 */
export const POST: RequestHandler = async (event) => {
	const op = await apiOperator(event);
	if (op instanceof Response) return op;
	if (!hasAdmin()) return json({ ok: false, code: 'NO_SERVICE_KEY', message: '콘솔 서버 설정이 아직 끝나지 않았어요' }, { status: 503 });
	const b = (await event.request.json().catch(() => null)) as { body?: unknown } | null;
	const body = typeof b?.body === 'string' ? b.body : '';
	const r = await replyTalk(event.params.seller, body, op.userId);
	if (!r.ok) {
		const message = r.code === 'NOT_FOUND' ? '크리에이터를 찾을 수 없어요' : partnerFailMessage(r.code);
		return json({ ...r, message }, { status: r.code === 'NOT_FOUND' ? 404 : r.code === 'DB_ERROR' ? 500 : 409 });
	}
	return json({ ok: true, message: r.message });
};
