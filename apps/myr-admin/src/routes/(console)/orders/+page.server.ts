import type { PageServerLoad } from './$types';
import { DEFAULT_ORDER_TAB, isOrderTab, type OrderTab } from '$lib/order-view';
import { requireOperator, requireServiceKey } from '$lib/server/operator';
import { listOrders, orderCounts } from '$lib/server/orders';

/** 주문 목록(§6-1) — 탭(?tab= · 기본 결제 완료) · 검색(?q= · 주문번호 · 주문자 · 상품 · 크리에이터 — 서버에서 찾는다) · 탭 숫자 · 줄(0133 myr_app_admin_orders · 정렬은 서버).
 *  홈 · 메뉴 숫자도 같이 새로 읽는다(목록을 열 때마다 배지가 맞게) */
export const load: PageServerLoad = async (event) => {
	await requireOperator(event);
	requireServiceKey();
	const t = event.url.searchParams.get('tab');
	const tab: OrderTab = isOrderTab(t) ? t : DEFAULT_ORDER_TAB;
	const q = (event.url.searchParams.get('q') ?? '').trim().slice(0, 60);
	const [list, counts] = await Promise.all([listOrders(tab, q), orderCounts()]);
	return { tab, q, list, counts };
};
