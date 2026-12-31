/**
 * 운영 콘솔 제조금액 원장 — 읽기(0146 목록 · 상세 · 홈/메뉴 숫자) · 쓰기(0147 제조금액 입력 · 차수 추가 · 정정 · 보류 확정).
 * service role 로 부른다 — **부르기 전에 호출자가 requireOperator · apiOperator 로 운영자를 확인한다**(RPC 는 service_role 만).
 * 응답 판정 값은 그대로 넘기고, 화면 모양은 `$lib/ledger-view`(순수)가 만든다.
 */
import './env';
import { admin } from '@sellery/myr-core/server/admin';
import type { LedgerAddDone, LedgerFixDone } from '$lib/ledger-actions';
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
	return { row: r.row, batches: r.batches ?? [], offsets: r.offsets ?? [], deposit_pct: r.deposit_pct ?? 0, next: r.next ?? null, can: r.can, form: r.form };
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

/** 쓰기 결과 — 거절은 서버 코드 그대로(min · max · shortfall 은 안내 문구용) */
export type LedgerWrite<T> = ({ ok: true } & T) | { ok: false; code: string; min?: number; max?: number; shortfall?: number };

/** [제조금액 입력] · [제조 차수 추가](0147) — 보증금은 바로 보관 중 · 보류된 정산이 있으면 같이 확정 · 처리 기록 mfg_add */
export async function addLedger(productId: string, amount: number, note: string, adminId: string): Promise<LedgerWrite<LedgerAddDone>> {
	if (!isId(productId)) return { ok: false, code: 'NOT_FOUND' };
	const { data, error } = await admin().rpc('myr_app_admin_ledger_add', { p_product_id: productId, p_amount: amount, p_note: note, p_admin: adminId });
	if (error) throw new Error(`admin ledger add failed: ${error.message}`);
	return data as LedgerWrite<LedgerAddDone>;
}

/** [정정](0147) — 금액을 바꾸면 잘못된 차수는 무효로 남기고 새 차수 · 메모만 바꾸면 그 차수의 메모만 · 처리 기록 mfg_fix · mfg_note */
export async function fixLedger(productId: string, seq: number, amount: number, note: string, adminId: string): Promise<LedgerWrite<LedgerFixDone>> {
	if (!isId(productId)) return { ok: false, code: 'NOT_FOUND' };
	const { data, error } = await admin().rpc('myr_app_admin_ledger_fix', { p_product_id: productId, p_seq: seq, p_amount: amount, p_note: note, p_admin: adminId });
	if (error) throw new Error(`admin ledger fix failed: ${error.message}`);
	return data as LedgerWrite<LedgerFixDone>;
}
