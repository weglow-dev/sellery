<script lang="ts">
	import { onMount } from 'svelte';
	import { goto } from '$app/navigation';
	import { page } from '$app/state';
	import { won } from '$lib/format';
	import { server } from '$lib/mock/server.svelte';
	import type { TaxView } from '$lib/mock/types';
	import { app } from '$lib/state.svelte';
	import { NOTE_CLS } from '$lib/tone';
	import { setParams } from '$lib/url';
	import Avatar from '$lib/components/Avatar.svelte';
	import Btn from '$lib/components/Btn.svelte';
	import Chip from '$lib/components/Chip.svelte';
	import FilterTabs from '$lib/components/FilterTabs.svelte';
	import Icon from '$lib/components/Icon.svelte';
	import PageHead from '$lib/components/PageHead.svelte';
	import TaxModals, { taxModal } from '$lib/components/TaxModals.svelte';

	/** 세금계산서 수취 확인 — docs/myr-admin-screens.md §12. 크리에이터가 정발행하고 낸 승인번호를 홈택스에서 대조한다.
	 *  확인하면 지급 보류(세금계산서 확인 전)가 풀려 다음 자동 이체(영업일 오후 1시 · 오후 1시 전이면 그날).
	 *  줄을 누르면 세금계산서 상세 페이지(/tax/<id> · 2026-11-30 서랍 대신).
	 *  합계 · 공급가액 · 세액 · 기한 지남 · 확인 안내 · 거절 이유 · 버튼은 서버(목) 값 */
	const tabs = $derived(server.taxTabs());
	const all = $derived(server.taxes);
	const tab = $derived(page.url.searchParams.get('tab') ?? 'chk');
	const rows = $derived(all.filter((t) => t.status === tab));
	const c = $derived(server.counts);

	const EMPTY: Record<string, string> = {
		chk: '확인할 세금계산서가 없어요',
		redo: '다시 제출을 기다리는 세금계산서가 없어요',
		ok: '확인 완료된 세금계산서가 없어요',
		none: '아직 안 낸 크리에이터가 없어요'
	};

	/** 사업자번호 원문 보기 — 행마다 잠깐(열람 기록이 남는다 · §1-2 민감 정보) */
	let shown = $state<string[]>([]);
	function reveal(id: string) {
		if (shown.includes(id)) return;
		shown = [...shown, id];
		app.showToast('사업자등록번호를 열었어요 · 열람 기록이 남아요');
		setTimeout(() => (shown = shown.filter((x) => x !== id)), 8000);
	}
	function copy(no: string) {
		navigator.clipboard?.writeText(no.replace(/-/g, ''));
		app.showToast('승인번호를 복사했어요');
	}

	const openRow = (id: string) => goto(`/tax/${id}`);
	const ask = (kind: 'confirm' | 'redo', t: TaxView) => taxModal.show(kind, t.id);

	// 예전 서랍 주소(?id=) — 상세 페이지로 넘긴다
	onMount(() => {
		const id = page.url.searchParams.get('id');
		if (id) goto(`/tax/${encodeURIComponent(id)}`, { replaceState: true });
	});
</script>

