/**
 * 운영 콘솔 크리에이터(0135 · 0136 · 0137) — 목록 · 상세 · 홈/메뉴 숫자 · 개인정보 원문(열람 기록) · 사업자 정보 확인 완료 · 다시 입력 요청 · 정지 · 복구. service role 로 부른다 —
 * **부르기 전에 호출자가 requireOperator · apiOperator 로 운영자를 확인한다**(RPC 는 service_role 만).
 * 응답 판정 값은 그대로 넘기고, 화면 모양은 `$lib/creator-view`(순수)가 만든다.
 * 지급대행 키가 테스트 키인지(p_toss_test)는 서버 환경값으로만 정한다 — 버튼 판정과 확인 RPC 허용이 같은 값을 받는다(0136 · 토스 인증 대기 확인은 시범운영만).
 */
import './env';
import { admin } from '@sellery/myr-core/server/admin';
import { adminCheckSettleInfo } from '@sellery/myr-core/server/settle-info';
import { tossPayoutsTestMode } from '@sellery/myr-core/server/toss-payouts';
import { approveSettleInfo } from '@sellery/myr-core/server/toss-sellers';
import { creatorCountsFromJson, type AdminCreatorCounts, type AdminCreatorDetail, type AdminCreatorList, type CreatorTab, type RevealKind } from '$lib/creator-view';

const isId = (id: unknown): id is string => typeof id === 'string' && /^[0-9a-f-]{36}$/i.test(id);

export async function listCreators(tab: CreatorTab): Promise<AdminCreatorList> {
	const { data, error } = await admin().rpc('myr_app_admin_creators', { p_tab: tab, p_toss_test: tossPayoutsTestMode() });
	if (error) throw new Error(`admin creators failed: ${error.message}`);
	const r = data as { ok: boolean; code?: string } & Partial<AdminCreatorList>;
	if (!r?.ok) throw new Error(`admin creators rejected: ${r?.code}`);
	return { tabs: r.tabs as AdminCreatorList['tabs'], rows: r.rows ?? [] };
}

/** 상세 — 없는 · MYR 크리에이터가 아닌 셀러면 null */
export async function getCreator(id: string): Promise<AdminCreatorDetail | null> {
	if (!isId(id)) return null;
	const { data, error } = await admin().rpc('myr_app_admin_creator', { p_id: id, p_toss_test: tossPayoutsTestMode() });
	if (error) throw new Error(`admin creator failed: ${error.message}`);
	const r = data as { ok: boolean } & Partial<AdminCreatorDetail>;
	if (!r?.ok || !r.row || !r.settle) return null;
	return { row: r.row, settle: r.settle, phone: r.phone ?? null, products: r.products ?? [], log: r.log ?? [], stop: r.stop ?? null };
}

/** 원문 한 칸 — 운영자 [보기] 때만 · 서버가 열람 기록(0132 myr_admin_actions view_*)을 남긴다 · adminId = 세션 운영자 */
export async function revealCreator(id: string, kind: RevealKind, adminId: string): Promise<{ ok: true; value: string | null } | { ok: false; code: string }> {
	if (!isId(id)) return { ok: false, code: 'NOT_FOUND' };
	const { data, error } = await admin().rpc('myr_app_admin_creator_reveal', { p_id: id, p_kind: kind, p_admin: adminId });
	if (error) {
		console.error('[creators] reveal failed:', error.message);
		return { ok: false, code: 'DB_ERROR' };
	}
	const r = data as { ok: boolean; code?: string; value?: string | null };
	return r?.ok ? { ok: true, value: r.value ?? null } : { ok: false, code: r?.code ?? 'DB_ERROR' };
}

export type SettleDecision = 'verify' | 'reject';
export type SettleCheckResult = { ok: true; status: string; toss: 'none' | 'synced' } | { ok: false; code: string; toss?: string };

/**
 * 사업자 · 정산 정보 확인 완료(verify) · 다시 입력 요청(reject) — 허용은 상세 버튼과 같은 서버 판정(0136 myr_admin_creator_can · 아니면 NOT_PENDING).
 *   verify = 공용 approveSettleInfo(승인 때 토스에 반영할 할 일이 있으면 토스에 한 번 반영 뒤 확인 · 실패하면 TOSS_FAILED) ·
 *   reject = 공용 adminCheckSettleInfo(사유 필수 · 300자). 둘 다 운영 처리 기록(0132 · settle_verify · settle_reject)을 서버가 남긴다.
 *   submittedAt = 화면에 띄운 제출 시각(그사이 크리에이터가 다시 냈으면 STALE) · adminId = 세션 운영자.
 */
export async function checkSettle(id: string, decision: SettleDecision, submittedAt: string, note: string | null, adminId: string): Promise<SettleCheckResult> {
	if (!isId(id)) return { ok: false, code: 'NOT_FOUND' };
	if (decision === 'verify') {
		const r = await approveSettleInfo(id, submittedAt, adminId);
		if (!r.ok && r.code === 'TOSS_FAILED') console.warn('[creators] settle verify toss failed:', id, r.toss?.code);
		return r.ok ? { ok: true, status: r.status, toss: r.toss } : { ok: false, code: r.code, toss: r.toss?.code };
	}
	const r = await adminCheckSettleInfo(id, 'reject', submittedAt, note, adminId);
	return r.ok ? { ok: true, status: r.status ?? 'rejected', toss: 'none' } : { ok: false, code: r.code ?? 'DB_ERROR' };
}

export type StopAction = 'stop' | 'restore';

/**
 * 정지 · 복구(0137 myr_app_admin_creator_stop) — 허용은 상세 버튼과 같은 서버 판정(myr_admin_creator_can · 아니면 WRONG_STATUS).
 *   정지는 사유 필수(300자 · 운영만 봄) · 복구는 사유 없음. 운영 처리 기록(0132 · stop · restore)은 서버가 남긴다 · adminId = 세션 운영자.
 *   효과(샵 노출 · 크리에이터 콘솔 정지 화면)는 sellers.active 하나가 정한다 — 여기서 따로 하지 않는다.
 */
export async function stopCreator(id: string, action: StopAction, note: string | null, adminId: string): Promise<{ ok: true; stopped: boolean } | { ok: false; code: string }> {
	if (!isId(id)) return { ok: false, code: 'NOT_FOUND' };
	const { data, error } = await admin().rpc('myr_app_admin_creator_stop', { p_id: id, p_action: action, p_note: action === 'stop' ? note : null, p_admin: adminId });
	if (error) {
		console.error('[creators] stop failed:', error.message);
		return { ok: false, code: 'DB_ERROR' };
	}
	const r = data as { ok: boolean; code?: string; stopped?: boolean };
	return r?.ok ? { ok: true, stopped: !!r.stopped } : { ok: false, code: r?.code ?? 'DB_ERROR' };
}

/** 홈 · 메뉴 숫자 — 실패해도 화면은 살린다(null · 로그만) */
export async function creatorCounts(): Promise<AdminCreatorCounts | null> {
	try {
		const { data, error } = await admin().rpc('myr_app_admin_creator_counts', {});
		if (error) throw new Error(error.message);
		return creatorCountsFromJson(data);
	} catch (e) {
		console.error('[creators] counts failed:', e instanceof Error ? e.message : e);
		return null;
	}
}
