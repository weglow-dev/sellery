/**
 * 운영 콘솔 크리에이터(0135) — 목록 · 상세 · 홈/메뉴 숫자 · 개인정보 원문(열람 기록). service role 로 부른다 —
 * **부르기 전에 호출자가 requireOperator · apiOperator 로 운영자를 확인한다**(RPC 는 service_role 만).
 * 응답 판정 값은 그대로 넘기고, 화면 모양은 `$lib/creator-view`(순수)가 만든다.
 */
import './env';
import { admin } from '@sellery/myr-core/server/admin';
import { creatorCountsFromJson, type AdminCreatorCounts, type AdminCreatorDetail, type AdminCreatorList, type CreatorTab, type RevealKind } from '$lib/creator-view';

const isId = (id: unknown): id is string => typeof id === 'string' && /^[0-9a-f-]{36}$/i.test(id);

export async function listCreators(tab: CreatorTab): Promise<AdminCreatorList> {
	const { data, error } = await admin().rpc('myr_app_admin_creators', { p_tab: tab });
	if (error) throw new Error(`admin creators failed: ${error.message}`);
	const r = data as { ok: boolean; code?: string } & Partial<AdminCreatorList>;
	if (!r?.ok) throw new Error(`admin creators rejected: ${r?.code}`);
	return { tabs: r.tabs as AdminCreatorList['tabs'], rows: r.rows ?? [] };
}

/** 상세 — 없는 · MYR 크리에이터가 아닌 셀러면 null */
export async function getCreator(id: string): Promise<AdminCreatorDetail | null> {
	if (!isId(id)) return null;
	const { data, error } = await admin().rpc('myr_app_admin_creator', { p_id: id });
	if (error) throw new Error(`admin creator failed: ${error.message}`);
	const r = data as { ok: boolean } & Partial<AdminCreatorDetail>;
	if (!r?.ok || !r.row || !r.settle) return null;
	return { row: r.row, settle: r.settle, phone: r.phone ?? null, products: r.products ?? [], log: r.log ?? [] };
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
