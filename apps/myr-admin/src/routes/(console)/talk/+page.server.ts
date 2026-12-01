import type { PageServerLoad } from './$types';
import { requireOperator, requireServiceKey } from '$lib/server/operator';
import { getTalk, listTalks, talkCounts } from '$lib/server/talk';
import type { TalkTab } from '$lib/talk-view';

/** 파트너팀 톡(§7-2 · 0125 · 0131) — 목록(탭) · 탭 숫자 · 고른 방 대화.
 *  ?cr= 로 고른 방만 운영 읽음 표시를 한다. 고른 방이 없으면(PC) 목록 첫 방을 읽음 표시 없이 연다(누르기 전까지 안 읽은 수가 남는다).
 *  ?tab= 이 없으면 답할 차례 — 다만 주소로 고른 방이 답할 차례가 아니면 전체(크리에이터 상세 [파트너팀 톡 열기]에서 들어온 경우). */
export const load: PageServerLoad = async (event) => {
	await requireOperator(event);
	requireServiceKey();
	const cr = event.url.searchParams.get('cr');
	const tabParam = event.url.searchParams.get('tab');
	const [picked, counts] = await Promise.all([cr ? getTalk(cr, true) : Promise.resolve(null), talkCounts()]);
	const tab: TalkTab = tabParam === 'all' || tabParam === 'wait' ? tabParam : picked && !picked.waiting ? 'all' : 'wait';
	const rows = await listTalks(tab === 'wait');
	const firstId = rows[0]?.seller_id ?? null;
	const conv = cr ? picked : firstId ? await getTalk(firstId, false) : null;
	return { tab, cr, rows, counts, conv };
};
