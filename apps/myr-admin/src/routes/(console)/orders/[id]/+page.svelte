<script lang="ts">
	import { detailView } from '$lib/order-view';
	import Chip from '$lib/components/Chip.svelte';
	import CopyButton from '$lib/components/CopyButton.svelte';
	import DetailCard from '$lib/components/DetailCard.svelte';
	import Icon from '$lib/components/Icon.svelte';
	import InfoRow from '$lib/components/InfoRow.svelte';
	import MaskValue from '$lib/components/MaskValue.svelte';
	import OrderModals, { orderModal } from '$lib/components/OrderModals.svelte';
	import PanelBtn from '$lib/components/PanelBtn.svelte';
	import Timeline from '$lib/components/Timeline.svelte';

	/** 주문 상세 — docs/myr-admin-screens.md §6-2 (시안 "MYR Admin PC" · "MYR Admin" 주문 상세 · 2026-11-26 — 서랍 대신 전체 화면).
	 *  머리(뒤로 · 주문번호 · 상태 · 배송 완료 예외 칩) · 왼쪽 주문 줄 · 수취인 · 결제 · 처리 이력
	 *  / 오른쪽 고정 패널(송장 — 배송 완료 예외면 빨간 안내 상자 · [송장 입력] 또는 [송장 정정] [배송 완료]).
	 *  읽기는 실데이터(0133 myr_app_admin_order · 글자는 lib/order-view.ts) · 버튼은 서버 can 그대로 · 창은 OrderModals(0134 /api/orders/[code]/ship · /deliver — 성공하면 다시 읽는다).
	 *  [예외 환불](0145 · 빨강 옅게 · PC 패널 맨 아래 · 모바일 맨 아래 "관리" 칸) — 서버 refund 대로 · 진행 중인 교환 · 환불 요청이 있으면 잠그고 그 요청 링크. 이벗 발주 · 송장 수집 실패면 송장 칸 위 빨간 상자(0138 myr_order_ebut_fail · 시안 §6-2 · 줄마다 상품코드 [복사]). 수취인 [보기]는 서버가 열람 기록을 남긴다 */
	let { data } = $props();
	const v = $derived(data.detail ? detailView(data.detail) : null);
	const has = (a: string) => !!v?.actions.includes(a as never);
	const COLS = 'grid-cols-[minmax(0,1fr)_auto_96px]';

	// 수취인 원문 — 처음 [보기] 때 한 번만 서버에서 받는다(열람 기록 한 줄) · 세 칸이 같이 쓴다
	type Raw = { name: string | null; phone: string | null; address: string | null };
	let rawP: Promise<Raw | null> | null = null;
	let rawFor = '';
	function rawRecipient(code: string): Promise<Raw | null> {
		if (rawP && rawFor === code) return rawP;
		rawFor = code;
		rawP = fetch(`/api/orders/${encodeURIComponent(code)}/recipient`, { method: 'POST' })
			.then(async (r) => (r.ok ? ((await r.json()) as { recipient: Raw }).recipient : null))
			.catch(() => null);
		rawP.then((x) => {
			if (!x) rawP = null;
		});
		return rawP;
	}
	const reveal = (field: keyof Raw) => async () => (v ? ((await rawRecipient(v.code))?.[field] ?? null) : null);
</script>

