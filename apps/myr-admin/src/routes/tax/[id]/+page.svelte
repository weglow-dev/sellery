<script lang="ts">
	import { goto } from '$app/navigation';
	import { page } from '$app/state';
	import { won } from '$lib/format';
	import { server } from '$lib/mock/server.svelte';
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

	/** 세금계산서 상세 — docs/myr-admin-screens.md §12-1 (2026-11-30 서랍 대신 페이지 · 지급 건 상세와 같은 틀 · 시안 없음).
	 *  머리(뒤로 · 크리에이터 · "이름 · 상호" · 상태 칩 · 기한 지남 · "10월분 세금계산서") · 왼쪽 합계 · 공급가액 · 세액 → 홈택스에서 대조할 값 → 이력
	 *  / 오른쪽 패널(지급 건 칩 + [지급 건 열기] · 안내(합계가 다름 · 확인하면 언제 지급 · 다시 제출 요청 사유) · [수취 확인] [다시 제출 요청]).
	 *  모바일은 머리 아래 지급 건 · 안내 · 버튼 → 본문. 칩 · 안내 · 버튼은 서버(목) 값 */
	const id = $derived(page.params.id ?? '');
	const t = $derived(server.taxes.find((x) => x.id === id));
	const back = () => (history.length > 1 ? history.back() : goto('/tax'));
	const has = (a: 'confirm' | 'redo') => !!t?.actions.includes(a);
	const NOTE = { red: 'border-danger/28 bg-danger/8 text-danger-fg', orange: 'border-accent/26 bg-accent/8 text-[#ff9a66]', mint: 'border-mint/20 bg-mint/6 text-mint', grey: 'border-white/8 bg-white/4 text-white/60' };
</script>

