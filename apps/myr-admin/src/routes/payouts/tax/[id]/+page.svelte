<script lang="ts">
	import { goto } from '$app/navigation';
	import { page } from '$app/state';
	import { won } from '$lib/format';
	import { server } from '$lib/mock/server.svelte';
	import { app } from '$lib/state.svelte';
	import Avatar from '$lib/components/Avatar.svelte';
	import Chip from '$lib/components/Chip.svelte';
	import CopyButton from '$lib/components/CopyButton.svelte';
	import DetailCard from '$lib/components/DetailCard.svelte';
	import Icon from '$lib/components/Icon.svelte';
	import InfoRow from '$lib/components/InfoRow.svelte';
	import MaskValue from '$lib/components/MaskValue.svelte';
	import PanelBtn from '$lib/components/PanelBtn.svelte';
	import TaxModals, { taxModal } from '$lib/components/TaxModals.svelte';
	import Timeline from '$lib/components/Timeline.svelte';

	/** 세금계산서 상세 — docs/myr-admin-screens.md §12 (시안 "MYR Admin PC" · "MYR Admin" detail 'tax' · 2026-12-01 — 지급 › 세금계산서).
	 *  머리(뒤로 · 크리에이터 · 이름 · 상태 칩 · "10월분 세금계산서") · 모바일은 금액 카드가 맨 위 → 대조할 값 · 안내 · 버튼 → 이력 · 왼쪽 낸 세금계산서 금액(합계 · 공급가액 · 세액 — 지금 합계와 다르면 합계 빨강) → 이력
	 *  / 오른쪽(모바일은 머리 아래) — 낸 건: "홈택스에서 대조할 값"(승인번호 · 공급자 · 사업자등록번호 · 작성일자 · 공급가액 · 세액 · 합계 · [홈택스 열기]) → 발행 기한(지났을 때만) · 제출 시각
	 *  · 안 낸 건: 공급자 · 사업자등록번호 · 작성일자 · 발행 기한 · 승인번호 — · 제출 시각 — + "크리에이터가 내기를 기다리고 있어요" → 안내(합계가 다름 · 다시 제출 필요 사유)
	 *  → 버튼(확인 중 [다시 제출 요청] [수취 확인] · 그 밖 [크리에이터 열기]). 칩 · 금액 · 안내 · 버튼 조건은 서버(목) 값 */
	const id = $derived(page.params.id ?? '');
	const t = $derived(server.taxes.find((x) => x.id === id));
	const back = () => (history.length > 1 ? history.back() : goto('/payouts/tax'));
	const has = (a: 'confirm' | 'redo') => !!t?.actions.includes(a);
	const RED = 'rounded-[14px] border border-danger/28 bg-danger/8 px-4 py-[13px] text-[13.5px] leading-[1.5] font-semibold text-danger-fg';
</script>

