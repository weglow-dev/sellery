import type { PageServerLoad } from './$types';
import { isInquiryTab, type InquiryTab } from '$lib/inquiry-view';
import { requireOperator, requireServiceKey } from '$lib/server/operator';
import { csCounts, listInquiries } from '$lib/server/cs';

/** CS 관리 · 고객 문의 목록(§7-1) — 탭(?tab= · 기본 문의) · 검색(?q= · 서버에서 찾는다) · 탭 숫자 · 요약 · 줄(0140 myr_app_admin_inquiries).
 *  메뉴 · 하위 화면 배지 숫자도 같이 새로 읽는다(목록을 열 때마다 배지가 맞게) */
export const load: PageServerLoad = async (event) => {
	await requireOperator(event);
	requireServiceKey();
	const t = event.url.searchParams.get('tab');
	const tab: InquiryTab = isInquiryTab(t) ? t : 'open';
	const q = (event.url.searchParams.get('q') ?? '').trim().slice(0, 60);
	const [list, counts] = await Promise.all([listInquiries(tab, q), csCounts()]);
	return { tab, q, list, counts };
};
