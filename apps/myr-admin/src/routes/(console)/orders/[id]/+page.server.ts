import type { PageServerLoad } from './$types';
import { requireOperator, requireServiceKey } from '$lib/server/operator';
import { getOrder } from '$lib/server/orders';

/** 주문 상세(§6-2) — 주소는 주문번호(/orders/MYR1534 · 대소문자 무시) · 0133 myr_app_admin_order. 없는 주문이면 detail null("주문을 찾을 수 없어요") */
export const load: PageServerLoad = async (event) => {
	await requireOperator(event);
	requireServiceKey();
	return { detail: await getOrder(event.params.id) };
};
