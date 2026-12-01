<script lang="ts">
	import Icon from './Icon.svelte';

	/** 정산월 고르기(시안 fm — 알약 버튼 40px + 펼침 목록 200px · 이름 · 계산일 · 고른 달은 주황). 지급 · 세금계산서 목록이 같이 쓴다.
	 *  고르면 onpick(달) — 주소(?month=)를 바꾸는 쪽이 받는다 */
	let { value, months, onpick }: { value: string; months: { id: string; sub: string }[]; onpick: (id: string) => void } = $props();
	let open = $state(false);
</script>

<svelte:window onclick={() => (open = false)} />

<div class="relative shrink-0">
	<button
		type="button"
		aria-expanded={open}
		aria-label="정산월 {value}"
		onclick={(e) => {
			e.stopPropagation();
			open = !open;
		}}
		class="flex h-10 items-center gap-1.5 rounded-full border border-white/10 bg-white/4 pr-3 pl-4 text-[13.5px] font-semibold whitespace-nowrap hover:border-white/25"
	>
		{value}<Icon id="down" size={14} sw={2.2} />
	</button>
	{#if open}
		<div class="absolute top-[46px] left-0 z-30 w-[200px] animate-fade-in rounded-[14px] border border-white/12 bg-panel-2 p-1.5 shadow-[0_14px_40px_rgba(0,0,0,.5)] lg:right-0 lg:left-auto" role="menu">
			{#each months as o (o.id)}
				<button
					type="button"
					role="menuitem"
					onclick={() => {
						open = false;
						onpick(o.id);
					}}
					class="flex h-10 w-full items-center justify-between gap-2.5 rounded-[9px] px-3 text-left text-[14px] font-semibold hover:bg-white/6 {o.id === value ? 'text-[#ff9a66]' : ''}"
				>
					<span>{o.id}</span><span class="text-[12px] font-medium text-white/40">{o.sub}</span>
				</button>
			{/each}
		</div>
	{/if}
</div>
