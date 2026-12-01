/**
 * 운영 콘솔 [초대 보내기] 문구(§5-1) — 서버 발급 결과(만료 시각 · 다시 보냄 · 메일 결과)를 "초대를 보냈어요" 창 안내 한 줄로.
 * `$env` · `$app` 을 import 하지 않는 순수 모듈 — `src/test/invite-copy.test.ts`. 날짜는 서버 만료 시각을 그대로 표시만 한다(inviteValidity).
 */
import { inviteValidity } from '@sellery/myr-core/invite-rules';

export type InviteSent = { email: string; link: string; expiresAt: string; reissued: boolean; mailed: boolean };

export function inviteSentMessage(r: Pick<InviteSent, 'expiresAt' | 'reissued' | 'mailed'>, now: Date = new Date()): string {
	const { until } = inviteValidity(r.expiresAt, now);
	const parts = [until ? `링크는 ${until} 쓸 수 있어요` : '링크를 만들었어요'];
	parts.push(r.mailed ? '받는 사람 메일로도 보냈어요' : '메일은 보내지 못했어요 — 링크를 복사해 직접 전달해 주세요');
	if (r.reissued) parts.push('전에 보낸 링크는 이제 쓸 수 없어요');
	return parts.join(' · ');
}
