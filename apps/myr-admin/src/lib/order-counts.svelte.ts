/** 주문 숫자(홈 처리할 일 · 메뉴 배지) — 서버 값(0133 myr_app_admin_order_counts)을 담아 둔다.
 *  콘솔 레이아웃(첫 진입)과 주문 목록(열 때)이 넣는다. 못 읽으면 null → 0 으로 보인다(배지가 화면을 막지 않게).
 *  이벗 발주 실패 = 발주 · 송장 수집 실패 주문 수(0138 myr_order_ebut_fail · 홈 칩 이름은 시안대로 "이벗 발주 실패"). */
import type { AdminOrderCounts } from './order-view';

class OrderCounts {
	real = $state<AdminOrderCounts | null>(null);
	get counts() {
		return { ebutFail: this.real?.ebutFail ?? 0, noDelivered: this.real?.overdue ?? 0 };
	}
}

export const orderCounts = new OrderCounts();
