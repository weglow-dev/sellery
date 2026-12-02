import type { PageServerLoad } from './$types';
import { requireOperator, requireServiceKey } from '$lib/server/operator';
import { getCreator } from '$lib/server/creators';

/** 크리에이터 상세(§5-3) — 0135 myr_app_admin_creator. 없는 · MYR 크리에이터가 아닌 셀러면 detail null("크리에이터를 찾을 수 없어요") */
export const load: PageServerLoad = async (event) => {
	await requireOperator(event);
	requireServiceKey();
	return { detail: await getCreator(event.params.id) };
};
