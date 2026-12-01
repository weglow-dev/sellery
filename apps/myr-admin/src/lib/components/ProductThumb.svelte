<script lang="ts">
	import { PRODUCT_ART, PRODUCT_TILES } from '$lib/product-art';

	/** 상품 사진 자리 — 대표 사진(img)이 있으면 사진, 없으면 타일 색 + 그림.
	 *  tile 은 타일 키(목 데이터 · 'grape') 또는 DB 값 그대로의 CSS 배경(myr_products.tile · 'linear-gradient(…)') · icon 은 DB 아이콘 이름(샵과 같은 그림) */
	let { tile, icon, img = null, size = 56, radius = 16, art }: { tile: string; icon: string; img?: string | null; size?: number; radius?: number; art?: number } = $props();
	const a = $derived(art ?? Math.round(size * 0.6));
	const bg = $derived(PRODUCT_TILES[tile] ?? tile);
</script>

{#if img}
	<img src={img} alt="" class="shrink-0 object-cover" style:width="{size}px" style:height="{size}px" style:border-radius="{radius}px" loading="lazy" />
{:else}
	<span class="flex shrink-0 items-center justify-center text-bg" style:width="{size}px" style:height="{size}px" style:border-radius="{radius}px" style:background={bg} aria-hidden="true">
		<svg width={a} height={a} viewBox="0 0 48 48" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">{@html PRODUCT_ART[icon] ?? ''}</svg>
	</span>
{/if}
