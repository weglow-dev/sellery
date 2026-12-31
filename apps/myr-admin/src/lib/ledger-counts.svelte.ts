/** 제조금액 원장 숫자(홈 칩 "제조금액 미입력" · 정산 메뉴 배지) — 서버 값(0146 myr_app_admin_ledger_counts)을 담아 둔다.
 *  콘솔 레이아웃(첫 진입)과 원장 목록(열 때)이 넣는다. 못 읽으면 null → 0 으로 보인다(배지가 화면을 막지 않게). */
import type { AdminLedgerCounts } from './ledger-view';

class LedgerCounts {
	real = $state<AdminLedgerCounts | null>(null);
	get counts() {
		return { noMfg: this.real?.none ?? 0 };
	}
}

export const ledgerCounts = new LedgerCounts();
