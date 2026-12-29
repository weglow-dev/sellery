import type { PageServerLoad } from './$types';
import { isClaimTab, type ClaimTab } from '$lib/claim-view';
import { requireOperator, requireServiceKey } from '$lib/server/operator';
import { listClaims } from '$lib/server/claims';
import { csCounts } from '$lib/server/cs';

/** CS 관리 · 교환 · 환불 목록(§8-1) — 탭(?tab= · 기본 교환) · 검색(?q= · 서버에서 찾는다) · 탭 숫자 · 요약 · 줄(0143 myr_app_admin_claim_list).
 *  메뉴 · 하위 화면 배지 숫자도 같이 새로 읽는다(목록을 열 때마다 배지가 맞게) */
export const load: PageServerLoad = async (event) => {
	await requireOperator(event);
	requireServiceKey();
	const t = event.url.searchParams.get('tab');
	const tab: ClaimTab = isClaimTab(t) ? t : 'exchanges';
	const q = (event.url.searchParams.get('q') ?? '').trim().slice(0, 60);
	const [list, counts] = await Promise.all([listClaims(tab, q), csCounts()]);
	return { tab, q, list, counts };
};
