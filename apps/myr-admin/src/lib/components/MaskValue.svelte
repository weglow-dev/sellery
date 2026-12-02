<script lang="ts">
	import { app } from '$lib/state.svelte';

	/** 민감 정보 — 가린 값 + [보기] (§1-2). 보면 원문을 6초 보여 주고 "열람 기록이 남아요" 토스트 · [가리기]로 바로 가린다.
	 *  실데이터 화면은 raw 대신 reveal 을 넘긴다 — [보기]를 누를 때 서버에서 원문을 받는다(서버가 열람 기록을 남긴다 · 응답에는 가린 값만) */
	let { masked, raw, reveal, what = '값' }: { masked: string; raw?: string; reveal?: () => Promise<string | null>; what?: string } = $props();
	let on = $state(false);
	let busy = $state(false);
	let got = $state<string | null>(null);
	let timer: ReturnType<typeof setTimeout> | undefined;
	const shown = $derived(raw ?? got ?? masked);

	async function toggle(e: MouseEvent) {
		e.stopPropagation();
		clearTimeout(timer);
		if (on) return (on = false);
		if (raw === undefined && reveal) {
			if (busy) return;
			busy = true;
			try {
				got = await reveal();
			} finally {
				busy = false;
			}
			if (got === null) return app.showToast(`${what}을 불러오지 못했어요`, 'error');
		}
		on = true;
		app.showToast('열람 기록이 남아요');
		timer = setTimeout(() => (on = false), 6000);
	}
</script>

<span class="inline-flex min-w-0 items-center gap-2">
	<span class="min-w-0 truncate tabular-nums">{on ? shown : masked}</span>
	<button type="button" onclick={toggle} disabled={busy} class="relative z-[1] flex h-6 shrink-0 items-center rounded-[7px] border border-white/16 px-2 text-[11.5px] font-bold whitespace-nowrap text-white/72 transition-colors hover:border-white/40 hover:text-fg disabled:opacity-50" aria-label="{what} {on ? '가리기' : '보기'}">{on ? '가리기' : '보기'}</button>
</span>
