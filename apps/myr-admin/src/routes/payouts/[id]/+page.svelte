<script lang="ts">
	import { goto } from '$app/navigation';
	import { page } from '$app/state';
	import { won } from '$lib/format';
	import { server } from '$lib/mock/server.svelte';
	import { settle } from '$lib/mock/settle.svelte';
	import type { PayoutNote } from '$lib/mock/types';
	import { payModal } from '$lib/pay-modal.svelte';
	import { app } from '$lib/state.svelte';
	import Avatar from '$lib/components/Avatar.svelte';
	import Chip from '$lib/components/Chip.svelte';
	import CopyButton from '$lib/components/CopyButton.svelte';
	import DetailCard from '$lib/components/DetailCard.svelte';
	import Icon from '$lib/components/Icon.svelte';
	import InfoRow from '$lib/components/InfoRow.svelte';
	import MaskValue from '$lib/components/MaskValue.svelte';
	import Modal from '$lib/components/Modal.svelte';
	import PanelBtn from '$lib/components/PanelBtn.svelte';
	import PayoutButtons from '$lib/components/PayoutButtons.svelte';
	import SettleTable from '$lib/components/SettleTable.svelte';
	import Timeline from '$lib/components/Timeline.svelte';

	/** 지급 건 상세 — docs/myr-admin-screens.md §11-4 (시안 "MYR Admin PC" · "MYR Admin" detail 'payout' · 2026-11-30).
	 *  머리(뒤로 · 크리에이터 · 상태 칩 · "10월분 지급 건") · 왼쪽 지급액 · 정산월 → 정산 내역(보류된 상품도 "보류") → 이력
	 *  / 오른쪽 패널(지급 정보 — 크리에이터 · 계좌(가림) · 예금주 · 토스 요청 번호 · 지급일 · 메모 → 안내 상자들 → 버튼 · 운영 조치 필요면 "직접 보냈나요? 지급 완료 기록").
	 *  모바일은 머리 아래 상태 칩 → 지급 정보 · 안내 → 버튼 → 지급액 · 정산 내역 · 이력. 칩 · 안내 · 버튼은 서버(목) 값 */
	const id = $derived(page.params.id ?? '');
	const p = $derived(server.payouts.find((x) => x.id === id));
	const table = $derived(p ? settle.payoutTable(p.creatorId) : null);
	const tax = $derived(p?.taxId ? server.taxes.find((t) => t.id === p.taxId) : undefined);
	/** [수취 확인] — 세금계산서 확인 전 보류이고 서버가 확인을 받는 상태일 때만(낸 합계가 다르면 세금계산서 화면에서 다시 발행 요청) */
	const canTax = $derived(!!p?.taxConfirm && !!tax?.actions.includes('confirm'));
	const back = () => (history.length > 1 ? history.back() : goto('/payouts'));
	let taxOpen = $state(false);

	const NOTE: Record<PayoutNote['tone'], string> = {
		red: 'border-danger/28 bg-danger/8 text-danger-fg',
		orange: 'border-accent/26 bg-accent/8 text-[#ff9a66]',
		grey: 'border-white/8 bg-white/4 text-white/60'
	};
</script>

