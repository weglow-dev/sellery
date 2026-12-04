/**
 * 운영 콘솔 고객 문의(0140) — 목록 · 상세 · 숫자 · 대행 답변. service role 로 부른다 —
 * **부르기 전에 호출자가 requireOperator · apiOperator 로 운영자를 확인한다**(RPC 는 service_role 만).
 * 응답 판정 값은 그대로 넘기고, 화면 모양은 `$lib/inquiry-view`(순수)가 만든다.
 * 대행 답변은 크리에이터 답변과 같은 공용 함수 줄기(`@sellery/myr-core/server/cs` answerAdminCs — 같은 RPC · 같은 고객 메일).
 */
import './env';
import { admin } from '@sellery/myr-core/server/admin';
import { CS_CODE_RE } from '@sellery/myr-core/cs-rules';
import { answerAdminCs } from '@sellery/myr-core/server/cs';
import { csCountsFromJson, type AdminCsCounts, type AdminInquiryDetail, type AdminInquiryList, type InquiryTab } from '$lib/inquiry-view';

export { answerAdminCs };

export async function listInquiries(tab: InquiryTab, q: string): Promise<AdminInquiryList> {
	const { data, error } = await admin().rpc('myr_app_admin_inquiries', { p_tab: tab, p_q: q || null });
	if (error) throw new Error(`admin inquiries failed: ${error.message}`);
	const r = data as { ok: boolean; code?: string } & Partial<AdminInquiryList>;
	if (!r?.ok) throw new Error(`admin inquiries rejected: ${r?.code}`);
	return { tabs: r.tabs as AdminInquiryList['tabs'], late: r.late ?? 0, answer_hours: r.answer_hours ?? 0, rows: r.rows ?? [] };
}

const isCode = (c: unknown): c is string => typeof c === 'string' && CS_CODE_RE.test(c.trim());

/** 상세 — 없으면 null */
export async function getInquiry(code: string): Promise<AdminInquiryDetail | null> {
	if (!isCode(code)) return null;
	const { data, error } = await admin().rpc('myr_app_admin_inquiry', { p_code: code });
	if (error) throw new Error(`admin inquiry failed: ${error.message}`);
	const r = data as { ok: boolean } & Partial<AdminInquiryDetail>;
	if (!r?.ok || !r.row) return null;
	return { row: r.row, can_answer: r.can_answer === true, body_max: r.body_max ?? 0, order_code: r.order_code ?? null, messages: r.messages ?? [] };
}

/** 메뉴 · 하위 화면 배지 — 실패해도 화면은 살린다(null · 로그만) */
export async function csCounts(): Promise<AdminCsCounts | null> {
	try {
		const { data, error } = await admin().rpc('myr_app_admin_cs_counts', {});
		if (error) throw new Error(error.message);
		return csCountsFromJson(data);
	} catch (e) {
		console.error('[cs] counts failed:', e instanceof Error ? e.message : e);
		return null;
	}
}