{#snippet shipBody()}
	{#if v}
		{#if v.ebutFail}
			<div class="mb-2.5 rounded-[14px] bg-danger/10 px-4 pt-3.5 pb-2.5">
				{#each v.ebutFail.lines as l (l)}<p class="py-px text-[13.5px] leading-[1.55] font-bold text-danger-fg">{l}</p>{/each}
				{#if v.ebutFail.reason}<p class="pt-1.5 text-[12.5px] leading-[1.5] text-white/60">이유 · {v.ebutFail.reason}</p>{/if}
				<div class="mt-2.5 flex flex-col gap-1.5 border-t border-danger/20 pt-2.5">
					{#each v.ebutFail.items as it (it.id)}
						<div class="flex min-w-0 items-center gap-2 text-[13.5px]">
							<span class="min-w-0 flex-1 truncate text-white/82">{it.name}</span>
							{#if it.code}<span class="shrink-0 font-mono text-[12.5px] text-white/70">{it.code}</span><CopyButton text={it.code} what="상품코드" />{/if}
						</div>
					{/each}
				</div>
			</div>
		{/if}
		{#if v.overdue}
			<div class="mb-2.5 rounded-[14px] bg-danger/10 px-4 pt-3.5 pb-2">
				<p class="pb-1.5 text-[13.5px] leading-[1.55] font-semibold text-danger-fg">{v.overdue.title}</p>
				{#each v.overdue.cases as l (l)}
					<p class="flex gap-2 py-px pl-0.5 text-[13.5px] leading-[1.6] text-white/82"><span class="shrink-0 text-danger-fg" aria-hidden="true">•</span><span>{l}</span></p>
				{/each}
				<p class="pt-2 pb-1.5 text-[13.5px] leading-[1.55] font-semibold text-white/82">{v.overdue.foot}</p>
			</div>
		{/if}
		<div class={v.overdue ? 'rounded-[14px] border border-white/10 px-4 py-1.5' : ''}>
			{#if v.ship.length}
				{#each v.ship as b, n (b.tracking)}
					<div class={n ? 'mt-1.5 border-t border-white/8 pt-1.5' : ''}>
						<InfoRow k="택배사">{b.carrier}</InfoRow>
						<InfoRow k="운송장">{b.tracking}</InfoRow>
						<InfoRow k="발송">{b.shippedText}</InfoRow>
						{#if b.names}<InfoRow k="담긴 상품">{b.names}</InfoRow>{/if}
					</div>
				{/each}
				<InfoRow k="배송 완료" tone={v.done.tone === 'red' ? 'red' : 'plain'}>{v.done.text}</InfoRow>
			{:else}
				<InfoRow k="송장" tone={v.noShip.tone === 'orange' ? 'orange' : v.noShip.tone === 'grey' ? 'grey' : v.noShip.tone === 'red' ? 'red' : 'plain'}>{v.noShip.text}</InfoRow>
			{/if}
		</div>
	{/if}
{/snippet}

{#snippet topBtns()}
	{#if v}
		{#if has('ship')}<div class="flex gap-2"><PanelBtn tone="primary" onclick={() => orderModal.show('ship')}>송장 입력</PanelBtn></div>{/if}
		{#if has('fixShip') || has('delivered')}
			<div class="flex gap-2">
				{#if has('fixShip')}<PanelBtn onclick={() => orderModal.show('fix')}>송장 정정</PanelBtn>{/if}
				{#if has('delivered')}<PanelBtn tone="primary" onclick={() => orderModal.show('delivered')}>배송 완료</PanelBtn>{/if}
			</div>
		{/if}
	{/if}
{/snippet}

{#snippet refundBtn(sm: boolean)}
	{#if v?.exceptionRefund}
		<div class="flex"><PanelBtn tone="danger" {sm} disabled={v.exceptionRefund.locked} onclick={() => orderModal.show('refund')}>예외 환불</PanelBtn></div>
		{#if v.exceptionRefund.locked}
			<p class="text-[13px] leading-[1.5] text-white/60">
				진행 중인 교환 · 환불 요청이 있어 잠겨 있어요 · 요청을 먼저 처리해 주세요
				{#if v.exceptionRefund.claimHref}<a href={v.exceptionRefund.claimHref} class="ml-1 font-bold text-accent">요청 보기 {v.exceptionRefund.claim}</a>{/if}
			</p>
		{/if}
	{/if}
{/snippet}

{#if !v}
	<div class="px-5 py-20 text-center lg:pt-24">
		<p class="text-[17px] font-bold">주문을 찾을 수 없어요</p>
		<a href="/orders" class="mt-3 inline-block text-[14px] font-bold text-accent">주문 목록으로</a>
	</div>
{:else}
	<div class="animate-up-in px-5 pb-12 lg:mx-auto lg:max-w-[1240px] lg:px-10 lg:pt-7 lg:pb-14">
		<!-- 머리 -->
		<div class="flex flex-wrap items-center gap-x-3 gap-y-3 lg:min-h-[52px] lg:flex-nowrap lg:gap-x-3.5">
			<a href="/orders" aria-label="주문 목록으로" class="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl border border-white/12 hover:bg-white/6"><Icon id="back" size={18} sw={2.2} /></a>
			<h1 class="min-w-0 flex-1 truncate text-[22px] font-extrabold tracking-[-0.03em] tabular-nums lg:text-[28px]">{v.title}</h1>
			<div class="flex w-full flex-wrap items-center gap-1.5 lg:w-auto lg:shrink-0 lg:gap-2">
				{#each v.headChips as c (c.label)}<Chip label={c.label} tone={c.tone} md />{/each}
			</div>
		</div>

		<div class="mt-5 grid gap-5 lg:grid-cols-[minmax(0,1fr)_420px] lg:items-start lg:gap-8">
			<div class="flex min-w-0 flex-col gap-3 lg:gap-3.5">
				<!-- 모바일 — 송장 · 버튼이 위 -->
				<div class="flex flex-col gap-3 lg:hidden">
					<DetailCard title="송장">{@render shipBody()}</DetailCard>
					{@render topBtns()}
				</div>

				<DetailCard title="주문 줄">
					<div class="grid {COLS} items-end gap-x-4 border-b border-white/8 pb-2.5 text-[12.5px] font-semibold text-white/45">
						<span>상품</span><span class="text-right">수량</span><span class="text-right">금액</span>
					</div>
					{#each v.lines as l (l.id)}
						<div class="grid {COLS} min-h-14 items-center gap-x-4 border-b border-white/5 py-1.5 text-[14.5px] tabular-nums {l.dim ? 'text-white/40 line-through' : ''}">
							<span class="truncate font-[650]">{l.name}</span>
							<span class="text-right whitespace-nowrap">{l.qtyText}</span>
							<span class="text-right">{l.amountText}</span>
						</div>
					{/each}
				</DetailCard>

				<DetailCard title="수취인 · 결제">
					{#each v.recipient as r (r.k)}
						<InfoRow k={r.k}>
							{#if r.masked === '—'}—{:else}<MaskValue masked={r.masked} reveal={reveal(r.field)} what={r.k} />{/if}
						</InfoRow>
					{/each}
					<InfoRow k="결제">{v.payment}</InfoRow>
					{#if v.refund}<InfoRow k="환불">{v.refund}</InfoRow>{/if}
					<InfoRow k="크리에이터">{v.creators}</InfoRow>
					{#if v.memo}<InfoRow k="배송 메모">{v.memo}</InfoRow>{/if}
					{#each v.claims as c (c)}<InfoRow k="교환 · 환불">{c}</InfoRow>{/each}
				</DetailCard>

				{#if v.log.length}
					<DetailCard title="처리 이력"><Timeline items={v.log} oldFirst who={false} /></DetailCard>
				{/if}

				<!-- 모바일 "관리" 칸 — 예외 환불은 맨 아래(시안 "MYR Admin") -->
				{#if v.exceptionRefund}
					<div class="mt-2 flex flex-col gap-2 border-t border-white/8 pt-[18px] lg:hidden">
						<p class="text-[12.5px] font-bold text-white/45">관리</p>
						{@render refundBtn(true)}
					</div>
				{/if}
			</div>

			<!-- 오른쪽 고정 패널(PC) -->
			<aside class="sticky top-7 hidden flex-col gap-5 rounded-3xl border border-white/8 bg-white/3 p-6 lg:flex">
				<DetailCard title="송장" plain>{@render shipBody()}</DetailCard>
				{#if v.actions.length}<div class="flex flex-col gap-2.5">{@render topBtns()}</div>{/if}
				{#if v.exceptionRefund}<div class="flex flex-col gap-2 {v.actions.length ? 'border-t border-white/8 pt-4' : ''}">{@render refundBtn(false)}</div>{/if}
			</aside>
		</div>
	</div>
	<OrderModals {v} />
{/if}
