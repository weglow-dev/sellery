/**
 * 크리에이터 사업자 · 정산 정보(서버 전용 · 0085) — 계정 · 운영자 id 는 호출자가 서버 세션에서 정해 넘긴다(결정 3).
 * 크리에이터에게는 가린 값만(사업자번호 ***-**-12345 · 계좌 뒤 4자리). 운영 원문은 운영 콘솔 [보기] 한 칸씩 + 열람 기록(0135 · 원문 목록 RPC 는 0136 에서 지웠다).
 */
import { settleInfoFromJson, type SettleInfo, type SettleSaveBody } from '../settle-info';
import { admin } from './admin.server';
import { tossPayoutsTestMode } from './toss-payouts.server';

export type { SettleInfo } from '../settle-info';

export async function getSettleInfoOfUser(userId: string): Promise<SettleInfo | null> {
	const { data, error } = await admin().rpc('myr_app_seller_settle_info_of_user', { p_user: userId });
	if (error) throw new Error(`myr_app_seller_settle_info_of_user failed: ${error.message}`);
	return settleInfoFromJson(data);
}

/** tossAction — 저장 뒤 토스 셀러에 할 일(서버 0121 판정): register (다시) 등록 → 새로 본인인증 · update 셀러 수정 → 인증 유지 · null 할 일 없음 */
export type TossSellerAction = 'register' | 'update' | null;
export type SettleSaveResult = { ok: true; recheck: boolean; tossAction: TossSellerAction; info: SettleInfo } | { ok: false; code: string };
export async function saveSettleInfoOfUser(userId: string, b: SettleSaveBody): Promise<SettleSaveResult> {
	const { data, error } = await admin().rpc('myr_app_seller_settle_info_save', {
		p_user: userId,
		p_company: b.company,
		p_ceo: b.ceo,
		p_biz_no: b.bizNo,
		p_bank: b.bank,
		p_account: b.account,
		p_holder: b.holder,
		p_ceo_phone: b.ceoPhone,
		p_toss_agreed: b.tossAgreed
	});
	if (error) {
		console.error('[settle-info] save failed:', error.message);
		return { ok: false, code: 'DB_ERROR' };
	}
	const r = data as { ok?: boolean; code?: string; recheck?: boolean; toss_action?: unknown; info?: unknown } | null;
	const info = settleInfoFromJson(r?.info);
	if (!r?.ok || !info) return { ok: false, code: typeof r?.code === 'string' ? r.code : 'DB_ERROR' };
	return { ok: true, recheck: r.recheck === true, tossAction: r.toss_action === 'register' || r.toss_action === 'update' ? r.toss_action : null, info };
}
/* ---------------- 운영(운영 콘솔 크리에이터 상세 · 0136) ---------------- */
/** 운영 확인 · 다시 입력 요청 — submittedAt = 운영이 본 상세의 제출 시각(그사이 다시 저장됐으면 STALE) · 운영 콘솔은 다시 입력 요청에 쓴다(확인 완료는 토스 반영을 거치는 approveSettleInfo) */
export async function adminCheckSettleInfo(sellerId: string, decision: 'verify' | 'reject', submittedAt: string, note: string | null, adminId: string | null, tossTest: boolean = tossPayoutsTestMode()): Promise<{ ok: boolean; code?: string; status?: string }> {
	const { data, error } = await admin().rpc('myr_app_admin_settle_info_check', { p_seller: sellerId, p_decision: decision, p_submitted_at: submittedAt, p_note: note, p_admin: adminId, p_toss_test: tossTest });
	if (error) return { ok: false, code: 'DB_ERROR' };
	return data as { ok: boolean; code?: string; status?: string };
}
