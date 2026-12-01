<script lang="ts">
	import { onMount } from 'svelte';
	import { goto } from '$app/navigation';
	import { page } from '$app/state';
	import { won } from '$lib/format';
	import { server } from '$lib/mock/server.svelte';
	import { setParams } from '$lib/url';
	import FilterTabs from '$lib/components/FilterTabs.svelte';
	import ListBox from '$lib/components/ListBox.svelte';
	import ListRow from '$lib/components/ListRow.svelte';
	import MonthPill from '$lib/components/MonthPill.svelte';
	import PayoutButtons from '$lib/components/PayoutButtons.svelte';
	import SearchBox from '$lib/components/SearchBox.svelte';
	import SubNav from '$lib/components/SubNav.svelte';

	/** 지급 — docs/myr-admin-screens.md §11 (시안 "MYR Admin PC" · "MYR Admin" 지급 · 2026-11-30).
	 *  자동 이체(영업일 오후 1시) 기준이라 이 화면의 일은 "보내기"가 아니라 막힌 것 · 예외 처리.
	 *  머리 [지급 | 세금계산서](2026-12-01 세금계산서를 지급 안으로) + 요약 한 줄 → 탭(지급 실패 · 지급 보류 · 지급 대기(+송금 중) · 지급 완료(+지급 없음) · 전체 — 실패가 있으면 실패가 기본) + 정산월 · 검색
	 *  → 목록 줄(칩 · 메타 · 이름 · 핸들 · 계좌(가림) · 금액 · 정산 N줄 · 버튼) → 줄을 누르면 지급 건 상세(/payouts/<id>).
	 *  칩 · 메타 · 버튼 · 건수 · 빈 문구는 서버(목) 값 */
	const month = $derived(page.url.searchParams.get('month') ?? '10월분');
	let q = $state('');
	const L = $derived(server.payoutList({ month, tab: page.url.searchParams.get('tab') ?? '', q }));
	const SUM: Record<string, string> = { white: 'font-bold text-fg', red: 'font-bold text-danger-fg' };

	// 예전 서랍 주소(?id=) — 상세 페이지로 넘긴다
	onMount(() => {
		const id = page.url.searchParams.get('id');
		if (id) goto(`/payouts/${encodeURIComponent(id)}`, { replaceState: true });
	});
</script>

<div class="animate-up-in px-5 pb-10 lg:mx-auto lg:max-w-[1240px] lg:px-10 lg:pt-7 lg:pb-14">
	<h1 class="sr-only">지급</h1>
	<div class="flex flex-col gap-3 lg:min-h-[52px] lg:flex-row lg:items-center lg:justify-between lg:gap-4">
		<SubNav items={server.paySubs} value="payouts" label="지급 화면" />
		<p class="text-[13px] text-white/50 tabular-nums lg:text-[14px]">
			{#each L.sum as s, i (i)}<span class={s.tone ? SUM[s.tone] : ''}>{s.t}</span>{/each}
		</p>
	</div>

	<div class="mt-4 flex flex-col gap-3 lg:mt-5 lg:min-h-10 lg:flex-row lg:items-center lg:gap-2">
		<div class="min-w-0 flex-1"><FilterTabs tabs={L.tabs} value={L.tab} label="지급 상태" onpick={(id) => setParams(page.url, { tab: id })} /></div>
		<div class="flex items-center gap-2">
			<MonthPill value={month} months={L.months} onpick={(id) => setParams(page.url, { month: id === '10월분' ? null : id })} />
			<div class="min-w-0 flex-1 lg:flex-none"><SearchBox bind:value={q} placeholder="검색" label="지급 건 검색(이름 · 핸들)" /></div>
		</div>
	</div>

	<ListBox n={L.rows.length} empty={L.empty}>
		{#each L.rows as p (p.id)}
			<ListRow
				onopen={() => goto(`/payouts/${p.id}`)}
				avatar={{ initial: p.initial, bg: p.avatarBg }}
				chips={p.chips}
				meta={p.meta}
				title={p.name}
				sub={p.handle}
				mask={{ masked: p.account, raw: p.accountRaw, what: '계좌' }}
				right={won(p.amount)}
				rightSub="정산 {p.lines.length}줄"
				buttons={p.actions.length ? btns : undefined}
				btnW={L.rows.some((r) => r.actions.length) ? 212 : undefined}
			/>
			{#snippet btns(full: boolean)}<PayoutButtons {p} {full} />{/snippet}
		{/each}
	</ListBox>
</div>
