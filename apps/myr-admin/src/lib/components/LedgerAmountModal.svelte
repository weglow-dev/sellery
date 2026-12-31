<script lang="ts">
	import { commaDigits, ledgerAddDoneMessage, ledgerMessage, type LedgerAddDone } from '$lib/ledger-actions';
	import { amountModalView, type AdminLedgerForm } from '$lib/ledger-view';
	import { app } from '$lib/state.svelte';
	import { INPUT } from '$lib/ui';
	import Field from './Field.svelte';
	import Modal from './Modal.svelte';

	/** [제조금액 입력](원장 없음 · 보류 확정) · [제조 차수 추가] — 같은 창(시안 ledNew · ledAdd · docs/myr-admin-screens.md §10-1).
	 *  금액은 적는 대로 천 단위 쉼표. 제목 · 안내 · 버튼 이름은 서버 값(form — lib/ledger-view.ts amountModalView).
	 *  저장은 서버(/api/ledgers/[id]/add · 0147) — 금액 범위 · 보증금 · 보류 확정은 서버가 정하고, 거절 문구는 Modal 이 버튼 위에 보여 준다 */
	let { productId, form, product, creator, onclose, ondone }: { productId: string; form: AdminLedgerForm; product: string; creator: string; onclose: () => void; ondone?: () => void } = $props();

	let amountIn = $state('');
	let noteIn = $state('');
	const m = $derived(amountModalView(form, { product, creator }));

	async function save() {
		const res = await fetch(`/api/ledgers/${productId}/add`, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ amount: amountIn, note: noteIn }) }).catch(() => null);
		if (!res) return '네트워크 오류예요 · 잠시 후 다시 시도해 주세요';
		const r = (await res.json().catch(() => null)) as ({ ok?: boolean; code?: string; message?: string } & Partial<LedgerAddDone>) | null;
		if (!res.ok || !r?.ok) return r?.message ?? ledgerMessage(r?.code);
		app.showToast(ledgerAddDoneMessage(r as LedgerAddDone));
		onclose();
		ondone?.();
	}
</script>

<Modal title={m.title} desc={m.desc} ok={m.ok} info={m.info} infoTone="grey" disabled={!amountIn} {onclose} onok={save}>
	<Field label="제조금액" hint={m.hint}>
		<div class="relative">
			<span class="pointer-events-none absolute top-1/2 left-4 -translate-y-1/2 text-[15px] font-bold text-white/55">₩</span>
			<input value={amountIn} oninput={(e) => (amountIn = commaDigits(e.currentTarget.value))} inputmode="numeric" placeholder="예: 400,000" class="{INPUT} pl-9 font-bold tabular-nums" />
		</div>
	</Field>
	<Field label="메모 (선택)">
		<input bind:value={noteIn} maxlength={m.noteMax} placeholder="예: 초도 2,000포" class={INPUT} />
	</Field>
</Modal>
