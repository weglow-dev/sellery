<script lang="ts">
	import { goto } from '$app/navigation';
	import { won } from '$lib/format';
	import { TODAY, server } from '$lib/mock/server.svelte';
	import type { Tone } from '$lib/mock/types';
	import { payModal } from '$lib/pay-modal.svelte';
	import { app } from '$lib/state.svelte';
	import { NOTE_CLS } from '$lib/tone';
	import { INPUT, TEXTAREA } from '$lib/ui';
	import Field from './Field.svelte';
	import KV from './KV.svelte';
	import Modal from './Modal.svelte';

	/** 지급 건 동작 창(시안 payDone · payQuery · payQueryDone · payResend · payHold · payRelease — §11-1 ~ §11-3).
	 *  레이아웃에 하나만 두고 payModal.show(동작, id) 로 연다. 결과 · 거절 문구는 서버(목) 값 */
	const m = $derived(payModal.open);
	const p = $derived(m ? server.payouts.find((x) => x.id === m.id) : undefined);

	let memo = $state('');
	let date = $state(TODAY);
	let typed = $state('');
	$effect(() => {
		if (m) {
			memo = '';
			date = TODAY;
			typed = '';
		}
	});
	const sent = $derived(Number(typed.replace(/\D/g, '')) || 0);
	const fmt = (s: string) => {
		const n = s.replace(/\D/g, '');
		return n ? Number(n).toLocaleString('ko-KR') : '';
	};
	const C: Record<string, string> = { ...NOTE_CLS, plain: 'text-fg' };

	function done(msg: string) {
		app.showToast(msg);
		payModal.close();
	}
	const close = () => payModal.close();
</script>

{#snippet rows(list: { k: string; v: string; tone?: Tone }[])}
	<div class="rounded-2xl bg-white/4 px-4 py-1">
		{#each list as r (r.k)}<KV k={r.k}><span class={C[r.tone ?? 'plain']}>{r.v}</span></KV>{/each}
	</div>
{/snippet}

{#if p && m?.action === 'record'}
	<Modal
		title="지급 완료 기록"
		desc="지급대행에서 나간 걸 확인했거나 직접 이체했을 때 써요"
		ok="기록하기"
		info="기록하면 크리에이터 화면에 바로 지급 완료로 보여요"
		disabled={!date || !sent || sent !== p.amount}
		onclose={close}
		onok={() => {
			const r = server.recordPaid(p.id, date, sent);
			if (!r.ok) return r.msg;
			done(r.msg);
		}}
	>
		{@render rows([
			{ k: '크리에이터', v: `${p.name} ${p.handle}` },
			{ k: '지급 건 금액', v: won(p.amount) },
			{ k: '받는 계좌', v: p.account }
		])}
		<div class="grid grid-cols-2 gap-2.5">
			<Field label="이체한 날"><input type="date" bind:value={date} max={TODAY} class="{INPUT} [color-scheme:dark]" /></Field>
			<Field label="보낸 금액 확인"><input inputmode="numeric" value={typed} oninput={(e) => (typed = fmt(e.currentTarget.value))} class="{INPUT} tabular-nums" placeholder="예: {p.amount.toLocaleString('ko-KR')}" /></Field>
		</div>
		{#if sent && sent !== p.amount}<p class="text-[13px] font-semibold text-danger-fg" role="alert">{server.recordDiff(p.id)}</p>{/if}
	</Modal>
{:else if p && m?.action === 'query'}
	{@const q = server.queryInfo(p.id)}
	<Modal title={q.title} desc={q.desc} ok="결과 조회" info={q.info} onclose={close} onok={() => payModal.done(p.id, server.query(p.id))}>
		{@render rows(q.rows)}
		{#if q.warn}<p class="rounded-xl bg-danger/10 px-3.5 py-3 text-[13px] leading-[1.55] font-semibold text-danger-fg">{q.warn}</p>{/if}
	</Modal>
{:else if p && m?.action === 'queryDone'}
	{@const r = server.queryDone(p.id, m.res)}
	<Modal
		title={r.title}
		desc={r.desc}
		ok="지급 건 보기"
		info={r.info}
		onclose={close}
		onok={() => {
			payModal.close();
			goto(`/payouts/${p.id}`);
		}}
	>
		{@render rows(r.rows)}
	</Modal>
{:else if p && m?.action === 'resend'}
	<Modal
		title="다시 보내기"
		desc="{p.name} · {won(p.amount)}"
		ok="다시 보내기"
		sure="정말 다시 보내기"
		sureKind="primary"
		sureInfo="{p.name}에게 {won(p.amount)}을 지금 다시 보낼까요?"
		info="{p.fail?.safe ? '토스에 접수되지 않은 요청이라 다시 보내도 두 번 지급되지 않아요' : '원인을 해결한 뒤에 눌러 주세요'} · 영업일 08:00~15:00에만 보낼 수 있어요 · 누르면 바로 송금 중으로 바뀌어요"
		onclose={close}
		onok={() => {
			const r = server.resend(p.id);
			if (!r.ok) return r.msg;
			done(r.msg);
		}}
	>
		{@render rows([
			{ k: '실패 사유', v: p.fail?.why ?? '—', tone: 'red' },
			{ k: '지급 가능 잔액', v: server.schedule.availableText },
			{ k: '계좌', v: p.account }
		])}
	</Modal>
{:else if p && m?.action === 'hold'}
	<Modal title="운영 보류" desc="{p.name} · {won(p.amount)}" ok="보류하기" info="크리에이터에게는 &quot;운영팀 확인 중&quot;으로만 보여요 · 메모는 운영만 봐요" disabled={!memo.trim()} onclose={close} onok={() => done(server.hold(p.id, memo.trim()))}>
		<Field label="메모" count="{memo.length}/100">
			<textarea bind:value={memo} maxlength="100" rows="3" class={TEXTAREA} placeholder="왜 보류하는지 적어 주세요"></textarea>
		</Field>
	</Modal>
{:else if p && m?.action === 'release'}
	<Modal title="보류 해제" desc="{p.name} · {won(p.amount)}" ok="보류 해제" info={p.releaseLeft ?? ''} onclose={close} onok={() => done(server.release(p.id))}>
		{#if p.opsHold}
			{@render rows([
				{ k: '보류 메모', v: p.opsHold.memo },
				{ k: '보류한 때', v: p.opsHold.by }
			])}
		{/if}
	</Modal>
{/if}
