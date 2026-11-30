<script module lang="ts">
	/** 세금계산서 동작 창을 여는 곳 — 세금계산서 목록 · 세금계산서 상세 · 지급 건 상세 어디서든 같은 창(화면마다 <TaxModals /> 하나).
	 *  confirm = 수취 확인 · redo = 다시 제출 요청(사유 필수) */
	export type TaxModalKind = 'confirm' | 'redo';
	class TaxModal {
		open = $state<{ kind: TaxModalKind; id: string } | null>(null);
		show(kind: TaxModalKind, id: string) {
			this.open = { kind, id };
		}
		close() {
			this.open = null;
		}
	}
	export const taxModal = new TaxModal();
</script>

<script lang="ts">
	import { won } from '$lib/format';
	import { server } from '$lib/mock/server.svelte';
	import { app } from '$lib/state.svelte';
	import { TEXTAREA } from '$lib/ui';
	import Field from './Field.svelte';
	import KV from './KV.svelte';
	import Modal from './Modal.svelte';

	/** 세금계산서 동작 창(§12) — 확인 안내 · 거절 이유 · 결과 문구는 서버(목) 값 */
	const m = $derived(taxModal.open);
	const t = $derived(m ? server.taxes.find((x) => x.id === m.id) : undefined);
	let why = $state('');
	$effect(() => {
		if (m) why = '';
	});
	function done(msg: string) {
		app.showToast(msg);
		taxModal.close();
	}
</script>

{#if t && m?.kind === 'confirm'}
	<Modal title="수취 확인" desc="{t.name} · {t.firm} · {t.month}" ok="수취 확인" info={t.confirmNote ?? ''} infoTone={t.confirmNoteTone} onclose={() => taxModal.close()} onok={() => done(server.confirmTax(t.id))}>
		<div class="rounded-2xl bg-white/4 px-4 py-1">
			<KV k="합계" strong><span class="text-accent tabular-nums">{won(t.total)}</span></KV>
			<KV k="공급가액 · 세액"><span class="tabular-nums">{won(t.supply)} · {won(t.vat)}</span></KV>
			<KV k="작성일자">{t.writeDate}</KV>
			<KV k="승인번호"><span class="font-mono text-[13px]">{t.approvalNo}</span></KV>
		</div>
	</Modal>
{:else if t && m?.kind === 'redo'}
	<Modal
		title="다시 제출 요청"
		desc="{t.name} · {t.firm} · {t.month}"
		ok="다시 제출 요청"
		info="크리에이터 정산 화면에 사유와 함께 보여요{t.status === 'ok' ? ' · 확인 완료를 되돌려 지급 보류로 바뀌어요' : ''}"
		disabled={!why.trim()}
		onclose={() => taxModal.close()}
		onok={() => done(server.redoTax(t.id, why.trim()))}
	>
		<Field label="사유(필수)" count="{why.length}/100">
			<textarea bind:value={why} maxlength="100" rows="3" class={TEXTAREA} placeholder={t.blocked ? '예: 정산 뒤 환불로 합계가 바뀌었어요 — 새 합계로 다시 발행해 주세요' : '예: 승인번호가 홈택스에서 조회되지 않아요'}></textarea>
		</Field>
	</Modal>
{/if}
