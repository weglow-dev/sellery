import { redirect } from '@sveltejs/kit';

/** 옛 주소 /tax/<id> — 세금계산서 상세는 /payouts/tax/<id>(2026-12-01 시안) */
export const load = ({ params }) => {
	redirect(307, `/payouts/tax/${encodeURIComponent(params.id)}`);
};
