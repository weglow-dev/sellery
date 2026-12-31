<script lang="ts">
	import { goto, invalidateAll } from '$app/navigation';
	import { page } from '$app/state';
	import { products } from '$lib/mock/products.svelte';
	import { PRODUCT_ART, PRODUCT_TILES } from '$lib/product-art';
	import { won } from '$lib/format';
	import { approveFormError, ebutCheckNote, readActionResponse, reviewDoneMessage, toReviewItems, type EbutCheck } from '$lib/product-actions';
	import { loadLedgerForm, type LedgerFormLoaded } from '$lib/ledger-form';
	import { manageView, reviewView } from '$lib/product-view';
	import { app } from '$lib/state.svelte';
	import { INPUT } from '$lib/ui';
	import Chip from '$lib/components/Chip.svelte';
	import Field from '$lib/components/Field.svelte';
	import Icon from '$lib/components/Icon.svelte';
	import LedgerAmountModal from '$lib/components/LedgerAmountModal.svelte';
	import Modal from '$lib/components/Modal.svelte';
	import PanelBtn from '$lib/components/PanelBtn.svelte';
	import PreviewBox from '$lib/components/PreviewBox.svelte';
	import PreviewCard from '$lib/components/PreviewCard.svelte';
	import PreviewSec from '$lib/components/PreviewSec.svelte';
	import ProductThumb from '$lib/components/ProductThumb.svelte';
	import ReviewHead from '$lib/components/ReviewHead.svelte';
	import ReviewInfo from '$lib/components/ReviewInfo.svelte';
	import ReviewMobile from '$lib/components/ReviewMobile.svelte';
	import ReviewPanel from '$lib/components/ReviewPanel.svelte';
	import Timeline from '$lib/components/Timeline.svelte';
	import type { SecNo } from '$lib/mock/types';

	/** 상품 상세 — docs/myr-admin-screens.md §4-2 신규 심사 · §4-4 상품 관리(시안 "MYR Admin PC" 상품 · 2026-11-25).
	 *  신규 심사: 검수 정보 줄 · 샵 상세 미리보기(01 기본 정보 · 구매 패널 → 02 레시피 노트 → 03~07 · 칸마다 [의견 달기]) · 오른쪽 의견 패널([반려] · [승인 → 처음 재고 · 제조금액]).
	 *  상품 관리: 상품 정보 · 수정 심사 안내 · 제조금액 원장 · 보낸 의견 · 처리 이력 / 오른쪽 상태 · [재고 수정] · [일시중지]/[다시 판매] · [판매 종료].
	 *  상품 심사는 PC 에서만(§3 모바일) — 모바일(시안 "MYR Admin")은 안내 · 검수 정보 표 · 미리보기만. 상품 관리 모바일은 상태 카드 대신 머리 한 줄(크리에이터 · 채널) · 버튼은 맨 아래 "관리" 칸.
	 *  읽기는 실데이터(0129 myr_app_admin_product · 글자는 lib/product-view.ts) · 의견은 화면 상태(mock products.ops).
	 *  승인 · 반려 · 일시중지 · 다시 판매 · 판매 종료 · 재고 수정은 서버(0130 · /api/products/[id]/review · stock — 상태 · 한도 · 원장 판정은 서버, 화면은 입력 형식만 lib/product-actions.ts).
	 *  이벗 상품코드 입력 · 수정 · 지우기도 서버(/api/products/[id]/ebut). 제조금액 입력(원장 없는 상품)은 원장 화면과 같은 창(LedgerAmountModal · 0147 /api/ledgers/[id]/add) */
	let { data } = $props();
	const id = $derived(page.params.id ?? '');
	const opSecs = $derived(products.opsOf(id).list.map((o) => o.sec));
	const rv = $derived(data.detail ? reviewView(data.detail, opSecs) : null);
	const v = $derived(rv || !data.detail ? null : manageView(data.detail));
	const backHref = $derived(`/products?tab=${v?.backTab ?? 'review'}`);

	/** 서버 처리 — 거절은 서버 문구(reviewMessage) */
	async function post(path: 'review' | 'stock' | 'ebut', body: Record<string, unknown>) {
		const res = await fetch(`/api/products/${id}/${path}`, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body) }).catch(() => null);
		if (!res) return { ok: false as const, msg: '네트워크 오류예요 · 잠시 후 다시 시도해 주세요' };
		return readActionResponse<ReviewDone>(res);
	}
	type ReviewDone = { stock_left?: number | null; before?: number; ebut_goods_code?: string | null; ledger?: { deposit_amount?: number } | null; ebut_check?: EbutCheck | null };
	/** 일시중지 · 다시 판매 · 판매 종료 — 끝나면 상세를 다시 읽는다(버튼 · 칩은 서버 값) */
	async function decide(decision: 'pause' | 'resume' | 'end') {
		if (busy) return;
		busy = true;
		const r = await post('review', { decision }).finally(() => (busy = false));
		armed = null;
		if (!r.ok) return app.showToast(r.msg, 'error');
		app.showToast(reviewDoneMessage(decision, r.data, won));
		await invalidateAll();
	}
	let busy = $state(false);

	let panel = $state<ReturnType<typeof ReviewPanel>>();
	let mobile = $state<ReturnType<typeof ReviewMobile>>();
	let ph = $state(0);
	/** 한 번 더 확인 중인 버튼 — 일시중지 · 판매 종료(첫 클릭에 [취소] [정말 ○○하기] + 아래 안내) */
	let armed = $state<'pause' | 'end' | null>(null);
	let modal = $state<'approve' | 'stock' | 'ledger' | 'ebut' | null>(null);
	let stockIn = $state('');
	let amountIn = $state('');
	let ebutIn = $state('');
	$effect(() => {
		void id;
		ph = 0;
		armed = null;
		modal = null;
	});
	const photo = $derived(rv ? rv.photos[Math.min(ph, rv.photos.length - 1)] : null);
	const turn = (d: number) => rv && (ph = (ph + d + rv.photos.length) % rv.photos.length);

	const addOp = (k: SecNo) => {
		products.addOp(id, k);
		panel?.focusSel();
		mobile?.openSheet();
	};
	/** [제조금액 입력](원장 없는 상품) — 창을 열 때 입력 값(다음 차수 · 보류된 정산 · 한도)을 읽는다 */
	let ledgerForm = $state<LedgerFormLoaded | null>(null);
	async function openLedger() {
		if (busy) return;
		busy = true;
		const r = await loadLedgerForm(id).finally(() => (busy = false));
		if (!r.ok) return app.showToast(r.msg, 'error');
		ledgerForm = r.value;
		modal = 'ledger';
	}
	/** 승인 · 재고 수정 · 이벗 코드 창을 연다(입력은 비운 채) */
	function open(m: 'approve' | 'stock' | 'ledger' | 'ebut') {
		if (m === 'ledger') return void openLedger();
		stockIn = '';
		amountIn = '';
		// 이벗 코드 창은 지금 코드를 채워 연다(비우고 저장하면 지운다)
		ebutIn = m === 'ebut' ? (v?.ebut?.code ?? '') : '';
		modal = m;
	}
	function done(r: { ok: boolean; msg: string }, to?: string) {
		if (!r.ok) return r.msg;
		app.showToast(r.msg);
		modal = null;
		if (to) goto(to);
	}
	/** 승인 — 이벗 상품코드를 비우면 처음 재고(입력 형식만 화면에서 · 재고 한도 · 형식 · 원장은 서버) */
	async function approve() {
		const e = approveFormError({ stock: stockIn, mfg: amountIn, ebut: ebutIn });
		if (e) return e;
		const r = await post('review', { decision: 'approve', stock: ebutBlank ? stockIn : null, ebut: ebutBlank ? null : ebutIn, mfg: amountIn });
		if (!r.ok) return r.msg;
		products.clearOps(id);
		return done({ ok: true, msg: reviewDoneMessage('approve', r.data, won) }, '/products?tab=review');
	}
	async function saveStock() {
		const r = await post('stock', { stock: stockIn });
		if (!r.ok) return r.msg;
		app.showToast(`재고를 ${(r.data.stock_left ?? 0).toLocaleString('ko-KR')}개로 바꿨어요`);
		modal = null;
		await invalidateAll();
	}
	/** 이벗 상품코드 저장 · 지우기 — 형식 · 상태 · 바뀐 게 없는지는 서버. 끝나면 상세를 다시 읽는다(재고 잠금 · 칩은 서버 값) */
	async function saveEbut() {
		const r = await post('ebut', { code: ebutIn });
		if (!r.ok) return r.msg;
		const note = ebutCheckNote(r.data.ebut_check);
		app.showToast(r.data.ebut_goods_code ? `이벗 상품코드를 ${r.data.ebut_goods_code}(으)로 저장했어요${note ? ` · ${note}` : ''}` : '이벗 상품코드를 지웠어요 · 재고 수정이 다시 열렸어요');
		modal = null;
		await invalidateAll();
	}
	/** 심사 버튼 · 의견 — PC 패널과 모바일(의견 목록 · 아래 막대 · 시트)이 같은 값을 쓴다. [승인]은 창(처음 재고 · 이벗 코드 · 제조금액)을 연다 */
	const reviewProps = $derived({
		id,
		approveLabel: '승인',
		rejectNote: `의견 ${products.opsOf(id).valid}개가 크리에이터에게 전달돼요`,
		onreject: async () => {
			const r = await post('review', { decision: 'reject', items: toReviewItems(products.opsOf(id).list) });
			if (!r.ok) return r;
			products.clearOps(id);
			app.showToast(reviewDoneMessage('reject', r.data, won));
			goto('/products?tab=review');
			return { ok: true, msg: '' };
		},
		onapprove: async () => open('approve')
	});
	/** 이벗 상품코드 칸이 비었나 — 비면 처음 재고 칸을 보여 준다(입력 칸 상태 · 판정은 서버) */
	const ebutBlank = $derived(!/\S/.test(ebutIn));
