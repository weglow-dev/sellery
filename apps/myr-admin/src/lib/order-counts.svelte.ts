/** 주문 숫자(홈 처리할 일 · 메뉴 배지) — 서버 값(0133 myr_app_admin_order_counts)을 담아 둔다.
 *  콘솔 레이아웃(첫 진입)과 주문 목록(열 때)이 넣는다. 못 읽으면 null → 0 으로 보인다(배지가 화면을 막지 않게).
 *  이벗 발주 실패는 서버 기록이 아직 없다(작업 순서 14 · 이벗 연동 뒤) — 0. */
import type { AdminOrderCounts } from './order-view';

class OrderCounts {
	real = $state<AdminOrderCounts | null>(null);
	get counts() {
		return { ebutFail: 0, noDelivered: this.real?.overdue ?? 0 };
	}
}

export const orderCounts = new OrderCounts();
