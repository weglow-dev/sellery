import { redirect } from '@sveltejs/kit';

/** 옛 주소 /tax(?tab= · ?id=) — 세금계산서는 지급 안 하위 화면으로 옮겼다(2026-12-01 시안) · 옛 서랍 ?id= 는 상세로 */
export const load = ({ url }) => {
	const id = url.searchParams.get('id');
	if (id) redirect(307, `/payouts/tax/${encodeURIComponent(id)}`);
	redirect(307, `/payouts/tax${url.search}`);
};
