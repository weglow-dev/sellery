import type { PageServerLoad } from './$types';
import { DEFAULT_LEDGER_TAB, isLedgerTab, type LedgerTab } from '$lib/ledger-view';
import { listLedgers, ledgerCounts } from '$lib/server/ledgers';
import { requireOperator, requireServiceKey } from '$lib/server/operator';

/** 정산 · 제조금액 원장 목록(§10-1) — 탭(?tab= · 기본 상환 중) · 검색(?q= · 상품 · 크리에이터 — 서버에서 찾는다) · 탭 숫자 · 줄 · 다음 정산(0146 myr_app_admin_ledgers · 정렬은 서버).
 *  홈 · 메뉴 숫자도 같이 새로 읽는다(목록을 열 때마다 배지가 맞게) */
export const load: PageServerLoad = async (event) => {
	await requireOperator(event);
	requireServiceKey();
	const t = event.url.searchParams.get('tab');
	const tab: LedgerTab = isLedgerTab(t) ? t : DEFAULT_LEDGER_TAB;
	const q = (event.url.searchParams.get('q') ?? '').trim().slice(0, 60);
	const [list, counts] = await Promise.all([listLedgers(tab, q), ledgerCounts()]);
	return { tab, q, list, counts };
};