</script>

{#snippet hero(pic: { img: string | null; tile: string; icon: string }, slides: boolean)}
	<div class="relative flex h-[200px] items-center justify-center overflow-hidden rounded-[18px] text-fg lg:h-[240px]" style:background={PRODUCT_TILES[pic.tile] ?? pic.tile}>
		{#if pic.img}<img src={pic.img} alt="" class="absolute inset-0 h-full w-full object-cover" />{:else}<svg width="76" height="76" viewBox="0 0 48 48" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">{@html PRODUCT_ART[pic.icon] ?? ''}</svg>{/if}
		{#if slides && rv}
			<button type="button" onclick={() => turn(-1)} aria-label="이전 사진" class="absolute top-1/2 left-2.5 flex h-[34px] w-[34px] -translate-y-1/2 items-center justify-center rounded-full bg-bg/50 hover:bg-bg/75"><Icon id="back" size={16} sw={2.4} /></button>
			<button type="button" onclick={() => turn(1)} aria-label="다음 사진" class="absolute top-1/2 right-2.5 flex h-[34px] w-[34px] -translate-y-1/2 items-center justify-center rounded-full bg-bg/50 hover:bg-bg/75"><Icon id="chev" size={16} sw={2.4} /></button>
			<span class="absolute top-3 right-3 rounded-full bg-bg/55 px-2.5 py-[5px] text-[12px] font-bold tabular-nums">{ph + 1} / {rv.photos.length}</span>
		{/if}
		<div class="absolute bottom-3 left-3 flex flex-wrap gap-1.5">
			{#each rv?.tags ?? [] as t (t)}<span class="rounded-full bg-bg/55 px-2.5 py-[5px] text-[12px] font-bold">{t}</span>{/each}
		</div>
	</div>
{/snippet}

{#if rv && photo}
	<!-- ───────── 신규 심사 ───────── -->
	<div class="animate-up-in px-5 pb-12 lg:mx-auto lg:max-w-[1240px] lg:px-10 lg:pt-7 lg:pb-14">
		<ReviewHead r={rv} label="신규 심사" backHref="/products?tab=review" />
		<div class="mt-5 grid gap-5 lg:grid-cols-[minmax(0,1fr)_420px] lg:items-start lg:gap-8">
			<div class="flex min-w-0 flex-col gap-3.5">
				<ReviewInfo r={rv} />
				<PreviewCard right={rv.shopName} cat={rv.cat} name={rv.name}>
					<PreviewBox box={rv.basic} onop={() => addOp(1)}>
						{@render hero(photo, rv.photos.length > 1)}
						{#if rv.photos.length > 1}
							<div class="mt-2.5 flex flex-wrap gap-2">
								{#each rv.photos as p, n (p.label)}
									<button type="button" onclick={() => (ph = n)} aria-label={p.label} class="relative flex h-[60px] w-[60px] shrink-0 items-center justify-center overflow-hidden rounded-[14px] border-2 text-fg transition hover:opacity-100 {n === ph ? 'border-accent' : 'border-transparent opacity-55'}" style:background={PRODUCT_TILES[p.tile] ?? p.tile}>
										{#if p.img}<img src={p.img} alt="" class="absolute inset-0 h-full w-full object-cover" />{:else}<svg width="24" height="24" viewBox="0 0 48 48" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">{@html PRODUCT_ART[p.icon] ?? ''}</svg>{/if}
										{#if p.main}<span class="absolute top-1 left-1 rounded-md bg-bg/62 px-[5px] py-0.5 text-[10px] leading-[1.2] font-extrabold">대표</span>{/if}
									</button>
								{/each}
							</div>
							<p class="mt-2 text-[12px] leading-[1.5] text-white/45">{rv.photoNote}</p>
						{/if}
						<div class="mt-4 flex items-center gap-2">
							<span class="flex h-7 w-7 shrink-0 items-center justify-center rounded-full text-[12px] font-extrabold text-bg" style:background={rv.cr.bg}>{rv.cr.initial}</span>
							<span class="text-[14px] font-extrabold">{rv.cr.name}</span>
							<span class="text-[13px] text-white/50">{rv.cr.handle}</span>
						</div>
						<p class="mt-2.5 text-[22px] leading-[1.3] font-extrabold tracking-[-0.02em]">{rv.name}</p>
						<p class="mt-2 flex items-baseline gap-2"><span class="text-[22px] font-extrabold tracking-[-0.02em] tabular-nums">{rv.priceText}</span><span class="text-[13px] text-white/50">{rv.unit}</span></p>
					</PreviewBox>
					{#each rv.secs as s (s.k)}
						<PreviewBox box={s} onop={() => addOp(s.k)}>
							<PreviewSec kind={s.kind} head={s.head} items={s.items} ing={s.ing} noteTitle={rv.noteTitle} />
						</PreviewBox>
					{/each}
				</PreviewCard>
				<ReviewMobile bind:this={mobile} {...reviewProps} />
			</div>
			<div class="hidden lg:sticky lg:top-7 lg:block">
				<ReviewPanel bind:this={panel} {...reviewProps} />
			</div>
		</div>
	</div>

	{#if modal === 'approve'}
		<Modal
			title="승인"
			desc="{rv.name} · {rv.cr.name}"
			ok="승인"
			sure="정말 승인하기"
			sureInfo="정말 승인할까요? 샵에 바로 공개돼요"
			sureKind="primary"
			info="승인하면 제조금액 원장이 함께 만들어져요 · 다음 정산부터 정산금에서 상계해요"
			onclose={() => (modal = null)}
			onok={approve}
		>
			<Field label="이벗 상품코드 (선택)" hint={ebutBlank ? '비워 두면 아래에 처음 재고를 직접 넣어요' : '승인하면 재고를 이벗에서 가져와요(5분마다) · 처음 재고는 넣지 않아요'}>
				<input bind:value={ebutIn} maxlength="40" autocomplete="off" placeholder="예: EB2048101" class={INPUT} />
			</Field>
			{#if ebutBlank}
				<Field label="처음 재고" hint="0으로 넣으면 샵에서 품절로 보여요">
					<input bind:value={stockIn} inputmode="numeric" placeholder="예: 300" class={INPUT} />
				</Field>
			{/if}
			<Field label="제조금액" hint="승인하면 제조금액 원장 1차가 만들어져요 · 보증금은 서버가 계산해 원장에 적어요">
				<input bind:value={amountIn} inputmode="numeric" placeholder="예: 400,000" class={INPUT} />
			</Field>
		</Modal>
	{/if}
{:else if v}
	<!-- ───────── 상품 관리 ───────── -->
	{#snippet manage(sm: boolean)}
		<div class="flex flex-col gap-2">
			<div class="flex gap-2">
				{#if armed === 'pause'}
					<PanelBtn {sm} onclick={() => (armed = null)}>취소</PanelBtn>
					<PanelBtn {sm} tone="primary" disabled={busy} onclick={() => decide('pause')}>정말 일시중지하기</PanelBtn>
				{:else}
					{#if v.can.stock}<PanelBtn {sm} disabled={!!v.stockLock} onclick={() => open('stock')}>재고 수정</PanelBtn>{/if}
					{#if v.can.pause}<PanelBtn {sm} onclick={() => (armed = 'pause')}>일시중지</PanelBtn>{/if}
					{#if v.can.resume}<PanelBtn {sm} tone="primary" disabled={busy} onclick={() => decide('resume')}>다시 판매</PanelBtn>{/if}
				{/if}
			</div>
			{#if armed === 'pause'}<p class="text-[12.5px] leading-[1.45] font-semibold text-[#ff9a66]">{v.pauseNote}</p>{:else if v.can.stock && v.stockLock}<p class="text-[12.5px] leading-[1.45] text-white/50">{v.stockLock}</p>{/if}
			{#if v.can.end}
				<div class="flex gap-2">
					{#if armed === 'end'}
						<PanelBtn {sm} onclick={() => (armed = null)}>취소</PanelBtn>
						<PanelBtn {sm} tone="solidRed" disabled={busy} onclick={() => decide('end')}>정말 판매 종료하기</PanelBtn>
					{:else}
						<PanelBtn {sm} tone="danger" onclick={() => (armed = 'end')}>판매 종료</PanelBtn>
					{/if}
				</div>
				{#if armed === 'end'}<p class="text-[12.5px] leading-[1.45] font-semibold text-danger-fg">{v.endNote}</p>{/if}
			{/if}
		</div>
	{/snippet}
	<div class="animate-up-in px-5 pb-12 lg:mx-auto lg:max-w-[1240px] lg:px-10 lg:pt-7 lg:pb-14">
		<div class="flex flex-wrap items-center gap-x-3 gap-y-3 lg:min-h-[52px] lg:flex-nowrap lg:gap-x-3.5">
			<a href={backHref} aria-label="상품 목록으로" class="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl border border-white/12 hover:bg-white/6"><Icon id="back" size={18} sw={2.2} /></a>
			<span class="lg:hidden"><ProductThumb tile={v.thumb.tile} icon={v.thumb.icon} img={v.thumb.img} size={36} radius={11} art={20} /></span>
			<span class="hidden lg:block"><ProductThumb tile={v.thumb.tile} icon={v.thumb.icon} img={v.thumb.img} size={48} radius={14} art={26} /></span>
			<h1 class="min-w-0 flex-1 truncate text-[22px] font-extrabold tracking-[-0.03em] lg:text-[28px]">{v.name}</h1>
			<div class="flex w-full flex-wrap items-center gap-1.5 lg:w-auto lg:shrink-0 lg:gap-2">
				{#each v.headChips as c (c.label)}<Chip label={c.label} tone={c.tone} md />{/each}
				<span class="text-[13px] text-white/50 lg:hidden">{v.subMobile}</span>
				<span class="ml-1 hidden text-[14px] text-white/50 tabular-nums lg:inline">{v.sub}</span>
			</div>
		</div>

		<div class="mt-5 grid gap-5 lg:grid-cols-[minmax(0,1fr)_420px] lg:items-start lg:gap-8">
			<div class="flex min-w-0 flex-col gap-3 lg:gap-3.5">
				{#if v.sideNote}<p class="rounded-[14px] border border-white/8 bg-white/4 px-4 py-[13px] text-[13.5px] leading-[1.5] font-semibold text-white/60 lg:hidden">{v.sideNote}</p>{/if}
				<section class="rounded-3xl border border-white/8 bg-white/3 p-[18px] lg:p-6">
					<h2 class="mb-3.5 text-[17px] font-extrabold tracking-[-0.01em]">상품 정보</h2>
					{#each v.info as r (r.k)}
						<div class="flex min-h-9 items-center justify-between gap-4 text-[14.5px] lg:min-h-[38px] lg:text-[15px]">
							<span class="text-white/60">{r.k}</span>
							<span class="text-right font-semibold tabular-nums {r.red ? 'text-danger-fg' : ''}">{r.v}</span>
						</div>
					{/each}
					<!-- 이벗 상품코드 — 재고 조회용(주문 등록은 위 상품코드로 나간다) -->
					{#if v.ebut}
						<div class="flex min-h-9 items-center justify-between gap-4 text-[14.5px] lg:min-h-[38px] lg:text-[15px]">
							<span class="text-white/60">이벗 상품코드</span>
							<span class="flex items-center gap-2 text-right font-semibold tabular-nums">
								{#if v.ebut.code}{v.ebut.code}{:else}<span class="text-[#ff9a66]">미입력</span>{/if}
								{#if v.ebut.canEdit}<button type="button" onclick={() => open('ebut')} class="h-6 rounded-[7px] border border-white/16 px-2 text-[11.5px] font-bold text-white/72 hover:border-white/40 hover:text-fg">{v.ebut.code ? '수정' : '입력'}</button>{/if}
							</span>
						</div>
					{/if}
				</section>

				{#if v.revNote}
					<div class="flex items-center gap-3 rounded-[14px] border border-accent/26 bg-accent/8 px-4 py-[13px] text-[13.5px] leading-[1.5] font-semibold text-[#ff9a66]">
						<span class="min-w-0 flex-1">{v.revNote}</span>
						<a href="/products/{v.id}/revision" class="flex h-9 shrink-0 items-center rounded-xl border border-white/10 bg-white/6 px-3 text-[13px] font-bold text-fg hover:brightness-110">수정 심사 열기</a>
					</div>
				{/if}

				{#if v.showLedger}
					{#if v.ledger}
						<section class="rounded-3xl border border-white/8 bg-white/3 p-[18px] lg:p-6">
							<div class="mb-3.5 flex flex-wrap items-center gap-2">
								<h2 class="text-[17px] font-extrabold tracking-[-0.01em]">제조금액 원장</h2>
								{#each v.ledger.chips as c (c.label)}<Chip label={c.label} tone={c.tone} md />{/each}
								<span class="hidden flex-1 lg:block"></span>
								{#if v.ledger.href}<a href={v.ledger.href} class="hidden h-9 items-center rounded-xl border border-white/10 bg-white/6 px-3 text-[13px] font-bold hover:brightness-110 lg:flex">원장 열기</a>{/if}
							</div>
							{#each v.ledger.rows as [k, val] (k)}
								<div class="flex min-h-9 items-center justify-between gap-4 text-[14.5px] lg:min-h-[38px] lg:text-[15px]"><span class="text-white/60">{k}</span><span class="font-semibold tabular-nums">{val}</span></div>
							{/each}
							<div class="mt-3 flex items-center gap-2.5">
								<span class="h-1.5 flex-1 overflow-hidden rounded-full bg-white/9"><span class="block h-full rounded-full bg-accent" style:width="{v.ledger.pct}%"></span></span>
								<span class="shrink-0 text-[12.5px] font-semibold text-white/60 tabular-nums">{v.ledger.barText}</span>
							</div>
							<!-- 모바일은 [원장 열기]를 막대 아래 오른쪽에 -->
							{#if v.ledger.href}
								<div class="mt-3 flex justify-end lg:hidden">
									<a href={v.ledger.href} class="flex h-9 items-center rounded-xl border border-white/10 bg-white/6 px-3 text-[13px] font-bold active:brightness-110">원장 열기</a>
								</div>
							{/if}
						</section>
					{:else}
						<div class="flex items-center gap-3 rounded-[14px] border border-danger/28 bg-danger/8 px-4 py-[13px] text-[13.5px] leading-[1.5] font-semibold text-danger-fg">
							<span class="min-w-0 flex-1">{v.noLedgerNote}</span>
							<button type="button" onclick={() => open('ledger')} class="flex h-9 shrink-0 items-center rounded-xl bg-accent px-3 text-[13px] font-bold text-bg hover:brightness-110">제조금액 입력</button>
						</div>
					{/if}
				{/if}

				{#if v.sent.length}
					<section class="rounded-3xl border border-white/8 bg-white/3 p-[18px] lg:p-6">
						<h2 class="mb-3.5 text-[17px] font-extrabold tracking-[-0.01em]">보낸 의견 {v.sent.length}개</h2>
						<ul class="flex flex-col gap-2.5">
							{#each v.sent as s, n (n)}
								<li class="rounded-xl bg-white/4 px-3.5 py-3"><p class="mb-1 text-[12.5px] font-bold text-[#ff9a66]">{s.h}</p><p class="text-[14px] leading-[1.55] text-white/85">{s.t}</p></li>
							{/each}
						</ul>
					</section>
				{/if}

				{#if v.log.length}
					<section class="rounded-3xl border border-white/8 bg-white/3 p-[18px] lg:p-6">
						<h2 class="mb-3.5 text-[17px] font-extrabold tracking-[-0.01em]">처리 이력</h2>
						<Timeline items={v.log} oldFirst who={false} />
					</section>
				{/if}

				<!-- 모바일 "관리" 칸 — 버튼은 맨 아래(시안 "MYR Admin") -->
				{#if v.can.stock || v.can.end}
					<div class="mt-2 flex flex-col gap-2 border-t border-white/8 pt-[18px] lg:hidden">
						<p class="text-[12.5px] font-bold text-white/45">관리</p>
						{@render manage(true)}
					</div>
				{/if}
			</div>

			<!-- 오른쪽 고정 패널 -->
			<aside class="sticky top-7 hidden flex-col gap-5 rounded-3xl border border-white/8 bg-white/3 p-6 lg:flex">
				<div>
					<h2 class="mb-3.5 text-[17px] font-extrabold tracking-[-0.01em]">상태</h2>
					{#each [['크리에이터', `${v.creator.name} ${v.creator.handle}`], ['채널', v.creator.channel]] as [k, val] (k)}
						<div class="flex min-h-9 items-center justify-between gap-4 text-[14.5px] lg:min-h-[38px] lg:text-[15px]"><span class="text-white/60">{k}</span><span class="font-semibold">{val}</span></div>
					{/each}
				</div>
				{#if v.sideNote}<p class="rounded-[14px] border border-white/8 bg-white/4 px-4 py-[13px] text-[13.5px] leading-[1.5] font-semibold text-white/60">{v.sideNote}</p>{/if}
				{#if v.can.stock || v.can.end}{@render manage(false)}{/if}
			</aside>
		</div>
	</div>

	{#if modal === 'stock'}
		<Modal title="재고 수정" desc="{v.name} · 지금 {v.stock ?? 0}개" ok="저장" onclose={() => (modal = null)} onok={saveStock}>
			<Field label="재고" hint="남은 재고를 이 숫자로 맞춰요 · 0으로 저장하면 샵에서 품절로 보여요">
				<input bind:value={stockIn} inputmode="numeric" class={INPUT} />
			</Field>
		</Modal>
	{:else if modal === 'ebut' && v.ebut}
		<Modal
			title="이벗 상품코드"
			desc={v.name}
			ok="저장"
			info={v.ebut.code && !/\S/.test(ebutIn) ? '비우고 저장하면 이벗 상품코드를 지워요 · 재고는 [재고 수정]으로 직접 넣어요' : v.ebut.info}
			disabled={!v.ebut.code && !/\S/.test(ebutIn)}
			onclose={() => (modal = null)}
			onok={saveEbut}
		>
			<Field label="이벗 상품코드" hint={v.ebut.code ? '영문 · 숫자 · - · _ 로 40자까지 · 비우면 지워요' : '영문 · 숫자 · - · _ 로 40자까지'}>
				<input bind:value={ebutIn} maxlength="40" autocomplete="off" placeholder="예: EB2048101" class={INPUT} />
			</Field>
		</Modal>
	{:else if modal === 'ledger' && ledgerForm}
		<LedgerAmountModal productId={id} form={ledgerForm.form} product={ledgerForm.product} creator={ledgerForm.creator} onclose={() => (modal = null)} ondone={() => invalidateAll()} />
	{/if}
{:else}
	<div class="px-5 py-20 text-center lg:pt-24">
		<p class="text-[17px] font-bold">상품을 찾을 수 없어요</p>
		<a href="/products" class="mt-3 inline-block text-[14px] font-bold text-accent">상품 목록으로</a>
	</div>
{/if}
