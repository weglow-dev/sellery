import { json } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import { INVITER, issueMessage, parseIssueInput } from '@sellery/myr-core/invite-rules';
import { hasAdmin } from '@sellery/myr-core/server/admin';
import type { InviteSent } from '$lib/invite-copy';
import { influencerConsoleUrl } from '$lib/server/env';
import { issueInvite } from '$lib/server/invite';
import { apiOperator } from '$lib/server/operator';

/**
 * POST /api/invites { email } — 운영 콘솔 [초대 보내기](docs/myr-admin-screens.md §5-1 · 0070 `myr_app_admin_invite_create`).
 *   - 운영자 세션만(apiOperator — 401 · 403 JSON). 초대한 사람(invited_by)은 요청 본문이 아니라 세션 운영자 이메일(백엔드 원칙 6).
 *   - 링크는 크리에이터 콘솔 주소로(`influencerConsoleUrl`) · 메일 보낸 사람은 "MYR 파트너팀"(INVITER) 고정.
 *   - 같은 이메일로 기다리는 초대가 있으면 서버가 새 링크로 다시 발급하고 이전 링크를 취소한다(reissued · 0070 · 크리에이터 콘솔 운영 API 와 같은 동작).
 *   - 메일이 안 나가도 링크는 돌려준다(운영자가 복사해 전달).
 * 응답 { ok:true, invite: InviteSent } | { ok:false, code, message } — 거절 문구는 `issueMessage`(공용 규칙) 그대로.
 */
export const POST: RequestHandler = async (event) => {
	const op = await apiOperator(event);
	if (op instanceof Response) return op;
	if (!hasAdmin()) return json({ ok: false, code: 'NO_SERVICE_KEY', message: issueMessage('NO_SERVICE_KEY') }, { status: 503 });
	const parsed = parseIssueInput(await event.request.json().catch(() => null));
	if (!parsed.ok) return json({ ok: false, code: 'BAD_EMAIL', message: parsed.message }, { status: 400 });
	const r = await issueInvite({ email: parsed.email, invitedBy: op.email, consoleUrl: influencerConsoleUrl, inviter: INVITER });
	if (!r.ok) return json({ ok: false, code: r.code, message: issueMessage(r.code) }, { status: r.code === 'DB_ERROR' ? 500 : 409 });
	const { invite } = r;
	const body: InviteSent = { email: invite.email, link: invite.link, expiresAt: invite.expiresAt, reissued: invite.reissued, mailed: invite.mail.ok };
	return json({ ok: true, invite: body });
};
