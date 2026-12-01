<script lang="ts">
	import { onMount } from 'svelte';
	import { goto } from '$app/navigation';
	import { page } from '$app/state';
	import { won } from '$lib/format';
	import { server } from '$lib/mock/server.svelte';
	import { setParams } from '$lib/url';
	import Avatar from '$lib/components/Avatar.svelte';
	import Chip from '$lib/components/Chip.svelte';
	import CopyButton from '$lib/components/CopyButton.svelte';
	import FilterTabs from '$lib/components/FilterTabs.svelte';
	import Icon from '$lib/components/Icon.svelte';
	import MaskValue from '$lib/components/MaskValue.svelte';
	import MonthPill from '$lib/components/MonthPill.svelte';
	import SearchBox from '$lib/components/SearchBox.svelte';
	import SubNav from '$lib/components/SubNav.svelte';

	/** 지급 › 세금계산서 — docs/myr-admin-screens.md §12 (시안 "MYR Admin PC" · "MYR Admin" 지급 › 세금계산서 · 2026-12-01 — 상단 메뉴에서 지급 안으로).
	 *  크리에이터가 정발행하고 낸 승인번호를 홈택스에서 대조한다. 확인하면 지급 보류(세금계산서 확인 전)가 풀려 다음 자동 이체(영업일 오후 1시).
	 *  머리 [지급 | 세금계산서] + 요약 → 민트 안내 띠 → 탭(확인 중 · 다시 제출 필요 · 확인 완료 · 제출 전) + 정산월 · 검색
	 *  → 표(크리에이터 · 사업자등록번호(가림 + 보기) · 승인번호(복사 · 제출 시각) · 공급가액 · 세액 · 합계 · 상태 칩) · 모바일은 가로 스크롤.
	 *  줄을 누르면 세금계산서 상세(/payouts/tax/<id>) — 버튼은 상세에. 칩 · 금액 · 건수 · 빈 문구는 서버(목) 값 */
	const month = $derived(page.url.searchParams.get('month') ?? '10월분');
	let q = $state('');
	const L = $derived(server.taxList({ month, tab: page.url.searchParams.get('tab') ?? '', q }));
	const SUM: Record<string, string> = { orange: 'font-bold text-[#ff9a66]', red: 'font-bold text-danger-fg' };
	/** 표 열(시안) — PC 는 크리에이터가 남는 폭 · 모바일은 고정 폭 + 가로 스크롤 */
	const COLS = 'grid-cols-[170px_160px_232px_84px_74px_92px_176px] lg:grid-cols-[minmax(0,1fr)_150px_230px_88px_76px_96px_168px_18px]';
	const open = (id: string) => goto(`/payouts/tax/${id}`);

	// 예전 서랍 주소(?id=) — 상세 페이지로 넘긴다
	onMount(() => {
		const id = page.url.searchParams.get('id');
		if (id) goto(`/payouts/tax/${encodeURIComponent(id)}`, { replaceState: true });
	});
</script>

