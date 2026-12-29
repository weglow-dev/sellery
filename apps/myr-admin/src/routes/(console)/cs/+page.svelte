<script lang="ts">
	import { untrack } from 'svelte';
	import { page } from '$app/state';
	import { csCounts } from '$lib/cs-counts.svelte';
	import { claimListView } from '$lib/claim-view';
	import { setParams } from '$lib/url';
	import FilterTabs from '$lib/components/FilterTabs.svelte';
	import ListBox from '$lib/components/ListBox.svelte';
	import ListRow from '$lib/components/ListRow.svelte';
	import SearchBox from '$lib/components/SearchBox.svelte';
	import SubNav from '$lib/components/SubNav.svelte';

	/** CS 관리 · 교환 · 환불 요청 목록 — docs/myr-admin-screens.md §8-1. SubNav(교환 · 환불 | 고객 문의) → 요약 → 탭(시안 2026-11-27 — 교환(기본) · 환불 · 회수 확인 필요 · 완료 · 전체 · 처리 대기 · 반려 요청은 고객 문의에서 — 한 요청이 두 탭에 보일 수 있다) → 검색 → 줄 → 요청 상세(/cs/[code]).
	 *  실데이터(0143 myr_app_admin_claim_list) — 지금 상태(phase) · 탭 · 건수 · 금액은 서버 값, 칩 · 글자는 lib/claim-view.ts */
	let { data } = $props();
	const v = $derived(claimListView(data.list, data.tab, data.q));
	// 목록을 열 때 읽은 숫자로 메뉴 · 하위 화면 배지를 맞춘다
	$effect.pre(() => {
		if (data.counts) csCounts.real = data.counts;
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
</script>

<div class="animate-up-in px-5 pb-10 lg:mx-auto lg:max-w-[1240px] lg:px-10 lg:pt-7 lg:pb-14">
	<h1 class="sr-only">CS 관리 · 교환 · 환불</h1>
	<div class="flex flex-col gap-3 lg:min-h-[52px] lg:flex-row lg:items-center lg:justify-between lg:gap-4">
		<SubNav items={csCounts.subs} value="claims" label="CS 관리 화면" />
		<p class="text-[13px] text-white/60 tabular-nums lg:text-[14px]">{v.summary}</p>
	</div>

	<div class="mt-5 flex flex-col gap-3 lg:flex-row lg:items-center lg:justify-between lg:gap-4">
		<FilterTabs tabs={v.tabs} value={data.tab} label="요청 단계" onpick={(id) => setParams(page.url, { tab: id, q: null })} />
		<SearchBox bind:value={q} placeholder="검색" label="요청 검색(요청번호 · 주문번호 · 고객 · 상품 · 크리에이터)" />
	</div>

	<ListBox n={v.rows.length} empty={v.empty}>
		{#each v.rows as r (r.id)}
			<ListRow href={r.href} thumb={r.thumb} chips={r.chips} meta={r.meta} title={r.title} sub={r.sub} right={r.right} rightSub={r.rightSub || undefined} rightSubTone={r.rightSubTone} />
		{/each}
	</ListBox>
</div>
