<script lang="ts">
	import { goto, invalidateAll } from '$app/navigation';
	import {
		accountLine,
		creatorDetailView,
		RESTORE_INFO,
		SETTLE_NOTE_MAX,
		settleCheckMessage,
		settleDoneText,
		settleNoteError,
		STOP_INFO,
		STOP_SURE,
		stopDoneText,
		stopMessage,
		stopNoteError,
		type RevealKind
	} from '$lib/creator-view';
	import { app } from '$lib/state.svelte';
	import { TEXTAREA } from '$lib/ui';
	import Avatar from '$lib/components/Avatar.svelte';
	import Chip from '$lib/components/Chip.svelte';
	import DetailCard from '$lib/components/DetailCard.svelte';
	import Icon from '$lib/components/Icon.svelte';
	import InfoRow from '$lib/components/InfoRow.svelte';
	import MaskValue from '$lib/components/MaskValue.svelte';
	import Modal from '$lib/components/Modal.svelte';
	import Note from '$lib/components/Note.svelte';
	import PanelBtn from '$lib/components/PanelBtn.svelte';
	import Timeline from '$lib/components/Timeline.svelte';

	/** 크리에이터 상세 — docs/myr-admin-screens.md §5-3 (시안 "MYR Admin PC" · "MYR Admin" 크리에이터 상세 · 2026-11-25).
	 *  머리(뒤로 · 아바타 · 이름 · 활성/정지 · 사업자 정보 · 토스 칩) · 왼쪽 기본 정보 · 사업자 · 정산 정보 · 토스 지급대행 · 상품 · 활동
	 *  / 오른쪽(판매 중 상품 · 안내 · [다시 입력 요청] [확인 완료] · [파트너팀 톡 열기] · [정지]/[복구]).
	 *  읽기는 실데이터(0135 myr_app_admin_creator · 글자는 lib/creator-view.ts) · 버튼은 서버 can 그대로.
	 *  [확인 완료] · [다시 입력 요청](사유) 창 → 0136 /api/creators/[id]/settle(화면에 띄운 제출 시각을 같이 · 성공하면 다시 읽는다).
	 *  [정지](사유 · 한 번 더 확인) · [복구] 창 → 0137 /api/creators/[id]/stop · 정지 중이면 머리 아래 정지 안내(언제 · 사유 · 처리한 쪽은 늘 "운영" — 서버 stop_info 는 처리자를 돌려주지 않는다 · 운영자 id 는 처리 기록에만).
	 *  지급 이력은 지급 단계에서 · 추가 인증 안내는 정해지면. 연락처 · 사업자등록번호 · 정산 계좌 [보기]는 서버가 열람 기록을 남긴다 */
	let { data } = $props();
	const v = $derived(data.detail ? creatorDetailView(data.detail) : null);

	/** 정지 · 복구 창 — 서버(0137)가 허용 · 사유를 최종 판정 · 거절이면 창 안에 문구 */
	let stopModal = $state<'stop' | 'restore' | null>(null);
	let stopNote = $state('');
	const openStop = (m: 'stop' | 'restore') => () => ((stopNote = ''), (stopModal = m));
	async function saveStop(): Promise<string | void> {
		if (!v || !stopModal) return;
		if (stopModal === 'stop') {
			const bad = stopNoteError(stopNote);
			if (bad) return bad;
		}
		let r: { ok: boolean; code?: string; message?: string; stopped?: boolean };
		try {
			const res = await fetch(`/api/creators/${v.id}/stop`, {
				method: 'POST',
				headers: { 'content-type': 'application/json' },
				body: JSON.stringify({ action: stopModal, note: stopModal === 'stop' ? stopNote : undefined })
			});
			r = await res.json();
		} catch {
			return stopMessage(undefined);
		}
		if (!r.ok) return r.message ?? stopMessage(r.code);
		stopModal = null;
		app.showToast(stopDoneText(!!r.stopped));
		await invalidateAll();
	}

	/** 확인 완료 · 다시 입력 요청 창 — 서버(0136)가 허용 · 제출 시각 · 사유를 최종 판정 · 거절이면 창 안에 문구 */
	let settleModal = $state<'verify' | 'reject' | null>(null);
	let note = $state('');
	const openSettle = (m: 'verify' | 'reject') => () => ((note = ''), (settleModal = m));
	async function saveSettle(): Promise<string | void> {
		if (!v || !settleModal) return;
		if (settleModal === 'reject') {
			const bad = settleNoteError(note);
			if (bad) return bad;
		}
		let r: { ok: boolean; code?: string; message?: string; status?: string; toss?: string };
		try {
			const res = await fetch(`/api/creators/${v.id}/settle`, {
				method: 'POST',
				headers: { 'content-type': 'application/json' },
				body: JSON.stringify({ decision: settleModal, at: v.settle.at, note: settleModal === 'reject' ? note : undefined })
			});
			r = await res.json();
		} catch {
			return settleCheckMessage(undefined);
		}
		if (!r.ok) return r.message ?? settleCheckMessage(r.code);
		settleModal = null;
		app.showToast(settleDoneText(r));
		await invalidateAll();
	}

	/** 원문 한 칸 — [보기] 때 서버에서(열람 기록 한 줄) */
	const reveal = (kind: RevealKind) => async (): Promise<string | null> => {
		if (!v) return null;
		try {
			const r = await fetch(`/api/creators/${v.id}/reveal`, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ kind }) });
			if (!r.ok) return null;
			return ((await r.json()) as { value: string | null }).value ?? '—';
		} catch {
			return null;
		}
	};

	/** 정산 계좌 — 서버는 계좌번호만 돌려주고, 가린 값과 같은 모양("은행 · 계좌 · 예금주")으로 끼워 넣는다 */
	const revealAccount = (a: { bank: string | null; holder: string | null }) => async () => {
		const raw = await reveal('account')();
		return raw === null ? null : accountLine(a.bank, raw, a.holder);
	};

	const PROD_COLS = 'grid-cols-[minmax(0,1.6fr)_110px_100px_80px]';
	const NOTE = 'mt-2.5 rounded-[10px] bg-accent/8 px-3 py-2.5 text-[13px] leading-[1.5] font-semibold text-[#ff9a66]';
	const NOTE_GREY = 'pt-1 text-[13px] leading-[1.5] font-semibold text-white/50';