{#snippet info()}
	{#if p}
		<InfoRow k="크리에이터">{p.name} {p.handle}</InfoRow>
		<InfoRow k="계좌"><MaskValue masked={p.account} raw={p.accountRaw} what="계좌" /></InfoRow>
		<InfoRow k="예금주">{p.holder}</InfoRow>
		<!-- 결과 확인 필요는 토스 요청 번호를 "결과 확인 방법" 상자 아래에서 복사한다(시안) -->
		{#if p.tossRef && p.failKind !== 'check'}<InfoRow k="토스 요청 번호"><span class="inline-flex items-center gap-2">{p.tossRef}<CopyButton text={p.tossRef} what="토스 요청 번호" /></span></InfoRow>{/if}
		<InfoRow k="지급일">{p.paidText}</InfoRow>
		{#if p.memo}<InfoRow k="메모">{p.memo}</InfoRow>{/if}
	{/if}
{/snippet}

{#snippet notes()}
	{#if p}
		{#each p.notes as n, i (i)}
			<div class="rounded-[14px] border px-4 py-[13px] text-[13.5px] leading-[1.5] font-semibold {NOTE[n.tone]}">
				{#if n.title}<p class="mb-1.5 text-[13.5px] font-bold">{n.title}</p>{/if}
				{#if n.text}<p>{n.text}</p>{/if}
				{#each n.list ?? [] as l (l)}<p class="flex gap-2 py-px"><span class="shrink-0" aria-hidden="true">•</span><span>{l}</span></p>{/each}
				{#if n.nums}
					<ol class="flex flex-col gap-1.5">
						{#each n.nums as t, j (j)}<li class="flex gap-2 font-medium text-white/82"><span class="shrink-0 font-bold text-danger-fg tabular-nums">{j + 1}</span><span>{t}</span></li>{/each}
					</ol>
				{/if}
				{#if n.foot}
					<div class="mt-2.5 flex items-center gap-2 border-t border-white/8 pt-2.5 text-[13px]">
						<span class="font-medium text-white/55">{n.foot.k}</span>
						<span class="font-bold text-fg tabular-nums">{n.foot.v}</span>
						<CopyButton text={n.foot.v} what={n.foot.k} />
					</div>
				{/if}
			</div>
		{/each}
	{/if}
{/snippet}

{#snippet buttons()}
	{#if p && (p.actions.length || canTax)}
		<div class="flex flex-col gap-2">
			<div class="flex gap-2">
				<PayoutButtons {p} panel />
				{#if canTax}<PanelBtn tone="primary" onclick={() => (taxOpen = true)}>수취 확인</PanelBtn>{/if}
			</div>
			{#if p.recordLink}
				<p class="flex items-center justify-center gap-1.5 pt-1 text-[13px] text-white/50">
					직접 보냈나요?
					<button type="button" onclick={() => payModal.show('record', p.id)} class="font-bold text-white/88 underline underline-offset-[3px] hover:text-[#ff9a66]">지급 완료 기록</button>
				</p>
			{/if}
		</div>
	{/if}
{/snippet}

{#if !p}
	<div class="px-5 py-20 text-center lg:pt-24">
		<p class="text-[17px] font-bold">지급 건을 찾을 수 없어요</p>
		<a href="/payouts" class="mt-3 inline-block text-[14px] font-bold text-accent">지급 목록으로</a>
	</div>
{:else}
	<div class="animate-up-in px-5 pb-12 lg:mx-auto lg:max-w-[1240px] lg:px-10 lg:pt-7 lg:pb-14">
		<!-- 머리 — PC 는 상태 칩 · "10월분 지급 건"이 오른쪽, 모바일은 제목 아래 -->
		<div class="flex flex-wrap items-center gap-x-3.5 gap-y-2.5 lg:min-h-[52px] lg:flex-nowrap">
			<button type="button" onclick={back} aria-label="뒤로" class="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl border border-white/12 hover:bg-white/6"><Icon id="back" size={18} sw={2.2} /></button>
			<Avatar initial={p.initial} bg={p.avatarBg} size={48} />
			<h1 class="min-w-0 flex-1 truncate text-[22px] font-extrabold tracking-[-0.03em] lg:flex-none lg:text-[28px]">{p.name}</h1>
			<span class="hidden flex-1 lg:block"></span>
			<div class="flex w-full flex-wrap items-center gap-2 lg:w-auto lg:shrink-0">
				{#each p.headChips as c (c.label)}<Chip label={c.label} tone={c.tone} />{/each}
				<span class="ml-1 text-[13px] text-white/50 tabular-nums lg:text-[14px]">{p.month} 지급 건</span>
			</div>
		</div>

		<div class="mt-5 grid gap-3.5 lg:grid-cols-[minmax(0,1fr)_420px] lg:items-start lg:gap-8">
			<div class="flex min-w-0 flex-col gap-3.5">
				<!-- 모바일 — 지급 정보 · 안내 · 버튼이 위(시안) -->
				<div class="flex flex-col gap-3.5 lg:hidden">
					<section class="rounded-3xl border border-white/8 bg-white/3 p-[18px]">{@render info()}</section>
					{@render notes()}
					{@render buttons()}
				</div>

				<section class="rounded-3xl border border-white/8 bg-white/3 p-[18px] lg:p-6" aria-label="지급액">
					<dl class="grid grid-cols-2 gap-x-[18px]">
						<div><dt class="text-[13px] text-white/50">지급액</dt><dd class="mt-[5px] text-[20px] font-extrabold tracking-[-0.01em] text-[#ff9a66] tabular-nums lg:text-[22px]">{won(p.amount)}</dd></div>
						<div><dt class="text-[13px] text-white/50">정산월</dt><dd class="mt-[5px] text-[20px] font-extrabold tracking-[-0.01em] lg:text-[22px]">{p.month}</dd></div>
					</dl>
				</section>

				{#if table}<DetailCard title={table.title}><SettleTable {table} /></DetailCard>{/if}

				<DetailCard title="이력"><Timeline items={p.log} /></DetailCard>
			</div>

			<!-- 오른쪽 패널(PC) — 지급 정보 · 안내 · 버튼 -->
			<aside class="hidden flex-col gap-5 rounded-3xl border border-white/8 bg-white/3 p-6 lg:sticky lg:top-7 lg:flex">
				<div>{@render info()}</div>
				{#if p.notes.length}<div class="flex flex-col gap-3">{@render notes()}</div>{/if}
				{@render buttons()}
			</aside>
		</div>
	</div>
{/if}

{#if taxOpen && tax}
	<Modal
		title="수취 확인"
		desc="{tax.name} · {tax.firm} · {tax.month}"
		ok="수취 확인"
		info={tax.confirmNote ?? ''}
		infoTone={tax.confirmNoteTone}
		onclose={() => (taxOpen = false)}
		onok={() => {
			app.showToast(server.confirmTax(tax.id));
			taxOpen = false;
		}}
	/>
{/if}