{#snippet side()}
	{#if t}
		{#if t.approvalNo}
			<DetailCard title="홈택스에서 대조할 값" plain>
				{#snippet actions()}<a href="https://www.hometax.go.kr" target="_blank" rel="noopener noreferrer" onclick={() => app.showToast('홈택스 조회 화면을 새 창으로 열었어요')} class="inline-flex items-center gap-1 text-[13.5px] font-semibold text-white/72 hover:text-fg">홈택스 열기<Icon id="out" size={13} /></a>{/snippet}
				<InfoRow k="승인번호"><span class="inline-flex items-center gap-2">{t.approvalNo}<CopyButton text={t.approvalNo.replace(/-/g, '')} what="승인번호" /></span></InfoRow>
				<InfoRow k="공급자">{t.firm}</InfoRow>
				<InfoRow k="사업자등록번호">{#if t.bizNo}<MaskValue masked={t.bizNoMasked} raw={t.bizNo} what="사업자등록번호" />{:else}—{/if}</InfoRow>
				<InfoRow k="작성일자">{t.writeDate}</InfoRow>
				<InfoRow k="공급가액">{won(t.supply)}</InfoRow>
				<InfoRow k="세액">{won(t.vat)}</InfoRow>
				<InfoRow k="합계">{won(t.total)}</InfoRow>
			</DetailCard>
			<div class="border-t border-white/8 pt-4">
				{#if t.dueText}<InfoRow k="발행 기한" tone="red">{t.dueText}</InfoRow>{/if}
				<InfoRow k="제출 시각">{t.submittedAt ?? '—'}</InfoRow>
			</div>
		{:else}
			<div>
				<InfoRow k="공급자">{t.firm}</InfoRow>
				<InfoRow k="사업자등록번호">{#if t.bizNo}<MaskValue masked={t.bizNoMasked} raw={t.bizNo} what="사업자등록번호" />{:else}—{/if}</InfoRow>
				<InfoRow k="작성일자">{t.writeDate}</InfoRow>
				{#if t.dueText}<InfoRow k="발행 기한" tone="red">{t.dueText}</InfoRow>{/if}
				<InfoRow k="승인번호">—</InfoRow>
				<InfoRow k="제출 시각">—</InfoRow>
			</div>
			<p class="rounded-[14px] border border-white/8 bg-white/4 px-4 py-[13px] text-[13.5px] leading-[1.5] font-semibold text-white/60">크리에이터가 내기를 기다리고 있어요</p>
		{/if}
		{#if t.blocked}<p class={RED}>{t.blocked}</p>{/if}
		{#if t.status === 'redo' && t.redoWhy}<p class={RED}>다시 제출 필요 · {t.redoWhy}</p>{/if}
	{/if}
{/snippet}

{#snippet buttons()}
	{#if t}
		<div class="flex gap-2">
			{#if t.actions.length}
				{#if has('redo')}<PanelBtn tone="ghost" onclick={() => taxModal.show('redo', t.id)}>다시 제출 요청</PanelBtn>{/if}
				{#if has('confirm')}<PanelBtn tone="primary" onclick={() => taxModal.show('confirm', t.id)}>수취 확인</PanelBtn>{/if}
			{:else}
				<PanelBtn tone="line" onclick={() => goto(`/creators/${t.creatorId}`)}>크리에이터 열기</PanelBtn>
			{/if}
		</div>
	{/if}
{/snippet}

{#if !t}
	<div class="px-5 py-20 text-center lg:pt-24">
		<p class="text-[17px] font-bold">세금계산서를 찾을 수 없어요</p>
		<a href="/payouts/tax" class="mt-3 inline-block text-[14px] font-bold text-accent">세금계산서 목록으로</a>
	</div>
{:else}
	<div class="animate-up-in px-5 pb-12 lg:mx-auto lg:max-w-[1240px] lg:px-10 lg:pt-7 lg:pb-14">
		<!-- 머리 — PC 는 상태 칩 · "10월분 세금계산서"가 오른쪽, 모바일은 제목 아래 -->
		<div class="flex flex-wrap items-center gap-x-3.5 gap-y-2.5 lg:min-h-[52px] lg:flex-nowrap">
			<button type="button" onclick={back} aria-label="뒤로" class="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl border border-white/12 hover:bg-white/6"><Icon id="back" size={18} sw={2.2} /></button>
			<Avatar initial={t.initial} bg={t.avatarBg} size={48} />
			<h1 class="min-w-0 flex-1 truncate text-[22px] font-extrabold tracking-[-0.03em] lg:flex-none lg:text-[28px]">{t.name}</h1>
			<span class="hidden flex-1 lg:block"></span>
			<div class="flex w-full flex-wrap items-center gap-2 lg:w-auto lg:shrink-0">
				<Chip label={t.chip.label} tone={t.chip.tone} />
				<span class="ml-1 text-[13px] text-white/50 lg:text-[14px]">{t.month} 세금계산서</span>
			</div>
		</div>

		<div class="mt-5 grid gap-3.5 lg:grid-cols-[minmax(0,1fr)_420px] lg:items-start lg:gap-8">
			<div class="flex min-w-0 flex-col gap-3.5">
				<!-- 낸 세금계산서 금액(아직 안 냈으면 지금 합계) — 지금 합계와 다르면 합계 빨강 -->
				<section class="rounded-3xl border border-white/8 bg-white/3 p-[18px] lg:p-6" aria-label="세금계산서 금액">
					<dl class="grid grid-cols-3 gap-x-[18px]">
						<div><dt class="text-[13px] text-white/50">합계</dt><dd class="mt-[5px] text-[18px] font-extrabold tracking-[-0.01em] tabular-nums lg:text-[22px] {t.sent.diff ? 'text-danger-fg' : 'text-[#ff9a66]'}">{won(t.sent.total)}</dd></div>
						<div><dt class="text-[13px] text-white/50">공급가액</dt><dd class="mt-[5px] text-[18px] font-extrabold tracking-[-0.01em] tabular-nums lg:text-[22px]">{won(t.sent.supply)}</dd></div>
						<div><dt class="text-[13px] text-white/50">세액</dt><dd class="mt-[5px] text-[18px] font-extrabold tracking-[-0.01em] tabular-nums lg:text-[22px]">{won(t.sent.vat)}</dd></div>
					</dl>
				</section>

				<!-- 모바일 — 금액 카드 바로 아래에 대조할 값 · 안내 · 버튼(2026-12-01 금액 카드를 맨 위로) -->
				<div class="flex flex-col gap-3.5 lg:hidden">
					<section class="flex flex-col gap-4 rounded-3xl border border-white/8 bg-white/3 p-[18px]">{@render side()}</section>
					{@render buttons()}
				</div>

				<DetailCard title="이력">
					{#if t.log.length}<Timeline items={t.log} />{:else}<p class="text-[13.5px] text-white/55">아직 기록이 없어요</p>{/if}
				</DetailCard>
			</div>

			<!-- 오른쪽 패널(PC) -->
			<aside class="hidden flex-col gap-5 rounded-3xl border border-white/8 bg-white/3 p-6 lg:sticky lg:top-7 lg:flex">
				{@render side()}
				{@render buttons()}
			</aside>
		</div>
	</div>
	<TaxModals />
{/if}
