<script lang="ts">
	import { invalidateAll } from '$app/navigation';
	import { page } from '$app/state';
	import { COURIERS } from '@sellery/myr-core/ship-rules';
	import { claimBack, claimDetailView, claimFailText, claimModal, type Toast } from '$lib/claim-view';
	import { app } from '$lib/state.svelte';
	import { INPUT, TEXTAREA } from '$lib/ui';
	import ArmedButton from '$lib/components/ArmedButton.svelte';
	import Btn from '$lib/components/Btn.svelte';
	import DetailCard from '$lib/components/DetailCard.svelte';
	import DetailHead from '$lib/components/DetailHead.svelte';
	import Field from '$lib/components/Field.svelte';
	import InfoRow from '$lib/components/InfoRow.svelte';
	import Modal from '$lib/components/Modal.svelte';
	import Note from '$lib/components/Note.svelte';
	import Timeline from '$lib/components/Timeline.svelte';

	/** 교환 · 환불 요청 상세 — docs/myr-admin-screens.md §8-2 (시안 "MYR Admin PC" · "MYR Admin" CS 관리 · 2026-11-27).
	 *  왼쪽 고객 요청 · 사진 · 처리 메시지 · 주문 · 배송 · 타임라인 / 오른쪽 단계(운영 할 일까지) · 물류 대행사 처리(단계 · 회수 접수 · 운송장) · 안내 · 버튼.
	 *  회수 운송장 나옴(또는 직접 회수) → [택배 조회] [회수 완료] · 회수 신청 실패 → [회수 다시 신청] · 환불 실패 → [환불 다시] · 처리 대기 → [반려] [승인](운영 대행) ·
	 *  교환 이벗 발주 전(발주 예정 · 발주 실패) → [송장 직접 입력] · 직접 입력한 송장 → [송장 정정](0144 · 서버 reship_typable).
	 *  실데이터(0143 myr_app_admin_claim) — 버튼이 보이는 조건은 서버 상태(phase) · 처리는 /api/cs/claims/[code]/* (크리에이터 승인 · 샵 크론과 같은 공용 함수). 모바일은 오른쪽 패널이 본문 위로 */
	let { data } = $props();
	const id = $derived(page.params.id ?? '');
	const v = $derived(data.detail ? claimDetailView(data.detail) : null);
	const back = $derived(data.detail ? claimBack(data.detail.row.home_tab, page.url.searchParams.get('from'), page.url.searchParams.get('tab')) : { href: '/cs', label: '교환 · 환불 목록으로' });

	let modal = $state<'approve' | 'reject' | null>(null);
	// [송장 직접 입력] 창 — 택배사 고르기 + 운송장(주문 송장 입력 창과 같은 모양)
	let shipOpen = $state(false);
	let carrier = $state<string>(COURIERS[0]);
	let tracking = $state('');
	function openShip() {
		const b = v?.reship;
		carrier = b?.courier && (COURIERS as readonly string[]).includes(b.courier) ? b.courier : COURIERS[0];
		tracking = b?.trackingNo ?? '';
		shipOpen = true;
	}
	const def = $derived(modal && data.detail ? claimModal(data.detail, modal) : null);
	let pick = $state('');
	let msg = $state('');
	let busy = $state(false);
	const pickDesc = $derived(def?.options?.items.find((o) => o.id === pick)?.desc ?? '');

	function openModal(which: 'approve' | 'reject') {
		if (!data.detail) return;
		pick = claimModal(data.detail, which).options?.value ?? '';
		msg = '';
		modal = which;
	}

	type ApiOut = { ok?: boolean; code?: string; message?: string; toast?: Toast };
	/** 처리 API — 거절이면 문구(string)를 돌려준다(모달은 모달 안에 · 버튼은 토스트) · 되면 토스트 + 화면 새로 읽기 */
	async function call(action: 'decide' | 'collect' | 'pickup' | 'refund' | 'reship', body: Record<string, unknown> = {}): Promise<string | void> {
		if (busy) return;
		busy = true;
		try {
			const res = await fetch(`/api/cs/claims/${encodeURIComponent(id)}/${action}`, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body) }).catch(() => null);
			const r = (await res?.json().catch(() => null)) as ApiOut | null;
			if (!r?.ok) return r?.message ?? claimFailText(r?.code);
			if (r.toast) app.showToast(r.toast.text, r.toast.tone);
			await invalidateAll();
		} finally {
			busy = false;
		}
	}
	async function button(action: 'collect' | 'pickup' | 'refund', body: Record<string, unknown> = {}) {
		const err = await call(action, body);
		if (err) app.showToast(err, 'error');
	}
	async function saveShip() {
		const err = await call('reship', { courier: carrier, trackingNo: tracking });
		if (err) return err;
		shipOpen = false;
	}
	async function submit() {
		if (!modal) return;
		const err = await call('decide', modal === 'approve' ? { decision: 'approve', resolution: pick, message: msg } : { decision: 'reject', resolution: null, message: msg });
		if (err) return err;
		modal = null;
	}
	const PILL = 'h-[42px] rounded-xl border px-[15px] text-[13.5px] font-semibold transition-colors';
	const pillCls = (on: boolean) => `${PILL} ${on ? 'border-accent bg-accent/12 text-accent' : 'border-white/12 text-white/80 hover:border-white/35'}`;
	const DOT = { done: 'bg-white/45', now: 'bg-accent', todo: 'border border-white/25', fail: 'bg-danger' };
	const TXT = { done: 'text-white/75', now: 'font-bold text-fg', todo: 'text-white/40', fail: 'font-semibold text-danger-fg' };
