/**
 * MYR 운영 콘솔 로그인 규칙 — 공개 경로 · 상태별 이동 · 로그인 폼 검증 · 오류 문구(docs/myr-admin-screens.md §2 · docs/myr-admin-plan.md §0).
 * `$env` · `$app` 을 import 하지 않는 순수 모듈 — `src/test/admin-auth.test.ts`. 게이트(hooks · requireOperator)와 로그인 화면이 같이 쓴다.
 * 크리에이터 콘솔 `apps/myr-influencer/src/lib/console-auth.ts` 의 운영 판(복사 — 앱끼리 import 하지 않는다).
 */
import type { User } from '@supabase/supabase-js';
import { safeNext } from '@sellery/myr-core/auth';

/** 로그인 없이 열리는 경로 — 로그인 · 로그아웃 · robots. 나머지는 전부 운영자 세션이 있어야 한다 */
const PUBLIC_EXACT = new Set(['/login', '/robots.txt']);
export function isPublicPath(pathname: string): boolean {
	return PUBLIC_EXACT.has(pathname) || pathname.startsWith('/auth/');
}

/** 콘솔 API(`/api/*`) — 세션이 없으면 로그인 화면으로 보내지 않고 401 JSON(fetch 가 로그인 HTML 을 받지 않게 · hooks) */
export const isApiPath = (pathname: string): boolean => pathname === '/api' || pathname.startsWith('/api/');

/** 로그인 뒤 돌아갈 곳 — 같은 오리진 경로만(오픈 리다이렉트 방지 · `/auth/` `/login` 은 루프라 제외). 비면 홈 */
export const adminNext = (next: string | null | undefined): string => safeNext(next);

/** 로그인 화면 주소 — 원래 가려던 곳을 `next` 로 싣는다(홈이면 생략) · denied = 운영 계정이 아닌 세션을 끊고 왔다 */
export function loginPath(from: string, denied = false): string {
	const next = adminNext(from);
	const qs = new URLSearchParams();
	if (next !== '/') qs.set('next', next);
	if (denied) qs.set('denied', '1');
	const s = qs.toString();
	return s ? `/login?${s}` : '/login';
}

/** 운영자 판정 결과 — anon(세션 없음) · foreign(로그인했지만 profiles.role 이 admin 이 아님) · ok */
export type OperatorState = 'anon' | 'foreign' | 'ok';

/** 운영자 — userId 를 RPC 의 p_reviewer · p_admin 에 넘긴다(요청 본문에서 받지 않는다 · 백엔드 원칙 6).
 *  기록에 남는 표시값 'admin:<user id>' 는 DB myr_admin_actor(0132) 하나가 만든다 — TS 에서 다시 만들지 않는다 */
export type Operator = { userId: string; email: string | null };
export type OperatorContext = { state: 'anon' } | { state: 'foreign'; user: User } | { state: 'ok'; operator: Operator };

/** 상태 → 이동할 곳. ok 면 null(그대로 진행). foreign 은 로그인 화면이 세션을 끊고 "운영 계정이 아니에요"를 보여준다 */
export function gateLocation(state: OperatorState, from: string): string | null {
	if (state === 'ok') return null;
	return loginPath(from, state === 'foreign');
}

/** 로그인 폼 — 시안 "MYR Admin" · "MYR Admin PC" 운영팀 로그인: 칸별 검사 없이 빈 칸만 막고, 오류는 버튼 위 한 줄.
 *  이메일 형식 · 비밀번호 길이는 따로 보지 않는다 — 틀리면 Supabase 가 자격 오류로 돌려준다(계정은 운영이 만든 하나뿐 · docs/deploy.md 운영 콘솔 절) */
export const LOGIN_EMPTY = '이메일과 비밀번호를 적어 주세요';

export type LoginInput = { email: string; password: string };
export type LoginParse = { ok: true; input: LoginInput } | { ok: false; message: string };

/** 화면(제출 전)과 서버 action 이 같은 판정을 쓴다 — 이메일은 앞뒤 공백을 빼고, 서버로 보낼 때 소문자로 */
export function loginEmpty(email: string, password: string): boolean {
	return !email.trim() || !password;
}

export function parseLoginForm(fd: { get(name: string): unknown }): LoginParse {
	const email = String(fd.get('email') ?? '')
		.trim()
		.toLowerCase();
	const password = String(fd.get('password') ?? '');
	if (loginEmpty(email, password)) return { ok: false, message: LOGIN_EMPTY };
	return { ok: true, input: { email, password } };
}

/** 로그인은 됐지만 운영 계정(profiles.role='admin')이 아닐 때 — 시안 §2 "운영 계정이 아니에요"만 */
export const NOT_OPERATOR = '운영 계정이 아니에요';

/**
 * Supabase Auth 오류 → 화면 문구. 계정이 있는지 없는지 드러내지 않도록 자격 증명 오류는 한 문구로 묶는다.
 * 원문 메시지는 로그에만 남긴다.
 */
export function authErrorMessage(raw: string | null | undefined): string {
	const m = (raw ?? '').toLowerCase();
	if (m.includes('invalid login credentials') || m.includes('invalid credentials')) return '이메일 또는 비밀번호가 맞지 않아요';
	if (m.includes('email not confirmed')) return '메일 인증이 끝나지 않은 계정이에요';
	if (m.includes('rate limit') || m.includes('too many')) return '시도가 너무 많아요 — 잠시 후 다시 해주세요';
	return '잠시 후 다시 시도해주세요';
}
