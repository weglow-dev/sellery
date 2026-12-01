import { describe, expect, it } from 'vitest';
import { LOGIN_EMPTY, NOT_OPERATOR, adminNext, isApiPath, authErrorMessage, gateLocation, isPublicPath, loginEmpty, loginPath, parseLoginForm } from '../lib/admin-auth';

const fd = (o: Record<string, string>) => ({ get: (k: string) => o[k] ?? null });

describe('공개 경로', () => {
	it('로그인 · /auth/* · robots 만 열린다', () => {
		expect(isPublicPath('/login')).toBe(true);
		expect(isPublicPath('/auth/signout')).toBe(true);
		expect(isPublicPath('/robots.txt')).toBe(true);
	});
	it('콘솔 화면은 막힌다', () => {
		for (const p of ['/', '/payouts', '/products/P1', '/login/x', '/loginx', '/talk']) expect(isPublicPath(p)).toBe(false);
	});
});

describe('API 경로', () => {
	it('/api 와 그 아래만 — 세션이 없으면 hooks 가 401 JSON', () => {
		expect(isApiPath('/api/invites')).toBe(true);
		expect(isApiPath('/api')).toBe(true);
		expect(isApiPath('/apis')).toBe(false);
		expect(isApiPath('/creators')).toBe(false);
	});
});

describe('next · 로그인 주소', () => {
	it('같은 오리진 경로만 통과 · 루프와 외부는 홈', () => {
		expect(adminNext('/payouts?tab=hold')).toBe('/payouts?tab=hold');
		expect(adminNext('//evil.com')).toBe('/');
		expect(adminNext('https://evil.com')).toBe('/');
		expect(adminNext('/login')).toBe('/');
		expect(adminNext(null)).toBe('/');
	});
	it('홈이면 next 생략 · 아니면 싣는다', () => {
		expect(loginPath('/')).toBe('/login');
		expect(loginPath('/payouts')).toBe('/login?next=%2Fpayouts');
	});
	it('운영 계정이 아니면 denied 를 붙인다', () => {
		expect(loginPath('/', true)).toBe('/login?denied=1');
		expect(loginPath('/cs', true)).toBe('/login?next=%2Fcs&denied=1');
	});
});

describe('게이트 이동', () => {
	it('ok 는 그대로 · anon 은 로그인 · foreign 은 denied', () => {
		expect(gateLocation('ok', '/payouts')).toBeNull();
		expect(gateLocation('anon', '/payouts')).toBe('/login?next=%2Fpayouts');
		expect(gateLocation('foreign', '/payouts')).toBe('/login?next=%2Fpayouts&denied=1');
	});
});

describe('로그인 폼', () => {
	it('빈 칸만 막는다 — 문구는 시안 그대로 한 줄', () => {
		expect(LOGIN_EMPTY).toBe('이메일과 비밀번호를 적어 주세요');
		expect(loginEmpty('', 'x')).toBe(true);
		expect(loginEmpty('   ', 'x')).toBe(true);
		expect(loginEmpty('a@b.co', '')).toBe(true);
		expect(loginEmpty('a@b.co', 'x')).toBe(false);
	});
	it('이메일은 다듬어 소문자로 · 형식 · 길이는 서버(Supabase)가 자격 오류로 판정', () => {
		expect(parseLoginForm(fd({ email: ' MyrAdmin@Weglow.biz ', password: 'abcdefgh' }))).toEqual({ ok: true, input: { email: 'myradmin@weglow.biz', password: 'abcdefgh' } });
		expect(parseLoginForm(fd({ email: 'not-an-email', password: 'x' }))).toEqual({ ok: true, input: { email: 'not-an-email', password: 'x' } });
		expect(parseLoginForm(fd({ email: '', password: '' }))).toEqual({ ok: false, message: LOGIN_EMPTY });
		expect(parseLoginForm(fd({ email: 'a@b.co' }))).toEqual({ ok: false, message: LOGIN_EMPTY });
	});
});

describe('오류 문구', () => {
	it('자격 증명 오류는 한 문구(계정 유무를 드러내지 않는다)', () => {
		expect(authErrorMessage('Invalid login credentials')).toBe('이메일 또는 비밀번호가 맞지 않아요');
		expect(authErrorMessage('Email rate limit exceeded')).toBe('시도가 너무 많아요 — 잠시 후 다시 해주세요');
		expect(authErrorMessage('boom')).toBe('잠시 후 다시 시도해주세요');
		expect(authErrorMessage(null)).toBe('잠시 후 다시 시도해주세요');
	});
	it('운영 계정이 아님 문구는 시안 그대로', () => {
		expect(NOT_OPERATOR).toBe('운영 계정이 아니에요');
	});
});
