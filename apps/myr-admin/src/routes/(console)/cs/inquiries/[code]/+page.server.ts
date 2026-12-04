import type { PageServerLoad } from './$types';
import { requireOperator, requireServiceKey } from '$lib/server/operator';
import { csCounts, getInquiry } from '$lib/server/cs';

/** 고객 문의 상세(§7-1) — 대화 · 문의 정보 · 답변할 수 있나(0140 myr_app_admin_inquiry) · 기한 시간(칩 글자)은 숫자 RPC 에서 */
export const load: PageServerLoad = async (event) => {
	await requireOperator(event);
	requireServiceKey();
	const [detail, counts] = await Promise.all([getInquiry(event.params.code), csCounts()]);
	return { detail, counts };
};
