import type { LayoutServerLoad } from './$types';
import { requireOperator } from '$lib/server/operator';

/** 콘솔 셸 게이트 — 운영자(profiles.role='admin')가 아니면 로그인으로(anon) · 로그인 화면이 세션을 끊고 "운영 계정이 아니에요"(foreign).
 *  **주소를 추적하지 않는다**(`event.untrack`) — 이 load 는 첫 진입 · 새로고침에만 돌고, 화면 이동은 서버 요청 없이 넘어간다.
 *  지금 화면은 목 데이터라 이것으로 충분하다. 서버 데이터를 주는 page load · form action · API 는 각자 requireOperator(apiOperator)를 직접 부른다
 *  (요청당 판정은 한 번 · locals 메모 · 셀러리 관리자 콘솔 결정 6 과 같은 규칙).
 *  운영 콘솔은 아이디 하나로 운영해 이름을 보여주지 않는다(내 계정 메뉴는 로그아웃만 · 2026-12-01) — 셸에는 아무것도 넘기지 않는다. */
export const load: LayoutServerLoad = async (event) => {
	await requireOperator(event, event.untrack(() => event.url.pathname + event.url.search));
	return {};
};
