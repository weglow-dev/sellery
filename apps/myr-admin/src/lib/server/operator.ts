/**
 * 운영 콘솔 게이트 — 셀러리 `apps/admin/src/lib/server/admin.ts`(requireAdmin) 의 MYR 판(복사 · 셀러리 패키지는 import 하지 않는다 · 결정 11).
 *
 * 운영자 판정은 `profiles.role='admin'` 하나(docs/myr.md 결정 9 — 셀러리와 같은 Supabase · 같은 관리자 계정 체계).
 * 그 값은 `app_role()`(0001 · security definer · authenticated 에만 execute)이 읽는다 — **세션 쿠키가 실린 SSR 클라이언트로** 부른다(service role 이 아니다).
 * 상태는 셋 — anon(세션 없음) · foreign(로그인했지만 admin 아님) · ok. `role='admin'` 을 넣는 코드 경로는 없다(수동 승격 · docs/deploy.md §5.6).
 *
 * 게이트는 **데이터를 주는 모든 page load · form action · API 가 직접 부른다**(hooks 는 세션 유무만 보는 보조 가드):
 *   const op = await requireOperator(event);   // ok 가 아니면 로그인으로 redirect(throw)
 *   op.actor                                    // RPC 의 p_actor · p_admin — 'admin:<user id>'(docs/myr-admin-plan.md §0 · 백엔드 원칙 6)
 * 요청당 한 번만 판정한다(`locals.operatorCtx`).
 */
import { error, redirect, type RequestEvent } from '@sveltejs/kit';
import { hasAdmin } from '@sellery/myr-core/server/admin';
import { gateLocation, type Operator, type OperatorContext } from '$lib/admin-auth';
import './env';

export type { Operator, OperatorContext };

async function resolveContext(event: RequestEvent): Promise<OperatorContext> {
	const { user } = await event.locals.safeGetSession();
	if (!user || !event.locals.supabase) return { state: 'anon' };
	const { data, error: err } = await event.locals.supabase.rpc('app_role');
	if (err) {
		// 판정 실패를 "운영 계정 아님"으로 숨기지 않는다 — 원인이 보이는 503
		console.error('[operator] app_role:', err.message);
		error(503, { message: '운영자 확인에 실패했어요. 잠시 후 다시 시도해주세요.' });
	}
	if (data !== 'admin') return { state: 'foreign', user };
	return { state: 'ok', operator: { userId: user.id, email: user.email ?? null, actor: `admin:${user.id}` } };
}

export function operatorCtxOf(event: RequestEvent): Promise<OperatorContext> {
	event.locals.operatorCtx ??= resolveContext(event);
	return event.locals.operatorCtx;
}

/** from = 로그인 뒤 돌아올 경로(기본 지금 주소). 콘솔 레이아웃은 `event.untrack` 으로 읽어 넘긴다 — 주소를 읽으면 화면을 옮길 때마다 레이아웃 load 가 서버에서 다시 돈다 */
export async function requireOperator(event: RequestEvent, from?: string): Promise<Operator> {
	const ctx = await operatorCtxOf(event);
	if (ctx.state === 'ok') return ctx.operator;
	redirect(303, gateLocation(ctx.state, from ?? event.url.pathname + event.url.search) ?? '/login');
}

/** API 라우트용 게이트 — 페이지처럼 redirect 하지 않고 JSON 401 · 403 을 돌려준다(fetch 가 로그인 HTML 을 받지 않게) */
export async function apiOperator(event: RequestEvent): Promise<Operator | Response> {
	const ctx = await operatorCtxOf(event);
	if (ctx.state === 'ok') return ctx.operator;
	const anon = ctx.state === 'anon';
	return new Response(JSON.stringify({ ok: false, code: anon ? 'UNAUTHORIZED' : 'NOT_OPERATOR' }), { status: anon ? 401 : 403, headers: { 'content-type': 'application/json' } });
}

/** 서버 데이터 화면 — service role 키가 없으면(Vercel 환경변수 누락) 원인이 보이는 503(크리에이터 콘솔 requireSeller 와 같은 안내) */
export function requireServiceKey(): void {
	if (hasAdmin()) return;
	console.error('[operator] SUPABASE_SERVICE_ROLE_KEY 없음 — docs/deploy.md 운영 콘솔 절');
	error(503, { message: '콘솔 서버 설정이 아직 끝나지 않았어요. 잠시 후 다시 시도해주세요.' });
}
