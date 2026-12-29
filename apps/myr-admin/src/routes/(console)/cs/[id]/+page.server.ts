import type { PageServerLoad } from './$types';
import { requireOperator, requireServiceKey } from '$lib/server/operator';
import { getClaim } from '$lib/server/claims';

/** 교환 · 환불 요청 상세(§8-2) — 줄 · 요청 · 사진 서명 URL · 예상 환불 금액 · 메시지 한도 · 운영 기록(0143 myr_app_admin_claim). 없으면 detail null */
export const load: PageServerLoad = async (event) => {
	await requireOperator(event);
	requireServiceKey();
	return { detail: await getClaim(event.params.id ?? '') };
};
