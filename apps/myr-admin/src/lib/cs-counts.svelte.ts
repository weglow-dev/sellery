/** CS 숫자(메뉴 배지 · 고객 문의 하위 화면 배지 · 요약) — 서버 값(0140 myr_app_admin_cs_counts)을 담아 둔다.
 *  콘솔 레이아웃(첫 진입)과 고객 문의 목록(열 때)이 넣는다. 못 읽으면 null → 0. 교환 · 환불 처리 숫자(환불 실패 · 회수)는 교환 · 환불 운영 단계 전까지 목. */
import type { AdminCsCounts } from './inquiry-view';

class CsCounts {
	real = $state<AdminCsCounts | null>(null);
	get counts() {
		return { inquiryWaiting: this.real?.inquiryWaiting ?? 0, claimWaiting: this.real?.claimWaiting ?? 0, late: this.real?.late ?? 0 };
	}
}

export const csCounts = new CsCounts();
