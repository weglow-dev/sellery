import { fail, redirect } from '@sveltejs/kit';
import type { Actions, PageServerLoad } from './$types';
import { NOT_OPERATOR, adminNext, authErrorMessage, parseLoginForm } from '$lib/admin-auth';
import { operatorCtxOf } from '$lib/server/operator';

/**
 * 운영 콘솔 로그인 — 이메일 + 비밀번호(docs/myr-admin-screens.md §2 · 시안 "MYR Admin" · "MYR Admin PC" 운영팀 로그인). 서버 form action 이 처리한다(JS 없이도 동작 · 비밀번호가 브라우저 Supabase 클라이언트를 거치지 않는다).
 * 가입 · 비밀번호 찾기는 없다 — 운영 계정은 `profiles.role` 수동 승격으로만 만든다(docs/deploy.md §5.6 · 로컬은 dev-admin.mjs).
 *   - 이미 운영자 세션이면 `next`(같은 오리진 경로만 · 기본 홈)로.
 *   - 운영자가 아닌 세션(foreign — 콘솔 게이트가 `?denied=1` 로 보낸다)은 여기서 끊고 "운영 계정이 아니에요"를 보여준다.
 *   - 로그인 성공 뒤 운영자가 아니면 바로 로그아웃하고 같은 문구 — 운영자가 아닌 세션 쿠키를 남기지 않는다.
 */
export const load: PageServerLoad = async (event) => {
	const next = adminNext(event.url.searchParams.get('next'));
	const ctx = await operatorCtxOf(event);
	if (ctx.state === 'ok') redirect(303, next);
	let denied = event.url.searchParams.get('denied') === '1';
	if (ctx.state === 'foreign') {
		await event.locals.supabase?.auth.signOut();
		denied = true;
	}
	return { next, notice: denied ? NOT_OPERATOR : null };
};

export const actions: Actions = {
	default: async (event) => {
		const { request, url, locals } = event;
		const fd = await request.formData();
		const next = adminNext(String(fd.get('next') ?? url.searchParams.get('next') ?? ''));
		const email = String(fd.get('email') ?? '').trim();
		const parsed = parseLoginForm(fd);
		if (!parsed.ok) return fail(400, { email, message: parsed.message });
		if (!locals.supabase) return fail(503, { email, message: '로그인 서버 설정이 아직 안 됐어요' });

		const { data, error } = await locals.supabase.auth.signInWithPassword(parsed.input);
		if (error || !data.user) {
			console.warn('[login] signInWithPassword:', error?.message);
			return fail(400, { email, message: authErrorMessage(error?.message) });
		}
		// 방금 만든 세션으로 운영자인지 본다(app_role 은 세션 클라이언트로 — 이 요청의 locals.supabase 에 새 토큰이 실려 있다)
		const { data: role, error: roleErr } = await locals.supabase.rpc('app_role');
		if (roleErr || role !== 'admin') {
			if (roleErr) console.error('[login] app_role:', roleErr.message);
			await locals.supabase.auth.signOut();
			return fail(roleErr ? 503 : 403, { email, message: roleErr ? '운영자 확인에 실패했어요. 잠시 후 다시 시도해주세요.' : NOT_OPERATOR });
		}
		redirect(303, next);
	}
};
