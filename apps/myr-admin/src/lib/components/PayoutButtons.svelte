<script lang="ts">
	import { goto } from '$app/navigation';
	import type { PayoutAction, PayoutView } from '$lib/mock/types';
	import { payModal } from '$lib/pay-modal.svelte';
	import Btn from './Btn.svelte';
	import PanelBtn from './PanelBtn.svelte';

	/** 지급 건 버튼(시안 payActs) — 어떤 버튼이 보일지는 서버 값 actions. 목록 줄은 40px(Btn sm) · 상세 패널은 52px(panel · PanelBtn).
	 *  지급 완료 기록 · 다시 보내기 = 주황 · 결과 조회 · 운영 보류 · 크리에이터 열기 = 테두리 · 보류 해제 = 옅은 배경 */
	let { p, full = false, panel = false }: { p: PayoutView; full?: boolean; panel?: boolean } = $props();

	const LABEL: Record<PayoutAction, string> = {
		record: '지급 완료 기록',
		resend: '다시 보내기',
		query: '결과 조회',
		hold: '운영 보류',
		release: '보류 해제',
		openCreator: '크리에이터 열기'
	};
	const KIND: Record<PayoutAction, 'primary' | 'line' | 'ghost'> = { record: 'primary', resend: 'primary', query: 'line', hold: 'line', release: 'ghost', openCreator: 'line' };

	function run(a: PayoutAction) {
		if (a === 'openCreator') goto(`/creators/${p.creatorId}`);
		else payModal.show(a, p.id);
	}
</script>

{#each p.actions as a (a)}
	{#if panel}
		<PanelBtn tone={KIND[a]} onclick={() => run(a)}>{LABEL[a]}</PanelBtn>
	{:else}
		<div class={full ? 'min-w-0 flex-1' : ''}>
			<Btn kind={KIND[a]} sm {full} onclick={() => run(a)}>{LABEL[a]}</Btn>
		</div>
	{/if}
{/each}
