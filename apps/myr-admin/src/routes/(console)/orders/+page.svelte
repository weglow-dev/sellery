<script lang="ts">
	import { onMount, untrack } from 'svelte';
	import { goto } from '$app/navigation';
	import { page } from '$app/state';
	import { listView } from '$lib/order-view';
	import { orderCounts } from '$lib/order-counts.svelte';
	import { setParams } from '$lib/url';
	import FilterTabs from '$lib/components/FilterTabs.svelte';
	import ListBox from '$lib/components/ListBox.svelte';
	import ListRow from '$lib/components/ListRow.svelte';
	import SearchBox from '$lib/components/SearchBox.svelte';

	/** 주문 목록 — docs/myr-admin-screens.md §6-1 (시안 "MYR Admin PC" · "MYR Admin" 주문 · 2026-11-26).
	 *  큰 제목 · 하위 화면 없이 상태 탭(?tab= · 기본 결제 완료) + 검색(?q= · 서버에서 찾는다) → 목록 줄 → 줄을 누르면 상세 화면(/orders/<주문번호>).
	 *  이벗 발주 실패 · 배송 완료 예외는 탭이 아니라 줄의 빨간 칩. 칩 · 날 수 · 건수는 서버 값(0133) — 글자는 lib/order-view.ts */
	let { data } = $props();
	const v = $derived(listView(data.list));
	// 목록을 열 때 읽은 숫자로 홈 · 메뉴 배지를 맞춘다
	$effect.pre(() => {
		if (data.counts) orderCounts.real = data.counts;
	});

	// 검색 — 입력이 멈추면(0.3초) 주소 ?q= 로 → 서버가 다시 찾는다
	let q = $state(untrack(() => data.q));
	let timer: ReturnType<typeof setTimeout> | undefined;
	$effect(() => {
		const next = q.trim();
		clearTimeout(timer);
		if (next === untrack(() => data.q)) return;
		timer = setTimeout(() => setParams(page.url, { q: next || null }), 300);
		return () => clearTimeout(timer);
	});

	// 예전 서랍 주소(?id=) — 상세 화면으로 넘긴다
	onMount(() => {
		const id = page.url.searchParams.get('id');
		if (id) goto(`/orders/${encodeURIComponent(id)}`, { replaceState: true });
	});
</script>

<div class="animate-up-in px-5 pb-10 lg:mx-auto lg:max-w-[1240px] lg:px-10 lg:pt-7 lg:pb-14">
	<h1 class="sr-only">주문 · 배송</h1>
	<div class="flex flex-col gap-3 lg:flex-row lg:items-center lg:justify-between lg:gap-4">
		<div class="min-w-0 flex-1"><FilterTabs tabs={v.tabs} value={data.tab} label="주문 상태" onpick={(id) => setParams(page.url, { tab: id })} /></div>
		<SearchBox bind:value={q} placeholder="검색" label="주문 검색(주문번호 · 주문자 · 상품 · 크리에이터)" />
	</div>

	<ListBox n={v.rows.length} empty={v.empty}>
		{#each v.rows as r (r.code)}
			<ListRow thumb={r.thumb} chips={r.chips} meta={r.meta} title={r.title} sub={r.sub} right={r.right} href={r.href} />
		{/each}
	</ListBox>
</div>
