import type { PageServerLoad } from './$types';
import { getLedger } from '$lib/server/ledgers';
import { requireOperator, requireServiceKey } from '$lib/server/operator';

/** 제조금액 원장 상세(§10-1) — 주소는 상품 id · 0146 myr_app_admin_ledger. 없는 상품이면 detail null · 원장이 없는 상품이면 화면이 "제조금액 원장이 없어요" */
export const load: PageServerLoad = async (event) => {
	await requireOperator(event);
	requireServiceKey();
	return { detail: await getLedger(event.params.id) };
};
