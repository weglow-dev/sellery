/**
 * 운영 콘솔 제조금액 원장 — 읽기(0146 목록 · 상세 · 홈/메뉴 숫자). 쓰기(제조금액 입력 · 차수 추가 · 정정)는 다음 단계.
 * service role 로 부른다 — **부르기 전에 호출자가 requireOperator · apiOperator 로 운영자를 확인한다**(RPC 는 service_role 만).
 * 응답 판정 값은 그대로 넘기고, 화면 모양은 `$lib/ledger-view`(순수)가 만든다.
 */
import './env';
import { admin } from '@sellery/myr-core/server/admin';
import { ledgerCountsFromJson, type AdminLedgerCounts, type AdminLedgerDetail, type AdminLedgerList, type LedgerTab } from '$lib/ledger-view';

const isId = (id: unknown) => typeof id === 'string' && /^[0-9a-f-]{36}$/i.test(id);

export async function listLedgers(tab: LedgerTab, q: string): Promise<AdminLedgerList> {
	const { data, error } = await admin().rpc('myr_app_admin_ledgers', { p_tab: tab, p_q: q || null });
	if (error) throw new Error(`admin ledgers failed: ${error.message}`);
	const r = data as { ok: boolean; code?: string; tabs: AdminLedgerList['tabs']; rows: AdminLedgerList['rows']; next: AdminLedgerList['next'] };
	if (!r?.ok) throw new Error(`admin ledgers rejected: ${r?.code}`);
	return { tabs: r.tabs, rows: r.rows ?? [], next: r.next ?? null };
}

/** 없는 · 삭제된 상품이면 null */
export async function getLedger(productId: string): Promise<AdminLedgerDetail | null> {
	if (!isId(productId)) return null;
	const { data, error } = await admin().rpc('myr_app_admin_ledger', { p_product_id: productId });
	if (error) throw new Error(`admin ledger failed: ${error.message}`);
	const r = data as { ok: boolean } & Partial<AdminLedgerDetail>;
	if (!r?.ok || !r.row) return null;
	return { row: r.row, batches: r.batches ?? [], offsets: r.offsets ?? [], deposit_pct: r.deposit_pct ?? 0, next: r.next ?? null };
}

/** 홈 · 메뉴 숫자 — 실패해도 화면은 살린다(null · 로그만) */
export async function ledgerCounts(): Promise<AdminLedgerCounts | null> {
	try {
		const { data, error } = await admin().rpc('myr_app_admin_ledger_counts', {});
		if (error) throw new Error(error.message);
		return ledgerCountsFromJson(data);
	} catch (e) {
		console.error('[ledgers] counts failed:', e instanceof Error ? e.message : e);
		return null;
	}
}
