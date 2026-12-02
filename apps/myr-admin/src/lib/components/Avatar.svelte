<script lang="ts">
	/** 크리에이터 이니셜 원 — 크리에이터 콘솔 홈의 프로필 원과 같은 모양 · img(프로필 사진 · 실데이터)가 있으면 사진 */
	let { initial, bg, size = 36, img = null }: { initial: string; bg: string; size?: number; img?: string | null } = $props();
</script>

{#if img}
	<img src={img} alt="" class="shrink-0 rounded-full object-cover" style:width="{size}px" style:height="{size}px" loading="lazy" />
{:else}

<span class="flex shrink-0 items-center justify-center rounded-full font-extrabold text-bg" style:width="{size}px" style:height="{size}px" style:font-size="{Math.round(size * 0.4)}px" style:background={bg} aria-hidden="true">{initial}</span>
{/if}