</script>

<div class="animate-up-in px-5 pb-10 lg:mx-auto lg:max-w-[1240px] lg:px-10 lg:pt-7 lg:pb-14">
	{#if v}
		<DetailHead back={back.href} backLabel={back.label} title={v.title} thumb={v.thumb} />

		<div class="mt-5 grid gap-5 lg:mt-6 lg:grid-cols-[minmax(0,1fr)_420px] lg:items-start lg:gap-8">
			<div class="flex min-w-0 flex-col gap-3.5">
				<DetailCard title="고객 요청" chips={[v.request.chip]}>
					<p class="text-[15px] leading-[1.6] whitespace-pre-line text-white/85">{v.request.text}</p>
				</DetailCard>

				{#if v.photos.length}
					<DetailCard title={v.photosTitle}>
						<div class="flex flex-wrap gap-2.5">
							{#each v.photos as url, i (url)}
								<a href={url} target="_blank" rel="noopener noreferrer" class="block h-[104px] w-[104px] overflow-hidden rounded-xl bg-white/6">
									<img src={url} alt="고객 사진 {i + 1}" class="h-full w-full object-cover" loading="lazy" />
								</a>
							{/each}
						</div>
					</DetailCard>
				{/if}

				{#if v.message}
					<DetailCard title={v.message.title}>
						<p class="text-[15px] leading-[1.6] whitespace-pre-line text-white/85">{v.message.text}</p>
					</DetailCard>
				{/if}

				<DetailCard title="주문 · 배송">
					{#each v.order as r (r.k)}
						<InfoRow k={r.k}>
							{#if r.href}<a href={r.href} class="truncate hover:underline">{r.v}</a>{:else}<span class="truncate">{r.v}</span>{/if}
						</InfoRow>
					{/each}
				</DetailCard>

				<DetailCard title="타임라인">
					<Timeline items={v.timeline} />
				</DetailCard>
			</div>

			<!-- 오른쪽 고정 패널(PC) · 모바일은 본문 위 -->
			<aside class="flex flex-col gap-5 rounded-3xl border border-white/8 bg-white/3 p-5 max-lg:order-first lg:sticky lg:top-7 lg:p-6">
				<DetailCard plain title="단계" chips={v.stageChip ? [v.stageChip] : []}>
					{#each v.side as r (r.k)}
						<InfoRow k={r.k} tone={r.tone}>
							{#if r.href}<a href={r.href} class="truncate hover:underline">{r.v}</a>{:else}<span class="truncate">{r.v}</span>{/if}
						</InfoRow>
					{/each}
				</DetailCard>

				{#if v.logi}
					{@const b = v.logi}
					<div class="border-t border-white/8 pt-5">
						<DetailCard plain title="물류 대행사 처리" chips={[b.chip]}>
							<ol class="mb-3 flex flex-col gap-2">
								{#each b.steps as st (st.label)}
									<li class="flex items-center gap-2.5 text-[13.5px]">
										<span class="h-2.5 w-2.5 shrink-0 rounded-full {DOT[st.state]}" aria-hidden="true"></span>
										<span class="min-w-0 flex-1 {TXT[st.state]}">{st.label}</span>
										<span class="shrink-0 text-[12px] text-white/45 tabular-nums">{st.at}</span>
									</li>
								{/each}
							</ol>
							{#each b.rows as r (r.k)}
								<InfoRow k={r.k} tone={r.tone}><span class="truncate">{r.v}</span></InfoRow>
							{/each}
						</DetailCard>
					</div>
				{/if}

				{#each v.notes as n, i (i)}
					{#if n.lines}
						<div class="rounded-[14px] border border-danger/28 bg-danger/8 px-4 py-3">
							{#each n.lines as l (l)}
								<p class="flex gap-2 py-0.5 text-[13.5px] leading-[1.6] font-semibold text-danger-fg"><span class="shrink-0" aria-hidden="true">•</span><span>{l}</span></p>
							{/each}
						</div>
					{:else}
						<Note tone={n.tone} text={n.text ?? ''} />
					{/if}
				{/each}

				{#if v.action === 'collect' && v.armed}
					<div class="flex gap-2">
						{#if v.track}
							<div class="min-w-0 flex-1"><Btn kind="ghost" full onclick={() => window.open(v.track ?? '', '_blank', 'noopener')}>택배 조회</Btn></div>
						{/if}
						<div class="flex min-w-0 flex-[1.4]"><ArmedButton label={v.armed.label} sure={v.armed.sure} note={v.armed.note} disabled={busy} onconfirm={() => button('collect')} /></div>
					</div>
				{:else if v.action === 'retry'}
					<Btn kind="primary" full disabled={busy} onclick={() => button('pickup')}>회수 다시 신청</Btn>
				{:else if v.action === 'refund' && v.armed}
					<div class="flex"><ArmedButton label={v.armed.label} sure={v.armed.sure} note={v.armed.note} disabled={busy} onconfirm={() => button('refund')} /></div>
				{:else if v.action === 'decide'}
					<div class="flex gap-2">
						<button type="button" onclick={() => openModal('reject')} class="inline-flex h-11 min-w-0 flex-1 items-center justify-center rounded-xl border border-danger/28 bg-danger/10 px-4 text-[14px] font-bold whitespace-nowrap text-danger-fg transition hover:brightness-110">반려</button>
						<div class="min-w-0 flex-1"><Btn kind="primary" full onclick={() => openModal('approve')}>승인</Btn></div>
					</div>
				{/if}
				{#if v.reship}
					<!-- 예외 — 이벗이 아닌 곳에서 보냈을 때만(회색) -->
					<Btn kind="ghost" full disabled={busy} onclick={openShip}>{v.reship.label}</Btn>
				{/if}
				{#if v.noTrack}
					<!-- 회수 운송장이 끝내 안 나올 때 — 운영이 실물을 확인하고 넘긴다(서버 collect_mode no_tracking) -->
					<div class="flex"><ArmedButton label={v.noTrack.label} sure={v.noTrack.sure} note={v.noTrack.note} kind="danger" disabled={busy} onconfirm={() => button('collect', { noTracking: true })} /></div>
				{/if}
			</aside>
		</div>
	{:else}
		<DetailHead back="/cs" backLabel="교환 · 환불 목록으로" title="요청을 찾을 수 없어요" />
		<p class="mt-6 rounded-3xl border border-white/8 bg-white/3 px-5 py-14 text-center text-[14.5px] text-white/55">{id} 요청이 없어요 — 목록에서 다시 골라 주세요</p>
	{/if}
</div>

{#if shipOpen && v?.reship}
	<Modal title={v.reship.label} desc={v.title} ok={v.reship.fix ? '정정' : '송장 저장'} info={v.reship.info} disabled={!tracking.trim()} onclose={() => (shipOpen = false)} onok={saveShip}>
		<div class="flex flex-col gap-1.5">
			<span class="text-[13px] font-semibold text-white/80">택배사</span>
			<div class="flex flex-wrap gap-1.5" role="group" aria-label="택배사">
				{#each COURIERS as c (c)}
					<button type="button" aria-pressed={carrier === c} onclick={() => (carrier = c)} class={pillCls(carrier === c)}>{c}</button>
				{/each}
			</div>
		</div>
		<Field label="운송장">
			<input bind:value={tracking} inputmode="numeric" class="{INPUT} tabular-nums" placeholder="숫자만 입력(- 는 있어도 돼요)" />
		</Field>
	</Modal>
{/if}

{#if modal && def}
	<Modal
		title={def.title}
		desc={def.desc}
		info={def.info}
		ok={def.ok}
		sure={def.sure}
		sureInfo={modal === 'approve' ? def.sureInfo[pick] : def.sureInfo._}
		sureKind={modal === 'approve' ? 'primary' : 'danger'}
		danger={modal === 'reject'}
		disabled={modal === 'approve' ? !pick : !msg.trim()}
		onok={submit}
		onclose={() => (modal = null)}
	>
		{#if def.options}
			{@const opts = def.options}
			<div class="flex flex-col gap-[7px]">
				<span class="text-[13px] font-semibold text-white/80" id="cs-opts-label">{opts.label}</span>
				<div class="flex flex-wrap gap-1.5" role="group" aria-labelledby="cs-opts-label">
					{#each opts.items as it (it.id)}
						<button type="button" aria-pressed={pick === it.id} onclick={() => (pick = it.id)} class={pillCls(pick === it.id)}>{it.title}</button>
					{/each}
				</div>
				{#if pickDesc}<p class="text-[13px] leading-[1.45] font-semibold text-white/80">{pickDesc}</p>{/if}
				<p class="text-[12.5px] leading-[1.45] text-white/55">{opts.hint}</p>
			</div>
		{/if}
		<Field label={def.msg.label} count="{msg.length}/{def.msg.max}">
			<textarea bind:value={msg} rows="4" maxlength={def.msg.max} placeholder={def.msg.ph} class={TEXTAREA}></textarea>
		</Field>
	</Modal>
{/if}
