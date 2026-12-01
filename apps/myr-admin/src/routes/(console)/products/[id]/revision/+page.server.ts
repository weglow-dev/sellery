import type { PageServerLoad } from './$types';
import { requireOperator, requireServiceKey } from '$lib/server/operator';
import { getProduct } from '$lib/server/products';

/** 수정 심사(§4-3) — 상세와 같은 0129 myr_app_admin_product(열린 수정본 fields) · 수정 심사 줄이 아니면 화면이 "열려 있는 수정본이 없어요" */
export const load: PageServerLoad = async (event) => {
	await requireOperator(event);
	requireServiceKey();
	return { detail: await getProduct(event.params.id) };
};
