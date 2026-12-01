import type { PageServerLoad } from './$types';
import { requireOperator, requireServiceKey } from '$lib/server/operator';
import { getProduct } from '$lib/server/products';

/** 상품 상세(§4-2 신규 심사 · §4-4 상품 관리) — 0129 myr_app_admin_product. 없는 · 삭제된 상품이면 detail null("상품을 찾을 수 없어요") */
export const load: PageServerLoad = async (event) => {
	await requireOperator(event);
	requireServiceKey();
	return { detail: await getProduct(event.params.id) };
};