<div class="animate-up-in px-5 pb-10 lg:mx-auto lg:max-w-[1240px] lg:px-10 lg:pt-7 lg:pb-14">
	<h1 class="sr-only">지급 · 세금계산서</h1>
	<div class="flex flex-col gap-3 lg:min-h-[52px] lg:flex-row lg:items-center lg:justify-between lg:gap-4">
		<SubNav items={server.paySubs} value="tax" label="지급 화면" />
		<p class="text-[13px] text-white/50 tabular-nums lg:text-[14px]">
			{#each L.sum as s, i (i)}<span class={s.tone ? SUM[s.tone] : ''}>{s.t}</span>{/each}
		</p>
	</div>

	{#if L.tip}
		<p class="mt-3.5 flex items-start gap-2.5 rounded-2xl border border-mint/20 bg-mint/5 px-4 py-[13px] text-[13.5px] leading-[1.55] text-mint lg:mt-5 lg:items-center lg:gap-3 lg:rounded-[18px] lg:px-5 lg:py-3.5 lg:text-[14px]">
			<Icon id="bolt" size={17} sw={2.2} class="mt-0.5 shrink-0 lg:mt-0" />
			<span class="min-w-0"><b class="font-extrabold">{L.tip.strong}</b><span class="opacity-82">{L.tip.rest}</span></span>
		</p>
	{/if}

	<div class="mt-4 flex flex-col gap-3 lg:mt-5 lg:min-h-10 lg:flex-row lg:items-center lg:gap-2">
		<div class="min-w-0 flex-1"><FilterTabs tabs={L.tabs} value={L.tab} label="세금계산서 상태" onpick={(id) => setParams(page.url, { tab: id })} /></div>
		<div class="flex items-center gap-2">
			<MonthPill value={month} months={L.months} onpick={(id) => setParams(page.url, { month: id === '10월분' ? null : id })} />
			<div class="min-w-0 flex-1 lg:flex-none"><SearchBox bind:value={q} placeholder="검색" label="세금계산서 검색(이름 · 상호 · 사업자등록번호 · 승인번호)" /></div>
		</div>
	</div>

	<div class="mt-4 overflow-hidden rounded-[20px] border border-white/8 bg-white/3 lg:rounded-3xl">
		{#if L.rows.length}
			<div class="no-bar overflow-x-auto pb-2 lg:overflow-visible lg:pb-0">
				<div class="min-w-[1104px] lg:min-w-0" role="table" aria-label="세금계산서">
					<div role="row" class="grid {COLS} h-10 items-center gap-x-3.5 bg-white/2.5 px-4 text-[12px] font-semibold whitespace-nowrap text-white/45 lg:h-[46px] lg:pr-5 lg:pl-6 lg:text-[12.5px]">
						<span role="columnheader">크리에이터</span><span role="columnheader">사업자등록번호</span><span role="columnheader">승인번호</span>
						<span role="columnheader" class="text-right">공급가액</span><span role="columnheader" class="text-right">세액</span><span role="columnheader" class="text-right">합계</span>
						<span role="columnheader">상태</span><span class="hidden lg:block"></span>
					</div>
					{#each L.rows as t (t.id)}
						<!-- 줄 전체를 누르면 상세 — 보기 · 복사 버튼은 줄 위에(relative z-[1]) -->
						<div role="row" class="relative grid {COLS} min-h-16 items-center gap-x-3.5 border-t border-white/6 px-4 py-2.5 transition-colors hover:bg-white/4 lg:min-h-[72px] lg:pr-5 lg:pl-6">
							<div role="cell" class="flex min-w-0 items-center gap-2.5 lg:gap-3">
								<Avatar initial={t.initial} bg={t.avatarBg} size={40} />
								<div class="min-w-0">
									<button type="button" onclick={() => open(t.id)} class="block w-full truncate text-left text-[14px] font-bold tracking-[-0.01em] after:absolute after:inset-0 lg:text-[15px]">{t.name}</button>
									<p class="mt-0.5 truncate text-[12px] text-white/50 lg:mt-[3px] lg:text-[12.5px]">{t.firm}</p>
								</div>
							</div>
							<div role="cell" class="relative z-[1] min-w-0 text-[13px] text-white/78 lg:text-[13.5px]">{#if t.bizNo}<MaskValue masked={t.bizNoMasked} raw={t.bizNo} what="사업자등록번호" />{:else}—{/if}</div>
							<div role="cell" class="min-w-0">
								<div class="flex min-w-0 items-center gap-2">
									<span class="min-w-0 truncate text-[12.5px] font-semibold tabular-nums lg:text-[13px] {t.approvalNo ? 'text-white/85' : 'text-white/40'}">{t.approvalNo ?? '제출 전'}</span>
									{#if t.approvalNo}<span class="relative z-[1]"><CopyButton text={t.approvalNo.replace(/-/g, '')} what="승인번호" /></span>{/if}
								</div>
								{#if t.submittedAt}<p class="mt-1 text-[11.5px] whitespace-nowrap text-white/45 tabular-nums lg:text-[12px]">{t.submittedAt} 제출</p>{/if}
							</div>
							<span role="cell" class="text-right text-[13px] whitespace-nowrap text-white/70 tabular-nums lg:text-[13.5px]">{won(t.supply)}</span>
							<span role="cell" class="text-right text-[13px] whitespace-nowrap text-white/70 tabular-nums lg:text-[13.5px]">{won(t.vat)}</span>
							<span role="cell" class="text-right text-[14px] font-extrabold whitespace-nowrap tabular-nums lg:text-[15px]">{won(t.total)}</span>
							<div role="cell" class="flex min-w-0 flex-wrap gap-1 lg:gap-[5px]">{#each t.rowChips as c (c.label)}<Chip label={c.label} tone={c.tone} />{/each}</div>
							<span class="hidden text-white/35 lg:block" aria-hidden="true"><Icon id="chev" size={18} sw={2.2} /></span>
						</div>
					{/each}
				</div>
			</div>
		{:else}
			<p class="px-5 py-14 text-center text-[14.5px] text-white/45 lg:py-[72px] lg:text-[15px]">{L.empty}</p>
		{/if}
	</div>
</div>