{#snippet payBox()}
	{#if t}
		<InfoRow k="지급 건" chips={t.payChips} />
		<InfoRow k="크리에이터"><a href="/creators/{t.creatorId}" class="underline-offset-2 hover:underline">{t.name} {t.handle}</a></InfoRow>
		<InfoRow k="발행 기한" tone={t.overdue ? 'red' : 'plain'}>{t.due}{t.overdue ? ' · 지남' : ''}</InfoRow>
	{/if}
{/snippet}

{#snippet notes()}
	{#if t}
		{#if t.blocked}<p class="rounded-[14px] border px-4 py-[13px] text-[13.5px] leading-[1.5] font-semibold {NOTE.red}">{t.blocked}</p>{/if}
		{#if t.redoWhy && t.status === 'redo'}<p class="rounded-[14px] border px-4 py-[13px] text-[13.5px] leading-[1.5] font-semibold {NOTE.red}">다시 제출 요청 사유 · {t.redoWhy}</p>{/if}
		{#if !t.blocked && t.confirmNote}<p class="rounded-[14px] border px-4 py-[13px] text-[13.5px] leading-[1.5] font-semibold {t.confirmNoteTone === 'orange' ? NOTE.orange : NOTE.mint}">{t.confirmNote}</p>{/if}
		{#if !t.actions.length}<p class="rounded-[14px] border px-4 py-[13px] text-[13.5px] leading-[1.5] font-semibold {NOTE.grey}">{t.status === 'ok' ? '지급이 시작돼 확인 완료를 되돌릴 수 없어요' : '크리에이터가 내기를 기다리고 있어요'}</p>{/if}
	{/if}
{/snippet}

{#snippet buttons()}
	{#if t && t.actions.length}
		<div class="flex gap-2">
			{#if has('redo')}<PanelBtn tone="line" onclick={() => taxModal.show('redo', t.id)}>다시 제출 요청</PanelBtn>{/if}
			{#if has('confirm')}<PanelBtn tone="primary" onclick={() => taxModal.show('confirm', t.id)}>수취 확인</PanelBtn>{/if}
		</div>
	{/if}
	{#if t}<a href="/payouts/{t.payoutId}" class="flex h-11 items-center justify-center gap-1.5 rounded-[14px] text-[13.5px] font-bold text-white/70 hover:bg-white/4 hover:text-fg">지급 건 열기<Icon id="chev" size={15} sw={2.2} /></a>{/if}
{/snippet}

{#if !t}
	<div class="px-5 py-20 text-center lg:pt-24">
		<p class="text-[17px] font-bold">세금계산서를 찾을 수 없어요</p>
		<a href="/tax" class="mt-3 inline-block text-[14px] font-bold text-accent">세금계산서 목록으로</a>
	</div>
{:else}
	<div class="animate-up-in px-5 pb-12 lg:mx-auto lg:max-w-[1240px] lg:px-10 lg:pt-7 lg:pb-14">
		<!-- 머리 — PC 는 칩 · "10월분 세금계산서"가 오른쪽, 모바일은 제목 아래 -->
		<div class="flex flex-wrap items-center gap-x-3.5 gap-y-2.5 lg:min-h-[52px] lg:flex-nowrap">
			<button type="button" onclick={back} aria-label="뒤로" class="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl border border-white/12 hover:bg-white/6"><Icon id="back" size={18} sw={2.2} /></button>
			<Avatar initial={t.initial} bg={t.avatarBg} size={48} />
			<h1 class="min-w-0 flex-1 truncate text-[22px] font-extrabold tracking-[-0.03em] lg:flex-none lg:text-[28px]">{t.name} · {t.firm}</h1>
			<span class="hidden flex-1 lg:block"></span>
			<div class="flex w-full flex-wrap items-center gap-2 lg:w-auto lg:shrink-0">
				<Chip label={t.chip.label} tone={t.chip.tone} />
				{#if t.overdue}<Chip label="기한 지남" tone="red" />{/if}
				{#if t.waited}<span class="text-[13px] font-bold text-accent lg:text-[14px]">{t.waited}</span>{/if}
				<span class="ml-1 text-[13px] text-white/50 lg:text-[14px]">{t.month} 세금계산서</span>
			</div>
		</div>

		<div class="mt-5 grid gap-3.5 lg:grid-cols-[minmax(0,1fr)_420px] lg:items-start lg:gap-8">
			<div class="flex min-w-0 flex-col gap-3.5">
				<!-- 모바일 — 지급 건 · 안내 · 버튼이 위 -->
				<div class="flex flex-col gap-3.5 lg:hidden">
					<section class="rounded-3xl border border-white/8 bg-white/3 p-[18px]">{@render payBox()}</section>
					{@render notes()}
					{@render buttons()}
				</div>

				<section class="rounded-3xl border border-white/8 bg-white/3 p-[18px] lg:p-6" aria-label="금액">
					<dl class="grid grid-cols-3 gap-x-[18px]">
						<div><dt class="text-[13px] text-white/50">합계</dt><dd class="mt-[5px] text-[20px] font-extrabold tracking-[-0.01em] text-[#ff9a66] tabular-nums lg:text-[22px]">{won(t.total)}</dd></div>
						<div><dt class="text-[13px] text-white/50">공급가액</dt><dd class="mt-[5px] text-[17px] font-extrabold tracking-[-0.01em] tabular-nums lg:text-[22px]">{won(t.supply)}</dd></div>
						<div><dt class="text-[13px] text-white/50">세액</dt><dd class="mt-[5px] text-[17px] font-extrabold tracking-[-0.01em] tabular-nums lg:text-[22px]">{won(t.vat)}</dd></div>
					</dl>
					<p class="mt-3.5 text-[12.5px] leading-[1.55] text-white/50">합계 = 정산금 − 제조금액 상계 · 보증금 환급은 넣지 않아요 · 크리에이터 화면과 같은 숫자예요</p>
				</section>

				<DetailCard title="홈택스에서 대조할 값">
					{#snippet actions()}<a href="https://www.hometax.go.kr" target="_blank" rel="noopener noreferrer" class="inline-flex items-center gap-1 text-[13px] font-bold text-white/70 hover:text-fg">홈택스 열기<Icon id="out" size={13} /></a>{/snippet}
					<InfoRow k="공급자">{t.firm}</InfoRow>
					<InfoRow k="사업자등록번호">{#if t.bizNo}<MaskValue masked={t.bizNoMasked} raw={t.bizNo} what="사업자등록번호" />{:else}—{/if}</InfoRow>
					<InfoRow k="작성일자">{t.writeDate}</InfoRow>
					<InfoRow k="공급가액">{won(t.supply)}</InfoRow>
					<InfoRow k="세액">{won(t.vat)}</InfoRow>
					<InfoRow k="합계">{won(t.total)}</InfoRow>
					{#if t.sentTotal !== null}<InfoRow k="낸 합계" tone="red">{won(t.sentTotal)}</InfoRow>{/if}
					<InfoRow k="승인번호">
						{#if t.approvalNo}<span class="inline-flex items-center gap-2 font-mono text-[13.5px]">{t.approvalNo}<CopyButton text={t.approvalNo.replace(/-/g, '')} what="승인번호" /></span>{:else}<span class="text-white/55">아직 안 냈어요</span>{/if}
					</InfoRow>
					<InfoRow k="제출">{t.submittedAt ?? '—'}</InfoRow>
				</DetailCard>

				<DetailCard title="이력">
					{#if t.log.length}<Timeline items={t.log} />{:else}<p class="text-[13.5px] text-white/55">아직 기록이 없어요</p>{/if}
				</DetailCard>
			</div>

			<!-- 오른쪽 패널(PC) — 지급 건 · 안내 · 버튼 -->
			<aside class="hidden flex-col gap-5 rounded-3xl border border-white/8 bg-white/3 p-6 lg:sticky lg:top-7 lg:flex">
				<div>{@render payBox()}</div>
				<div class="flex flex-col gap-3">{@render notes()}</div>
				<div class="flex flex-col gap-2">{@render buttons()}</div>
			</aside>
		</div>
	</div>
	<TaxModals />
{/if}
