import type { PageServerLoad } from './$types';
import type { ProductTab } from '$lib/product-view';
import { requireOperator, requireServiceKey } from '$lib/server/operator';
import { listProducts } from '$lib/server/products';

/** 상품 목록(§4-1) — 탭(?tab=review|live|ended) · 탭 숫자 · 줄(0129 myr_app_admin_products · 정렬은 서버) */
export const load: PageServerLoad = async (event) => {
	await requireOperator(event);
	requireServiceKey();
	const t = event.url.searchParams.get('tab');
	const tab: ProductTab = t === 'live' || t === 'ended' ? t : 'review';
	return { tab, list: await listProducts(tab) };
};
