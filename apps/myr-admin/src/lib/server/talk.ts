/**
 * 운영 콘솔 파트너팀 톡(0125 · 0131) — 목록 · 대화(읽음 표시) · 답장 · 배지 숫자. service role 로 부른다 —
 * **부르기 전에 호출자가 requireOperator · apiOperator 로 운영자를 확인한다**(RPC 는 service_role 만).
 * 응답 판정 값은 그대로 넘기고, 화면 모양은 `$lib/talk-view`(순수)가 만든다.
 */
import './env';
import { admin } from '@sellery/myr-core/server/admin';
import { partnerMessageFromJson, type PartnerMessage } from '@sellery/myr-core/partner-talk';
import { talkCountsFromJson, talkFromJson, talkRowsFromJson, type AdminTalk, type AdminTalkCounts, type AdminTalkRow } from '$lib/talk-view';

const isId = (id: unknown): id is string => typeof id === 'string' && /^[0-9a-f-]{36}$/i.test(id);

/** 대화방 목록 — 답할 차례 먼저 · 최근 순(서버 정렬). waitingOnly = 답할 차례 탭 */
export async function listTalks(waitingOnly: boolean): Promise<AdminTalkRow[]> {
	const { data, error } = await admin().rpc('myr_app_admin_partner_threads', { p_waiting_only: waitingOnly });
	if (error) throw new Error(`admin partner threads failed: ${error.message}`);
	return talkRowsFromJson(data);
}

/** 대화 — markRead 면 운영 읽음 표시(방이 없으면 만든다). 없는 크리에이터 · 주소가 틀리면 null */
export async function getTalk(sellerId: string, markRead: boolean): Promise<AdminTalk | null> {
	if (!isId(sellerId)) return null;
	const { data, error } = await admin().rpc('myr_app_admin_partner_talk', { p_seller: sellerId, p_mark_read: markRead });
	if (error) throw new Error(`admin partner talk failed: ${error.message}`);
	return talkFromJson(data);
}

/** 답장 — 보낸 운영자는 세션 user id(요청 본문에서 받지 않는다). 거부 코드는 서버 그대로(NOT_FOUND · BAD_BODY + max) */
export async function replyTalk(sellerId: string, body: string, adminId: string): Promise<{ ok: true; message: PartnerMessage } | { ok: false; code: string; max?: number }> {
	if (!isId(sellerId)) return { ok: false, code: 'NOT_FOUND' };
	const { data, error } = await admin().rpc('myr_app_admin_partner_reply', { p_seller: sellerId, p_body: body, p_admin: adminId });
	if (error) {
		console.error('[talk] reply failed:', error.message);
		return { ok: false, code: 'DB_ERROR' };
	}
	const r = data as { ok?: boolean; code?: string; max?: number; message?: unknown } | null;
	const message = r?.ok ? partnerMessageFromJson(r.message) : null;
	return message ? { ok: true, message } : { ok: false, code: r?.code ?? 'DB_ERROR', max: r?.max };
}

/** 홈 · 메뉴 배지 · 탭 숫자 — 실패해도 화면은 살린다(null · 로그만) */
export async function talkCounts(): Promise<AdminTalkCounts | null> {
	try {
		const { data, error } = await admin().rpc('myr_app_admin_partner_counts', {});
		if (error) throw new Error(error.message);
		return talkCountsFromJson(data);
	} catch (e) {
		console.error('[talk] counts failed:', e instanceof Error ? e.message : e);
		return null;
	}
}
