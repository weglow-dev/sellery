<script lang="ts">
	import { untrack } from 'svelte';
	import { page } from '$app/state';
	import { cs } from '$lib/mock/cs.svelte';
	import { csCounts } from '$lib/cs-counts.svelte';
	import { inquiryListView } from '$lib/inquiry-view';
	import { setParams } from '$lib/url';
	import FilterTabs from '$lib/components/FilterTabs.svelte';
	import ListBox from '$lib/components/ListBox.svelte';
	import ListRow from '$lib/components/ListRow.svelte';
	import SearchBox from '$lib/components/SearchBox.svelte';
	import SubNav from '$lib/components/SubNav.svelte';

	/** CS 관리 · 고객 문의 목록 — docs/myr-admin-screens.md §7-1. SubNav(교환 · 환불 | 고객 문의) → 요약 → 탭(시안 2026-11-27 — 문의 · 교환 · 환불(승인 전 요청) · 48시간 넘은 미답변 · 답변 완료(+ 반려 요청)) → 검색 → 줄 → 문의 상세(/cs/inquiries/[code]).
	 *  실데이터(0140 myr_app_admin_inquiries) — 칩(지난 시간 · 기한 넘음) · 건수 · 기한 시간은 서버 값, 글자는 lib/inquiry-view.ts. 요청 줄은 교환 · 환불 상세로(교환 · 환불 운영 단계에서 실데이터) */
	let { data } = $props();
	const subs = $derived(cs.subs());
	const v = $derived(inquiryListView(data.list, data.tab, data.q));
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
	<h1 class="sr-only">CS 관리 · 고객 문의</h1>
	<div class="flex flex-col gap-3 lg:min-h-[52px] lg:flex-row lg:items-center lg:justify-between lg:gap-4">
		<SubNav items={subs} value="inquiries" label="CS 관리 화면" />
		<p class="text-[13px] text-white/60 tabular-nums lg:text-[14px]">{v.summary}</p>
	</div>

	<div class="mt-5 flex flex-col gap-3 lg:flex-row lg:items-center lg:justify-between lg:gap-4">
		<FilterTabs tabs={v.tabs} value={data.tab} label="문의 상태" onpick={(id) => setParams(page.url, { tab: id, q: null })} />
		<SearchBox bind:value={q} placeholder="검색" label="문의 검색(문의번호 · 요청번호 · 주문번호 · 고객 · 상품 · 크리에이터 · 내용)" />
	</div>

	<ListBox n={v.rows.length} empty={v.empty}>
		{#each v.rows as r (r.id)}
			<ListRow href={r.href} thumb={r.thumb} chips={r.chips} meta={r.meta} title={r.title} sub={r.sub} />
		{/each}
	</ListBox>
</div>
