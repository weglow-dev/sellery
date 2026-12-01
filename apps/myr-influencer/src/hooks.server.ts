import type { Handle } from '@sveltejs/kit';
import { redirect } from '@sveltejs/kit';
import { sequence } from '@sveltejs/kit/hooks';
import { createServerClient } from '@supabase/ssr';
import { dev } from '$app/environment';
import { PUBLIC_SUPABASE_ANON_KEY, PUBLIC_SUPABASE_URL } from '$env/static/public';
import { SESSION_ONLY_COOKIE, isPublicPath, loginPath } from '$lib/console-auth';
import '$lib/server/env';

/* Supabase SSR 세션 — apps/myr-shop/src/hooks.server.ts 골격 복사.
   요청마다 createServerClient 1회 → locals.supabase · locals.safeGetSession(). cookieOptions 는 지정하지 않는다 — host-only(샵과 쿠키를 나누지 않는다 · 도메인이 다르다).
   PUBLIC_SUPABASE_URL · PUBLIC_SUPABASE_ANON_KEY 가 비어 있으면(키 없는 로컬 · CI 더미) Supabase 없이 통과 — 게이트는 세션 없음으로 본다.
   개발 서버(dev)에서는 — ① 세션 쿠키의 Secure 를 뺀다(SvelteKit 은 http://localhost 밖이면 Secure 를 붙여 IP 주소 · 휴대폰으로 열면 브라우저가 쿠키를 버린다 ·
   다른 쿠키와 같은 secure: !dev 규칙) ② 쿠키 이름을 앱마다 따로 둔다(쿠키는 포트를 구분하지 않아 localhost 의 샵 · 크리에이터 콘솔 · 운영 콘솔이 같은
   sb-<ref>-auth-token 을 덮어써 서로 로그아웃시킨다). 배포는 앱마다 도메인이 달라 기본 이름 · Secure 그대로다(2026-12-01). */
const supabase: Handle = async ({ event, resolve }) => {
	let authHeaders: Record<string, string> = {};
	event.locals.supabase =
		PUBLIC_SUPABASE_URL && PUBLIC_SUPABASE_ANON_KEY
			? createServerClient(PUBLIC_SUPABASE_URL, PUBLIC_SUPABASE_ANON_KEY, {
					cookieOptions: dev ? { name: 'sb-myr-influencer-auth-token' } : undefined,
					cookies: {
						getAll: () => event.cookies.getAll(),
						setAll: (cookiesToSet, headers) => {
							// "이 기기에서 로그인 유지" 를 껐으면(로그인 action 이 locals.sessionOnly · 이후 요청은 쿠키) 만료 시각을 빼서 브라우저를 닫으면 지워지는 쿠키로.
							// 로그아웃(값 비우기 · maxAge 0)은 그대로 둔다 — 지우는 쿠키까지 만료를 빼면 남는다.
							const sessionOnly = event.locals.sessionOnly ?? event.cookies.get(SESSION_ONLY_COOKIE) === '1';
							try {
								for (const { name, value, options } of cookiesToSet) {
									const opts = { ...options, path: '/', secure: !dev };
									if (sessionOnly && value && (opts.maxAge ?? 1) > 0) {
										delete opts.maxAge;
										delete opts.expires;
									}
									event.cookies.set(name, value, opts);
								}
							} catch (e) {
								// 응답이 나간 뒤의 쿠키 쓰기는 SvelteKit 이 throw 한다 — 갱신 콜백 안의 처리되지 않은 에러라 dev 서버(Node)가 통째로 죽는다.
								// 아래에서 resolve 전에 토큰 갱신을 끝내 두므로 정상 경로에선 오지 않는다. 와도 서버는 살리고 로그만(apps/myr-shop 과 같은 처리)
								console.warn('[hooks] 응답 뒤 세션 쿠키 쓰기 무시', e);
							}
							authHeaders = headers; // Cache-Control: private, no-store … — 쿠키를 쓴 응답을 CDN 이 캐시하지 않게
						}
					}
				})
			: null;
	// createServerClient 와 getUser() 사이에 다른 코드를 두지 않는다 — safeGetSession 이 그 자리.
	// 요청당 한 번만 Supabase Auth 에 묻는다(gate · 콘솔 게이트 · 페이지 load 가 같은 결과를 쓴다 — 2026-11-04).
	// getUser(Auth 서버 확인)를 유지한다 — getClaims(공개키로 서버 안 검증)는 왕복 1번을 아끼지만, 다른 기기에서 로그아웃 · 비밀번호 재설정한 세션이
	// 토큰 만료(기본 1시간)까지 통과한다. 함수가 서울(icn1)이라 Auth 왕복은 수 ms — 그 차이 때문에 로그아웃 즉시 반영을 포기하지 않는다(2026-11-05 대표 결정).
	let sessionOnce: ReturnType<App.Locals['safeGetSession']> | undefined;
	event.locals.safeGetSession = () =>
		(sessionOnce ??= (async () => {
			const sb = event.locals.supabase;
			if (!sb) return { session: null, user: null };
			const {
				data: { session }
			} = await sb.auth.getSession();
			if (!session) return { session: null, user: null };
			const {
				data: { user },
				error
			} = await sb.auth.getUser(); // JWT 검증 — 쿠키 값만 믿지 않는다
			if (error || !user) return { session: null, user: null };
			return { session, user };
		})());
	// 토큰 갱신(=새 쿠키 쓰기)을 응답 생성 전에 끝낸다. load 에서만 부르면 갱신이 응답보다 늦게 끝나는 경우가 있어 cookies.set 이 throw 하고(위)
	// 새 토큰이 브라우저에 안 가 다음 요청에서 이미 쓴 refresh token 으로 로그아웃된다. getSession 은 토큰이 살아 있으면 네트워크 없이 끝나고
	// 만료됐을 때만 갱신한다 — getUser(Auth 왕복)는 부르지 않으므로 요청 비용은 그대로다(apps/myr-shop 과 같은 처리)
	if (event.locals.supabase) await event.locals.supabase.auth.getSession().catch(() => undefined);
	const response = await resolve(event, {
		filterSerializedResponseHeaders: (name) => name === 'content-range' || name === 'x-supabase-api-version'
	});
	for (const [k, v] of Object.entries(authHeaders)) response.headers.set(k, v);
	return response;
};

/* 세션 게이트 — 공개 경로(로그인 · 비밀번호 재설정 요청 · 메일 링크 착지 · robots) 밖에서 세션이 없으면 로그인으로.
   보조 가드다 — "어느 크리에이터인지 · 정지됐는지" 는 콘솔 페이지 load 의 requireSeller 가 정한다(DB 조회는 거기서만). */
const gate: Handle = async ({ event, resolve }) => {
	if (!isPublicPath(event.url.pathname)) {
		const { user } = await event.locals.safeGetSession();
		if (!user) redirect(302, loginPath(event.url.pathname + event.url.search));
	}
	return resolve(event);
};

/* 상태를 바꾸는 요청과 세션이 실린 응답은 캐시하지 않는다 */
const noStore: Handle = async ({ event, resolve }) => {
	const response = await resolve(event);
	if (!response.headers.has('cache-control')) response.headers.set('cache-control', 'private, no-store');
	return response;
};

export const handle = sequence(supabase, gate, noStore);
