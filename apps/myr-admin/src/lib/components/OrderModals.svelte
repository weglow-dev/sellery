<script module lang="ts">
	/** 주문 동작 창을 여는 곳 — 주문 상세 화면에 <OrderModals v={…} /> 하나.
	 *  ship = 송장 입력(운영이 직접) · fix = 송장 정정 · delivered = 배송 완료 기록 · refund = 예외 환불(0145) */
	export type OrderModalKind = 'ship' | 'fix' | 'delivered' | 'refund';
	class OrderModal {
		open = $state<OrderModalKind | null>(null);
		show(kind: OrderModalKind) {
			this.open = kind;
		}
		close() {
			this.open = null;
		}
	}
	export const orderModal = new OrderModal();
</script>

<script lang="ts">
	import { untrack } from 'svelte';
	import { invalidateAll } from '$app/navigation';
	import { COURIERS } from '@sellery/myr-core/ship-rules';
	import { charLength, cleanText } from '@sellery/myr-core/text';
	import { deliverFailText, exceptionRefundFailText, exceptionRefundToast, kstToday, type OrderDetailView } from '$lib/order-view';
	import { app } from '$lib/state.svelte';
	import { INPUT } from '$lib/ui';
	import Field from './Field.svelte';
	import Modal from './Modal.svelte';

	/** 주문 동작 창(§6-2 · §6-4 · 시안 2026-11-26) — 송장 입력/정정(택배사 고르기 + 운송장) · 배송 완료(실제 배송일 · 자동으로 끝나지 않는 주문만) · 예외 환불(사유 · 0145).
	 *  서버(0134 /api/orders/[code]/ship · /deliver)가 허용 · 형식 · 날짜를 최종 판정 — 거절이면 창 안에 문구를 보여 주고 닫지 않는다. 성공하면 상세를 다시 읽는다 */
	let { v }: { v: OrderDetailView } = $props();
	const m = $derived(orderModal.open);
	const box = $derived(v.ship[0] ?? null);
	// 정정은 고른 상자 하나 — 송장 칸 상자 그대로(같은 순서). 고른 상자의 송장을 서버로 보내 그 송장을 단 줄만 바꾼다(0134 fix from)
	let pick = $state(0);
	const fixBox = $derived(v.fixBoxes[pick] ?? v.fixBoxes[0] ?? null);
	function choose(n: number) {
		pick = n;
		const b = v.fixBoxes[n];
		if (!b) return;
		carrier = (COURIERS as readonly string[]).includes(b.carrier) ? b.carrier : COURIERS[0];
		tracking = b.tracking;
	}

	let carrier = $state<string>(COURIERS[0]);
	let tracking = $state('');
	let date = $state('');
	let reason = $state('');
	// 사유 글자 수 — 서버로 갈 한 줄 기준(입력 형식 규칙 · 최종 판정은 서버 parseExceptionRefundReason · myr_app_admin_order_refund_check)
	const reasonLen = $derived(charLength(cleanText(reason)));

	$effect(() => {
		if (!m) return;
		untrack(() => {
			carrier = COURIERS[0];
			tracking = '';
			date = kstToday();
			reason = '';
			if (m === 'fix') choose(0);
		});
	});

	async function post(path: string, body: Record<string, unknown>): Promise<{ ok: boolean; already?: boolean; code?: string; message?: string; shippedAt?: string | null }> {
		try {
			const r = await fetch(`/api/orders/${encodeURIComponent(v.code)}/${path}`, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body) });
			return await r.json();
		} catch {
			return { ok: false, message: '잠시 후 다시 시도해주세요' };
		}
	}
	async function finish(msg: string) {
		orderModal.close();
		app.showToast(msg);
		await invalidateAll();
	}
	async function saveShip(): Promise<string | void> {
		const r = await post('ship', m === 'fix' ? { mode: 'fix', from: fixBox?.tracking, courier: carrier, trackingNo: tracking } : { mode: 'ship', courier: carrier, trackingNo: tracking });
		if (!r.ok) return r.message ?? '잠시 후 다시 시도해주세요';
		await finish(r.already ? '이미 같은 송장이에요' : m === 'fix' ? '송장을 정정했어요 · 고객에게 바뀐 운송장으로 알렸어요' : '송장을 저장했어요 · 배송 중으로 바뀌었어요');
	}
	async function saveDelivered(): Promise<string | void> {
		const r = await post('deliver', { date });
		if (!r.ok) return deliverFailText(r);
		await finish(r.already ? '이미 배송 완료로 기록된 주문이에요' : `${v.title}을 배송 완료로 기록했어요`);
	}
	async function saveRefund(): Promise<string | void> {
		const r = (await post('refund', { reason })) as { ok: boolean; already?: boolean; amount?: number; ebutWaiting?: number; code?: string; message?: string; max?: number };
		if (!r.ok) return r.message ?? exceptionRefundFailText(r);
		await finish(exceptionRefundToast(v.title, { already: !!r.already, amount: r.amount ?? 0, ebutWaiting: r.ebutWaiting ?? 0 }));
	}
	const close = () => orderModal.close();
</script>