{#snippet bizNo(t: TaxView)}
	<span class="inline-flex items-center gap-1.5 tabular-nums">
		{shown.includes(t.id) ? t.bizNo : t.bizNoMasked}
		{#if !shown.includes(t.id) && t.bizNo}<button type="button" onclick={(e) => { e.stopPropagation(); reveal(t.id); }} class="rounded-md bg-white/6 px-1.5 py-0.5 text-[11px] font-bold text-white/70 hover:bg-white/12">보기</button>{/if}
	</span>
{/snippet}

{#snippet taxButtons(t: TaxView, sm: boolean, full = false)}
	{#if t.actions.includes('confirm')}<div class={full ? 'min-w-0 flex-1' : ''}><Btn kind="primary" {sm} {full} onclick={() => ask('confirm', t)}>수취 확인</Btn></div>{/if}
	{#if t.actions.includes('redo')}<div class={full ? 'min-w-0 flex-1' : ''}><Btn {sm} {full} onclick={() => ask('redo', t)}>다시 제출 요청</Btn></div>{/if}
{/snippet}

<div class="animate-up-in px-5 pb-10 lg:mx-auto lg:max-w-[1200px] lg:px-10 lg:pt-8 lg:pb-16">
	<PageHead title="세금계산서 수취 확인">
		{#snippet sum()}
			10월분 · 확인 대기 <b class="font-bold text-accent">{c.taxChk.length}건</b>{#if c.taxChk[0]}{' · '}가장 오래 {c.taxChk[0].waited}{/if} · 발행 기한 11월 10일 지남 <span class="font-bold text-danger-fg">{c.taxOverdue}명</span>
		{/snippet}
		{#snippet actions()}
			<a href="https://www.hometax.go.kr" target="_blank" rel="noopener noreferrer" class="inline-flex h-11 items-center gap-1.5 rounded-xl border border-white/12 px-4 text-[14px] font-bold hover:border-white/35">홈택스 열기<Icon id="out" size={15} /></a>
		{/snippet}
	</PageHead>

	<p class="mt-5 flex items-start gap-2 rounded-2xl border border-mint/20 bg-mint/6 px-4 py-3 text-[13px] leading-[1.55] text-white/80">
		<Icon id="bolt" size={16} sw={2.2} class="mt-0.5 shrink-0 text-mint" />
		<span>확인하면 다음 자동 이체(영업일 오후 1시)에 지급돼요 · <b class="font-bold text-mint">지금(오후 1시 전) 확인하면 오늘 오후 1시</b> · 오래 기다린 순으로 보여요</span>
	</p>

	<div class="mt-6"><FilterTabs {tabs} value={tab} label="세금계산서 상태" onpick={(id) => setParams(page.url, { tab: id })} /></div>

	<!-- PC 표 -->
	<div class="mt-4 hidden overflow-hidden rounded-3xl border border-white/8 bg-white/3 lg:block">
		<table class="w-full table-fixed text-left text-[14px]">
			<thead class="border-b border-white/8 text-[12px] font-bold text-white/60">
				<tr class="h-11">
					<th class="w-[200px] pl-5">크리에이터 · 상호</th>
					<th class="w-[140px]">사업자등록번호</th>
					<th class="w-[130px] text-right">합계</th>
					<th class="pl-6">승인번호</th>
					<th class="w-[140px]">제출</th>
					<th class="w-[230px] pr-5 text-right">처리</th>
				</tr>
			</thead>
			<tbody>
				{#each rows as t (t.id)}
					<tr onclick={() => openRow(t.id)} class="cursor-pointer border-b border-white/6 align-top transition-colors last:border-b-0 hover:bg-white/4">
						<td class="py-3.5 pl-5">
							<span class="flex items-center gap-2.5">
								<Avatar initial={t.initial} bg={t.avatarBg} size={32} />
								<span class="min-w-0"><span class="block truncate font-bold">{t.name} · {t.firm}</span><span class="mt-0.5 flex flex-wrap gap-1">{#each t.payChips as pc (pc.label)}<Chip label={pc.label} tone={pc.tone} />{/each}</span></span>
							</span>
						</td>
						<td class="py-3.5 text-[13px] text-white/80">{@render bizNo(t)}</td>
						<td class="py-3.5 text-right">
							<span class="block font-extrabold tabular-nums">{won(t.total)}</span>
							<span class="block text-[12px] text-white/55 tabular-nums">공급 {won(t.supply)}</span><span class="block text-[12px] text-white/55 tabular-nums">세액 {won(t.vat)}</span>
						</td>
						<td class="py-3.5 pl-6">
							{#if t.approvalNo}
								<button type="button" onclick={(e) => { e.stopPropagation(); copy(t.approvalNo!); }} class="group inline-flex items-center gap-1.5 font-mono text-[13px] whitespace-nowrap text-white/85 hover:text-fg" title="복사">{t.approvalNo}<Icon id="copy" size={14} class="text-white/40 group-hover:text-fg" /></button>
							{:else}
								<span class="text-[13px] text-white/55">아직 안 냈어요</span>
							{/if}
							{#if t.overdue}<span class="mt-1 block"><Chip label="기한 지남" tone="red" /></span>{/if}
							{#if t.redoWhy && t.status === 'redo'}<p class="mt-1 text-[12px] text-danger-fg">요청 사유 · {t.redoWhy}</p>{/if}
						</td>
						<td class="py-3.5 text-[13px]">
							{#if t.submittedAt}<span class="block text-white/80">{t.submittedAt}</span>{/if}
							{#if t.waited}<span class="mt-0.5 block font-bold text-accent">{t.waited}</span>{:else if !t.submittedAt}<span class="text-white/55">기한 {t.due}</span>{/if}
						</td>
						<td class="py-3.5 pr-5">
							<span class="flex justify-end gap-1.5">{@render taxButtons(t, true)}</span>
							{#if t.blocked}<p class="mt-1.5 text-right text-[12px] leading-[1.45] font-semibold text-danger-fg">{t.blocked}</p>{:else if t.confirmNote}<p class="mt-1.5 text-right text-[12px] font-semibold {NOTE_CLS[t.confirmNoteTone]}">{t.confirmNote}</p>{/if}
						</td>
					</tr>
				{:else}
					<tr><td colspan="6" class="py-14 text-center text-[14px] text-white/55">{EMPTY[tab]}</td></tr>
				{/each}
			</tbody>
		</table>
	</div>

	<!-- 모바일 카드 -->
	<ul class="mt-4 flex flex-col gap-2 lg:hidden">
		{#each rows as t (t.id)}
			<li class="rounded-[20px] border border-white/8 bg-white/3 p-4">
				<button type="button" onclick={() => openRow(t.id)} class="flex w-full items-start gap-3 text-left">
					<Avatar initial={t.initial} bg={t.avatarBg} size={40} />
					<span class="min-w-0 flex-1">
						<span class="flex items-baseline justify-between gap-2"><span class="truncate text-[15px] font-bold">{t.name} · {t.firm}</span><span class="text-[16px] font-extrabold tabular-nums">{won(t.total)}</span></span>
						<span class="mt-1 flex flex-wrap items-center gap-1">
							{#if t.waited}<span class="text-[12px] font-bold text-accent">{t.waited}</span>{/if}
							{#if t.overdue}<Chip label="기한 지남" tone="red" />{/if}
							{#each t.payChips as pc (pc.label)}<Chip label={pc.label} tone={pc.tone} />{/each}
						</span>
						{#if t.approvalNo}<span class="mt-1.5 block font-mono text-[12px] text-white/70">{t.approvalNo}</span>{/if}
						{#if t.blocked}<span class="mt-1.5 block text-[12px] leading-[1.5] font-semibold text-danger-fg">{t.blocked}</span>{:else if t.confirmNote}<span class="mt-1.5 block text-[12px] font-semibold {NOTE_CLS[t.confirmNoteTone]}">{t.confirmNote}</span>{/if}
						{#if t.redoWhy && t.status === 'redo'}<span class="mt-1 block text-[12px] text-danger-fg">요청 사유 · {t.redoWhy}</span>{/if}
					</span>
				</button>
				{#if t.actions.length}<div class="mt-3 flex gap-2 border-t border-white/6 pt-3">{@render taxButtons(t, true, true)}</div>{/if}
			</li>
		{:else}
			<li class="rounded-[20px] border border-white/8 bg-white/3 px-4 py-12 text-center text-[14px] text-white/55">{EMPTY[tab]}</li>
		{/each}
	</ul>
</div>

<TaxModals />
