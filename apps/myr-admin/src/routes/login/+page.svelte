<script lang="ts">
	import { untrack } from 'svelte';
	import { enhance } from '$app/forms';
	import { LOGIN_EMPTY, loginEmpty } from '$lib/admin-auth';

	/** 운영팀 로그인 — 시안 "MYR Admin"(모바일) · "MYR Admin PC" 의 로그인 화면 그대로.
	 *  모바일: 카드 없이 세로 가운데(폭 430px 셸 · 좌우 24px) · PC(lg~): 화면 가운데 420px 카드.
	 *  칸 이름 없이 자리표시자만 · 오류는 버튼 위 한 줄(빈 칸 → "이메일과 비밀번호를 적어 주세요" · 운영자가 아님 → "운영 계정이 아니에요" · 자격 오류) · 입력하면 오류가 사라진다.
	 *  Enter 로도 보낸다(폼 제출). JS 가 없어도 서버 action 으로 동작한다. */
	let { data, form } = $props();

	let email = $state(untrack(() => form?.email ?? ''));
	let password = $state('');
	let err = $state(untrack(() => form?.message ?? data.notice ?? ''));
	let busy = $state(false);

	const FIELD =
		'h-[52px] w-full min-w-0 rounded-[14px] border-[1.5px] border-white/10 bg-white/4 px-4 text-[16px] text-fg outline-none transition-colors placeholder:text-white/34 focus:border-accent focus:bg-accent/6 lg:text-[15px]';
</script>

<svelte:head>
	<title>로그인 — MYR Admin</title>
</svelte:head>

<main class="mx-auto flex min-h-dvh w-full max-w-[430px] animate-[fade-in_0.3s_both] flex-col justify-center px-6 lg:max-w-none lg:items-center lg:px-0">
	<div class="w-full lg:w-[420px] lg:rounded-[24px] lg:border lg:border-white/8 lg:bg-white/3 lg:px-9 lg:pt-10 lg:pb-[34px]">
		<div class="flex items-center gap-2.5">
			<img src="/myr-logo.svg" alt="MYR" class="block h-7 w-auto lg:h-[30px]" />
			<span class="rounded-md bg-accent/14 px-2 py-1 text-[11px] font-extrabold tracking-[0.06em] text-accent">ADMIN</span>
		</div>
		<h1 class="mt-[26px] text-[28px] font-extrabold tracking-[-0.03em] lg:mt-7">운영팀 로그인</h1>
		<p class="mt-2 text-[15px] text-white/55">운영 계정으로만 들어올 수 있어요</p>

		<form
			method="POST"
			novalidate
			class="mt-[26px] flex flex-col gap-3 lg:mt-7"
			use:enhance={({ cancel }) => {
				if (loginEmpty(email, password)) {
					err = LOGIN_EMPTY;
					return cancel();
				}
				busy = true;
				return async ({ result, update }) => {
					if (result.type === 'failure') err = String(result.data?.message ?? '');
					await update({ reset: false });
					busy = false;
				};
			}}
		>
			<input type="hidden" name="next" value={data.next} />
			<input name="email" type="email" autocomplete="username" aria-label="이메일" placeholder="이메일" bind:value={email} oninput={() => (err = '')} class={FIELD} />
			<input name="password" type="password" autocomplete="current-password" aria-label="비밀번호" placeholder="비밀번호" bind:value={password} oninput={() => (err = '')} class={FIELD} />
			{#if err}<p role="alert" class="text-[14px] font-semibold text-danger-fg">{err}</p>{/if}
			<button type="submit" disabled={busy} class="mt-2 h-14 rounded-2xl bg-accent text-[16px] font-extrabold text-bg transition-colors hover:bg-[#ff8d58] disabled:cursor-wait disabled:opacity-60">로그인</button>
		</form>
	</div>
</main>