{#if m === 'ship' || m === 'fix'}
	<Modal
		title={m === 'fix' ? '송장 정정' : '송장 입력'}
		desc="{v.title} · {v.recipient[0].masked}"
		ok={m === 'fix' ? '정정' : '송장 저장'}
		info={m === 'fix' ? '정정하면 고객에게 바뀐 운송장으로 다시 알려요' : '운영이 직접 등록하는 송장이에요 · 아직 안 보낸 상품만 이 송장으로 배송 중이 돼요'}
		disabled={!tracking.trim()}
		onclose={close}
		onok={saveShip}
	>
		{#if m === 'fix' && v.fixBoxes.length > 1}
			<div class="flex flex-col gap-1.5">
				<span class="text-[13px] font-semibold text-white/80">고칠 상자</span>
				<div class="flex flex-wrap gap-1.5" role="group" aria-label="고칠 상자">
					{#each v.fixBoxes as b, n (b.tracking)}
						{@const on = pick === n}
						<button type="button" aria-pressed={on} onclick={() => choose(n)} class="flex min-h-[52px] flex-col items-start justify-center rounded-xl border px-[15px] py-1.5 text-left transition-colors {on ? 'border-white/22 bg-[#2a2c33] text-fg' : 'border-white/10 text-white/60 hover:border-white/25 hover:text-white/85'}">
							<span class="text-[13.5px] font-semibold tabular-nums">{b.carrier} {b.tracking}</span>
							<span class="text-[12px] {on ? 'text-white/60' : 'text-white/45'}">{b.names}</span>
						</button>
					{/each}
				</div>
			</div>
		{:else if m === 'fix' && fixBox}
			<div class="flex items-center justify-between gap-3 text-[14px]">
				<span class="font-semibold text-white/80">고칠 송장</span>
				<span class="tabular-nums">{fixBox.carrier} {fixBox.tracking}</span>
			</div>
		{/if}
		{#if v.ebutNote && m === 'ship'}
			<p class="rounded-xl border border-[#ff9a66]/28 bg-[#ff9a66]/10 px-3.5 py-3 text-[13px] leading-[1.45] font-semibold text-[#ffb38a]">{v.ebutNote}</p>
		{/if}
		<div class="flex flex-col gap-1.5">
			<span class="text-[13px] font-semibold text-white/80">택배사</span>
			<div class="flex flex-wrap gap-1.5" role="group" aria-label="택배사">
				{#each COURIERS as c (c)}
					{@const on = carrier === c}
					<button type="button" aria-pressed={on} onclick={() => (carrier = c)} class="h-[42px] rounded-xl border px-[15px] text-[13.5px] font-semibold transition-colors {on ? 'border-white/22 bg-[#2a2c33] text-fg' : 'border-white/10 text-white/60 hover:border-white/25 hover:text-white/85'}">{c}</button>
				{/each}
			</div>
		</div>
		<Field label="운송장">
			<input bind:value={tracking} inputmode="numeric" class="{INPUT} tabular-nums" placeholder="숫자만 입력(- 는 있어도 돼요)" />
		</Field>
	</Modal>
{:else if m === 'delivered'}
	<Modal title="배송 완료" desc={box ? `${v.title} · ${box.carrier} ${box.tracking}` : v.title} ok="배송 완료로 기록" info="배송 완료로 기록하면 이 주문이 그달 정산에 들어가요" disabled={!date} onclose={close} onok={saveDelivered}>
		<Field label="실제 배송일" hint="택배 조회에서 확인한 날짜를 적어 주세요">
			<input type="date" bind:value={date} max={kstToday()} class={INPUT} />
		</Field>
		<ul class="flex flex-col gap-1 text-[13px] leading-[1.5] text-white/60">
			<li class="flex gap-2"><span class="shrink-0 text-white/40" aria-hidden="true">•</span>택배사가 배송 완료를 알려 주거나 발송 10일이 지나면 자동으로 배송 완료돼요</li>
			<li class="flex gap-2"><span class="shrink-0 text-white/40" aria-hidden="true">•</span>배송 완료 예외처럼 자동으로 끝나지 않는 주문만 택배 조회 후 기록해 주세요</li>
		</ul>
	</Modal>
{:else if m === 'refund' && v.exceptionRefund}
	<!-- 예외 환불(시안 §6-2) — 사유 필수 · 빨간 안내 · 한 번 더 확인(금액은 서버 refund.amount — 실제 환불과 같은 precheck) · 이벗 발주 안내(시안에 없음 · 2026-12-30) -->
	<Modal
		title="예외 환불"
		desc="{v.title} · {v.recipient[0].masked}"
		ok="환불"
		info="교환 · 환불 요청 없이 운영이 바로 환불해요"
		infoTone="red"
		sure="정말 환불하기"
		sureInfo={v.exceptionRefund.amountText ? `정말 환불할까요? 결제 수단으로 ${v.exceptionRefund.amountText}이 바로 환불돼요` : '정말 환불할까요? 결제 수단으로 바로 환불돼요'}
		danger
		disabled={reasonLen < 1 || reasonLen > v.exceptionRefund.reasonMax}
		onclose={close}
		onok={saveRefund}
	>
		<Field label="환불 사유" count="{reasonLen} / {v.exceptionRefund.reasonMax}" hint="고객 환불 메일과 크리에이터 환불 메일에도 이 사유가 그대로 보여요" hintRed={reasonLen > v.exceptionRefund.reasonMax}>
			<textarea bind:value={reason} rows="3" class="{INPUT} h-auto resize-none py-3 leading-[1.5]" placeholder="고객에게 보여도 되는 말로 적어 주세요"></textarea>
		</Field>
		<!-- 이벗에 이미 발주된 줄이 있을 때만(서버 refund.ebut_waiting) — 환불해도 이벗 주문은 그대로라 운영이 이벗 관리자에서 취소한다 -->
		{#if v.exceptionRefund.ebutNote}<p class="rounded-xl bg-accent/8 px-3.5 py-3 text-[13px] leading-[1.55] font-semibold text-[#ff9a66]">{v.exceptionRefund.ebutNote}</p>{/if}
	</Modal>
{/if}
