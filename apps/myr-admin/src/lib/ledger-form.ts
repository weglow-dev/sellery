import { ledgerMessage } from './ledger-actions';
import type { AdminLedgerForm } from './ledger-view';

/** 제조금액 입력 창을 열 때 읽는 값(GET /api/ledgers/[id] · 0147) — 원장 목록 · 상품 관리의 [제조금액 입력] 이 같이 쓴다 */
export type LedgerFormLoaded = { product: string; creator: string; can: { add: boolean; fix: boolean }; form: AdminLedgerForm };
export async function loadLedgerForm(productId: string): Promise<{ ok: true; value: LedgerFormLoaded } | { ok: false; msg: string }> {
	const res = await fetch(`/api/ledgers/${productId}`).catch(() => null);
	if (!res) return { ok: false, msg: '네트워크 오류예요 · 잠시 후 다시 시도해 주세요' };
	const r = (await res.json().catch(() => null)) as ({ ok?: boolean; code?: string; message?: string } & Partial<LedgerFormLoaded>) | null;
	if (!res.ok || !r?.ok || !r.form || !r.can) return { ok: false, msg: r?.message ?? ledgerMessage(r?.code) };
	// 버튼은 서버 can 대로 — 그사이 상품 상태가 바뀌었으면 창을 열지 않는다
	if (!r.can.add) return { ok: false, msg: ledgerMessage('WRONG_STATUS') };
	return { ok: true, value: { product: r.product ?? '', creator: r.creator ?? '', can: r.can, form: r.form } };
}
