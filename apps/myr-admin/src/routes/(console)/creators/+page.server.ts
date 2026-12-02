import type { PageServerLoad } from './$types';
import { isCreatorTab, type CreatorTab } from '$lib/creator-view';
import { requireOperator, requireServiceKey } from '$lib/server/operator';
import { creatorCounts, listCreators } from '$lib/server/creators';

/** 크리에이터 목록(§5-2) — 탭(?tab= · 기본 전체) · 탭 숫자 · 줄(0135 myr_app_admin_creators · 대기 먼저 · 정렬은 서버). 홈 · 메뉴 숫자도 같이 새로 읽는다 */
export const load: PageServerLoad = async (event) => {
	await requireOperator(event);
	requireServiceKey();
	const t = event.url.searchParams.get('tab');
	const tab: CreatorTab = isCreatorTab(t) ? t : 'all';
	const [list, counts] = await Promise.all([listCreators(tab), creatorCounts()]);
	return { tab, list, counts };
};
