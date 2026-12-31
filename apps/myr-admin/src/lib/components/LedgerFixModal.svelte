<script lang="ts">
	import { commaDigits, fixChanges, ledgerFixDoneMessage, ledgerMessage, type LedgerFixDone } from '$lib/ledger-actions';
	import { app } from '$lib/state.svelte';
	import { INPUT } from '$lib/ui';
	import Field from './Field.svelte';
	import Modal from './Modal.svelte';

	/** [정정] 창(시안 ledFix · docs/myr-admin-screens.md §10-1) — 차수 칩(서버 can_fix 인 차수 · 마지막이 기본) · 제조금액 · 메모(고른 차수의 지금 값으로 채움) · 한 번 더 확인.
	 *  저장은 서버(/api/ledgers/[id]/fix · 0147) — 금액을 바꾸면 잘못된 차수는 무효로 남기고 새 차수 · 메모만 바꾸면 그 차수의 메모만.
	 *  보증금 · 남은 제조금액은 화면에서 계산하지 않는다(저장 응답의 값으로 알린다) */
	type Round = { seq: number; n: string; amount: number; note: string };
	let { productId, product, creator, rounds, noteMax, onclose, ondone }: { productId: string; product: string; creator: string; rounds: Round[]; noteMax: number; onclose: () => void; ondone?: () => void } = $props();

	const last = () => rounds[rounds.length - 1] ?? null;
	let seq = $state(last()?.seq ?? 0);
	let amountIn = $state(last() ? last()!.amount.toLocaleString('ko-KR') : '');
	let noteIn = $state(last()?.note ?? '');
	const chosen = $derived(rounds.find((r) => r.seq === seq) ?? null);
	const changes = $derived(fixChanges(chosen, amountIn, noteIn));
	const pick = (r: Round) => {
		seq = r.seq;
		amountIn = r.amount.toLocaleString('ko-KR');
		noteIn = r.note;
	};

	async function save() {
		const res = await fetch(`/api/ledgers/${productId}/fix`, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ seq, amount: amountIn, note: noteIn }) }).catch(() => null);
		if (!res) return '네트워크 오류예요 · 잠시 후 다시 시도해 주세요';
		const r = (await res.json().catch(() => null)) as ({ ok?: boolean; code?: string; message?: string } & Partial<LedgerFixDone>) | null;
		if (!res.ok || !r?.ok) return r?.message ?? ledgerMessage(r?.code);
		app.showToast(ledgerFixDoneMessage(r as LedgerFixDone));
		onclose();
		ondone?.();
	}
</script>

<Modal
	title="정정"
	desc="{product} · {creator}"
	ok="정정"
	sure="정말 정정하기"
	sureKind="primary"
	sureInfo={chosen && changes.length ? `${chosen.n} · ${changes.join(' · ')}` : undefined}
	info="금액을 정정하면 잘못된 차수는 무효로 남고 새 차수가 생겨요 · 보증금과 남은 제조금액을 다시 계산해요"
	infoTone="grey"
	disabled={!chosen || !amountIn || !changes.length}
	{onclose}
	onok={save}
>
	<div class="flex flex-col gap-1.5">
		<p class="text-[13px] font-semibold text-white/80">차수</p>
		<div class="flex flex-wrap gap-1.5" role="radiogroup" aria-label="차수">
			{#each rounds as r (r.seq)}
				<button type="button" role="radio" aria-checked={seq === r.seq} onclick={() => pick(r)} class="h-[42px] rounded-xl border px-[15px] text-[13.5px] font-semibold transition-colors {seq === r.seq ? 'border-accent bg-accent/12 text-accent' : 'border-white/12 text-white/70 hover:border-white/30'}">{r.n}</button>
			{/each}
		</div>
	</div>
	<Field label="제조금액" hint="보증금은 서버가 다시 계산해요 · 이미 상계한 금액보다 작게는 고칠 수 없어요">
		<div class="relative">
			<span class="pointer-events-none absolute top-1/2 left-4 -translate-y-1/2 text-[15px] font-bold text-white/55">₩</span>
			<input value={amountIn} oninput={(e) => (amountIn = commaDigits(e.currentTarget.value))} inputmode="numeric" class="{INPUT} pl-9 font-bold tabular-nums" />
		</div>
	</Field>
	<Field label="메모">
		<input bind:value={noteIn} maxlength={noteMax} placeholder="예: 초도 2,000포" class={INPUT} />
	</Field>
</Modal>