</script>

{#snippet verifyRow(sm: boolean)}
	{#if v}
		<div class="flex gap-2">
			{#if v.can.reject}<PanelBtn {sm} tone="line" onclick={openSettle('reject')}>다시 입력 요청</PanelBtn>{/if}
			{#if v.can.verify}<PanelBtn {sm} tone="primary" onclick={openSettle('verify')}>확인 완료</PanelBtn>{/if}
		</div>
	{/if}
{/snippet}

{#snippet manage(sm: boolean)}
	{#if v}
		<div class="flex gap-2"><PanelBtn {sm} onclick={() => goto(v.talkHref)}>파트너팀 톡 열기</PanelBtn></div>
		<div class="flex gap-2">
			{#if v.can.restore}
				<PanelBtn {sm} onclick={openStop('restore')}>복구</PanelBtn>
			{:else if v.can.stop}
				<PanelBtn {sm} tone="danger" onclick={openStop('stop')}>정지</PanelBtn>
			{/if}
		</div>
	{/if}
{/snippet}

{#if !v}
	<div class="px-5 py-20 text-center lg:pt-24">
		<p class="text-[17px] font-bold">크리에이터를 찾을 수 없어요</p>
		<a href="/creators" class="mt-3 inline-block text-[14px] font-bold text-accent">크리에이터 목록으로</a>
	</div>
{:else}
	<div class="animate-up-in px-5 pb-12 lg:mx-auto lg:max-w-[1240px] lg:px-10 lg:pt-7 lg:pb-14">
		<!-- 머리 -->
		<div class="flex flex-wrap items-center gap-x-3 gap-y-3 lg:min-h-[52px] lg:flex-nowrap lg:gap-x-3.5">
			<a href="/creators" aria-label="크리에이터 목록으로" class="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl border border-white/12 hover:bg-white/6"><Icon id="back" size={18} sw={2.2} /></a>
			<span class="lg:hidden"><Avatar initial={v.avatar.initial} bg={v.avatar.bg} img={v.avatar.img} size={36} /></span>
			<span class="hidden lg:block"><Avatar initial={v.avatar.initial} bg={v.avatar.bg} img={v.avatar.img} size={48} /></span>
			<h1 class="min-w-0 flex-1 truncate text-[22px] font-extrabold tracking-[-0.03em] lg:text-[28px]">{v.name}</h1>
			<div class="flex w-full flex-wrap items-center gap-1.5 lg:w-auto lg:shrink-0 lg:gap-2">
				{#each v.headChips as c (c.label)}<Chip label={c.label} tone={c.tone} md />{/each}
				<span class="text-[13px] text-white/50 tabular-nums lg:hidden">{v.liveText}</span>
			</div>
		</div>

		{#if v.stopBanner}<div class="mt-4"><Note tone="red" text={v.stopBanner} /></div>{/if}

		<div class="mt-5 grid gap-5 lg:grid-cols-[minmax(0,1fr)_420px] lg:items-start lg:gap-8">
			<div class="flex min-w-0 flex-col gap-3 lg:gap-3.5">
				<!-- 모바일 — 안내 · 확인 버튼이 위 -->
				{#if v.sideNote}<div class="lg:hidden"><Note text={v.sideNote} /></div>{/if}
				{#if v.can.verify || v.can.reject}<div class="flex flex-col gap-2 lg:hidden">{@render verifyRow(false)}</div>{/if}

				<DetailCard title="기본 정보">
					<InfoRow k="활동명">{v.basic.name}</InfoRow>
					<InfoRow k="대표 채널">{v.basic.channel}</InfoRow>
					<InfoRow k="연락처">{#if v.basic.phone}<MaskValue masked={v.basic.phone} reveal={reveal('phone')} what="연락처" />{:else}—{/if}</InfoRow>
					<InfoRow k="가입일">{v.basic.joined}</InfoRow>
					<InfoRow k="로그인 계정">{v.basic.account}</InfoRow>
				</DetailCard>

				<DetailCard title="사업자 · 정산 정보" chips={[v.biz.chip]}>
					{#if v.biz.info}
						<InfoRow k="상호">{v.biz.info.firm}</InfoRow>
						<InfoRow k="사업자등록번호">{#if v.biz.info.bizNo}<MaskValue masked={v.biz.info.bizNo} reveal={reveal('biz_no')} what="사업자등록번호" />{:else}—{/if}</InfoRow>
						<InfoRow k="대표자">{v.biz.info.owner}</InfoRow>
						<InfoRow k="세금계산서 이메일">{v.biz.info.email}</InfoRow>
						<InfoRow k="정산 계좌">{#if v.biz.info.account}<MaskValue masked={v.biz.info.account.masked} reveal={revealAccount(v.biz.info.account)} what="정산 계좌" />{:else}—{/if}</InfoRow>
						<InfoRow k="제출 시각">{v.biz.info.submittedAt}</InfoRow>
						{#if v.biz.hold}<InfoRow k="지급 보류" tone="orange">{v.biz.hold}</InfoRow>{/if}
					{:else}
						{#each ['상호', '사업자등록번호', '대표자', '세금계산서 이메일', '정산 계좌'] as k (k)}<InfoRow {k} tone="grey">—</InfoRow>{/each}
					{/if}
					{#if v.biz.note}<p class={v.biz.noteGrey ? NOTE_GREY : NOTE}>{v.biz.note}</p>{/if}
				</DetailCard>

				{#if v.toss}
					<DetailCard title="토스 지급대행" chips={[v.toss.chip]}>
						<InfoRow k="셀러 상태" tone={v.toss.state.tone}>{v.toss.state.text}</InfoRow>
						{#if v.toss.limit}<InfoRow k="지급 한도">{v.toss.limit}</InfoRow>{/if}
						{#if v.toss.note}<p class={NOTE}>{v.toss.note}</p>{/if}
					</DetailCard>
				{/if}

				<DetailCard title="상품 {v.products.length}개">
					{#if v.products.length}
						<div class="no-bar -mx-[18px] overflow-x-auto px-[18px] lg:mx-0 lg:px-0">
							<div class="min-w-[470px]">
								<div class="grid {PROD_COLS} items-end gap-x-4 border-b border-white/8 pb-2.5 text-[12.5px] font-semibold text-white/50">
									<span>상품</span><span>상태</span><span class="text-right">가격</span><span class="text-right">재고</span>
								</div>
								{#each v.products as p (p.id)}
									<a href={p.href} class="grid {PROD_COLS} min-h-14 items-center gap-x-4 border-b border-white/5 py-1.5 text-[14.5px] tabular-nums hover:bg-white/3">
										<span class="truncate font-semibold">{p.name}</span>
										<span><Chip label={p.chip.label} tone={p.chip.tone} md /></span>
										<span class="text-right">{p.priceText}</span>
										<span class="text-right">{p.stockText}</span>
									</a>
								{/each}
							</div>
						</div>
					{:else}
						<p class="py-6 text-center text-[13.5px] text-white/55">등록한 상품이 없어요</p>
					{/if}
				</DetailCard>

				<DetailCard title="활동"><Timeline items={v.activity} oldFirst who={false} /></DetailCard>

				<!-- 모바일 "관리" 칸 — 톡 · 정지/복구는 맨 아래 -->
				<div class="mt-2 flex flex-col gap-2 border-t border-white/8 pt-[18px] lg:hidden">
					<p class="text-[12.5px] font-bold text-white/45">관리</p>
					{@render manage(true)}
				</div>
			</div>

			<!-- 오른쪽 고정 패널(PC) -->
			<aside class="sticky top-7 hidden flex-col gap-5 rounded-3xl border border-white/8 bg-white/3 p-6 lg:flex">
				<div><InfoRow k="판매 중 상품">{v.liveText.replace('판매 중 상품 ', '')}</InfoRow></div>
				{#if v.sideNote}<Note text={v.sideNote} />{/if}
				<div class="flex flex-col gap-2">
					{#if v.can.verify || v.can.reject}{@render verifyRow(false)}{/if}
					{@render manage(false)}
				</div>
			</aside>
		</div>
	</div>

	{#if settleModal === 'verify'}
		<Modal title="사업자 정보 확인 완료" desc="{v.name} · {v.biz.info?.firm ?? '—'}" info={v.settle.verifyInfo} ok="확인 완료" onok={saveSettle} onclose={() => (settleModal = null)} />
	{:else if settleModal === 'reject'}
		<Modal title="다시 입력 요청" desc="크리에이터가 고칠 내용을 적어 주세요" info={v.settle.rejectInfo} ok="요청 보내기" disabled={!note.trim()} onok={saveSettle} onclose={() => (settleModal = null)}>
			<textarea bind:value={note} maxlength={SETTLE_NOTE_MAX} rows="4" class={TEXTAREA} placeholder="예: 예금주를 사업자 명의로 바꿔 주세요" aria-label="다시 입력 요청 사유"></textarea>
		</Modal>
	{/if}

	{#if stopModal === 'stop'}
		<Modal title="크리에이터 정지" desc="정지 사유를 적어 주세요 · 운영만 봐요" info={STOP_INFO} infoTone="red" ok="정지" sure="정말 정지하기" sureInfo={STOP_SURE} danger disabled={!stopNote.trim()} onok={saveStop} onclose={() => (stopModal = null)}>
			<textarea bind:value={stopNote} maxlength={SETTLE_NOTE_MAX} rows="4" class={TEXTAREA} placeholder="예: 허위 광고 신고 확인 중" aria-label="정지 사유"></textarea>
		</Modal>
	{:else if stopModal === 'restore'}
		<Modal title="크리에이터 복구" desc={v.name} info={RESTORE_INFO} ok="복구" onok={saveStop} onclose={() => (stopModal = null)} />
	{/if}
{/if}
