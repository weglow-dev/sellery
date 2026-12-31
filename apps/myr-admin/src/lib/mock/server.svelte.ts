/** 서버 흉내 — UI 단계라 지급 · 세금계산서 · 크리에이터 판정과 동작을 여기서 대신한다(메모리 · 새로고침하면 시드로).
 *  기능 단계에서 이 파일은 RPC 호출로 바뀌고 판정은 DB 함수가 한다(0102 보류 이유 · 0104 세금계산서 · 0111 이체 상태 — docs/myr-admin-plan.md).
 *  화면(routes · components)은 여기서 받은 이름 · 칩 · 안내 · 버튼 목록 · 건수만 그린다 — 화면에서 상태를 다시 판정하지 않는다. */
import { products } from './products.svelte';
import { csCounts } from '../cs-counts.svelte';
import { orderCounts } from '../order-counts.svelte';
import { creatorCounts } from '../creator-counts.svelte';
import { ledgerCounts } from '../ledger-counts.svelte';
import { settle } from './settle.svelte';
import { talk } from '../talk-counts.svelte';
import { NOW, ME, OTHER_COUNTS, seedCreators, seedPayouts, seedProvider, seedTaxes } from './seed';
import type {
	Chip,
	CreatorRaw,
	CreatorTab,
	CreatorView,
	FailKind,
	HoldKind,
	HomeChip,
	HomeRow,
	HomeCycle,
	HomeStep,
	NavBadge,
	PayoutAction,
	PayoutListTab,
	PayoutNote,
	PayoutQueryResult,
	PayoutRaw,
	PayoutTab,
	PayoutView,
	TaxRaw,
	TaxView,
	Tone
} from './types';

const won = (n: number) => `₩${n.toLocaleString('ko-KR')}`;
/** 목의 오늘 · 10월분 정산 계산일 — 지급 완료 기록 날짜 거절 */
export const TODAY = '2026-11-17';
const SETTLED_ON = '2026-11-01';
const stamp = () => `11월 17일 ${NOW.time}`;
const me = () => `${ME.role} ${ME.name}`;
/** 다음 실행일 — 토스 바로지급은 영업일만(주말 · 공휴일 건너뜀) */
const runDay = () => (NOW.beforeRun ? '오늘' : NOW.nextBizDay);

/** 용어집(§1-3) — 운영 콘솔 이름 */
/** 시안 2026-11-30 — 재시도 대기는 민트(자동이라 운영 할 일 없음) · 계좌 확인 필요는 주황(지급 보류 상태 칩) */
export const FAIL_META: Record<FailKind, { label: string; tone: Tone }> = {
	check: { label: '결과 확인 필요', tone: 'red' },
	ops: { label: '운영 조치 필요', tone: 'red' },
	account: { label: '계좌 확인 필요', tone: 'orange' },
	retry: { label: '재시도 대기', tone: 'mint' }
};
const HOLD_LABEL: Record<HoldKind, string> = { ops: '운영 보류', account: '계좌 확인 필요', settle: '사업자 · 정산 정보 확인 전', taxSub: '세금계산서 제출 전', tax: '세금계산서 확인 전', toss: '토스 본인인증 전', kyc: '토스 추가 인증 전' };
/** 결과 확인 필요 — 다시 보내면 두 번 나갈 수 있어 먼저 토스에서 실제 결과를 확인한다(§11-3 · 다시 보내기 없음) */
const CHECK_GUIDE = [
	'토스페이먼츠 상점관리자의 지급대행 내역에서 토스 요청 번호로 이 지급을 찾아요',
	'"지급 완료"면 [지급 완료 기록]을 눌러 이체된 날을 남겨요',
	'"실패" · "취소"면 그대로 두세요 — 매시간 자동 확인이 받아서 재시도 대기로 바꾸고 다음 영업일 오후 1시에 다시 보내요',
	'상점관리자에도 "처리 중"이면 토스페이먼츠 고객센터에 토스 요청 번호로 문의해요',
	'결과를 확인하기 전에는 직접 다시 이체하지 마세요 — 두 번 지급될 수 있어요'
];
/** 9월분 — 모두 자동 이체돼 지급 건 목록은 비어 있다(목) */
const PAY_MONTHS = [
	{ id: '10월분', sub: '11월 1일 계산' },
	{ id: '9월분', sub: '10월 1일 계산' }
];
/** 토스 바로지급(EXPRESS) 접수 시간 밖에 [다시 보내기]를 누르면 — 영업일 08:00~15:00 만 받는다 */
const EXPRESS_CLOSED = '토스 바로지급은 영업일 오전 8시~오후 3시에만 받아요';
const SETTLE_CHIP: Record<CreatorRaw['settle'], Chip> = {
	none: { label: '미입력', tone: 'grey' },
	wait: { label: '확인 대기', tone: 'orange' },
	ok: { label: '확인 완료', tone: 'mint' },
	redo: { label: '다시 입력 요청', tone: 'red' }
};
/** 사업자 정보는 확인됐지만 토스 본인인증 전 — 크리에이터 목록 칩(확인 완료 대신) */
const TOSS_CHIP: Chip = { label: '토스 인증 대기', tone: 'red' };
/** 시안 2026-12-01 — 제출 전 · 다시 제출 필요는 빨강(크리에이터 차례 · 기한 지남) · 확인 중 주황 · 확인 완료 회색 */
const TAX_CHIP: Record<TaxRaw['status'], Chip> = {
	none: { label: '제출 전', tone: 'red' },
	chk: { label: '확인 중', tone: 'orange' },
	ok: { label: '확인 완료', tone: 'grey' },
	redo: { label: '다시 제출 필요', tone: 'red' }
};

class MockServer {
	creatorsRaw = $state<CreatorRaw[]>(seedCreators());
	payoutsRaw = $state<PayoutRaw[]>(seedPayouts());
	taxesRaw = $state<TaxRaw[]>(seedTaxes());
	provider = $state(seedProvider());

	// ───────── 판정(서버 함수 자리) ─────────

	private creator(id: string) {
		return this.creatorsRaw.find((c) => c.id === id)!;
	}
	/** 토스 본인인증 전 — 사업자 정보는 확인됐고 토스 셀러가 APPROVAL_REQUIRED · KYC_REQUIRED(지급 보류 이유 · 크리에이터 탭이 같이 쓴다) */
	private tossPending(c: CreatorRaw) {
		return c.settle === 'ok' && (c.toss === 'APPROVAL_REQUIRED' || c.toss === 'KYC_REQUIRED');
	}
	private taxOf(creatorId: string) {
		return this.taxesRaw.find((t) => t.creatorId === creatorId) ?? null;
	}

	/** 보류 이유 — 운영 보류 → 계좌 → 사업자 정보 → 세금계산서(제출 전 · 확인 전) → 토스 순(0102 myr_payout_hold_reasons 자리).
	 *  토스 본인인증 전(APPROVAL_REQUIRED) · 토스 추가 인증 전(KYC_REQUIRED) — 그대로 보내면 토스가 FORBIDDEN_SELLER_PAYOUT 으로 거절(묶음 전체 실패)이라 실행에 담지 않는다.
	 *  사업자 정보 확인 전이면 아직 토스 등록 전이라 사업자 정보 이유만 */
	private holdKinds(p: PayoutRaw): HoldKind[] {
		if (!p.amount || p.paid) return [];
		const c = this.creator(p.creatorId);
		const k: HoldKind[] = [];
		if (p.opsHold) k.push('ops');
		// 계좌 오류로 이체 실패 — 예금주 불일치면 계좌 확인 필요 · 없는 계좌 · 계좌 변경 문의 등 나머지는 사업자 · 정산 정보 확인 전(다시 내도 사업자 · 정산 정보 확인 전)
		const acctFail = p.fail?.kind === 'account' && c.settle === 'ok';
		if (acctFail && p.fail?.holder) k.push('account');
		const settleHold = c.settle !== 'ok' || (acctFail && !p.fail?.holder);
		if (settleHold) k.push('settle');
		// 세금계산서 — 냈으면 운영 확인 차례(확인 전 · [수취 확인]) · 안 냈거나 다시 제출 요청이면 크리에이터 차례(제출 전)
		const tx = this.taxOf(p.creatorId)?.status;
		if (tx === 'chk') k.push('tax');
		else if (tx !== 'ok') k.push('taxSub');
		if (!settleHold && this.tossPending(c)) k.push(c.toss === 'KYC_REQUIRED' ? 'kyc' : 'toss');
		return k;
	}

	/** [다시 보내기] 막힘 — 토스 바로지급 접수 시간 밖이면 문구 · 아니면 null */
	get resendClosed(): string | null {
		return NOW.expressOpen ? null : EXPRESS_CLOSED;
	}

	/** 다음 실행 계획 — 보낼 수 있는 건(재시도 대기 → 지급 대기 · 오래 기다린 순)을 토스 지급 가능 금액(available) 안에서만 담는다.
	 *  안 들어가는 건은 실패가 아니라 지급 대기 그대로 — 토스 정산 뒤 다음 영업일에 보낸다(운영 할 일 없음) */
	private get runPlan() {
		const due = this.payoutsRaw.filter((p) => p.amount && !p.paid && !p.sending && !this.holdKinds(p).length && (!p.fail || p.fail.kind === 'retry'));
		let left = this.provider.available;
		const send: string[] = [];
		const defer: string[] = [];
		for (const p of [...due.filter((x) => x.fail), ...due.filter((x) => !x.fail)]) {
			if (p.amount <= left) {
				send.push(p.id);
				left -= p.amount;
			} else defer.push(p.id);
		}
		return { send, defer };
	}

	payoutView = (p: PayoutRaw): PayoutView => {
		const c = this.creator(p.creatorId);
		const holds = p.paid || p.sending ? [] : this.holdKinds(p);
		const fail = p.paid || p.sending ? null : p.fail;
		/** 지급 실패 탭에 보일 실패 — 계좌 확인 필요는 실패가 아니라 보류(크리에이터를 기다림 · 2026-11-27) */
		const failTab = fail && fail.kind !== 'account' ? fail : null;
		/** 보류 이유 칩 · 안내 — 계좌 확인 필요는 상태 칩 자리에 */
		const reasons = holds.filter((h) => h !== 'account');
		const tabs: PayoutTab[] = [];
		const head: Chip[] = [];
		const notes: PayoutNote[] = [];
		const actions: PayoutAction[] = [];
		let meta = '';
		// 토스 지급 가능 잔액이 모자라 이번 실행에서 빠지는 지급 대기 건(시안 "잔액 부족" 칩 · 운영 할 일 없음)
		const short = this.runPlan.defer.includes(p.id);
		const day = runDay();
		const paidText = p.paid ? `${p.paid.by} · ${p.paid.at}` : '—';

		if (!p.amount) {
			tabs.push('none');
			head.push({ label: '지급 없음', tone: 'grey' });
			notes.push({ tone: 'grey', text: '정산금이 전부 제조금액 상계에 쓰여 지급할 금액이 없어요' });
		} else if (p.paid) {
			tabs.push('paid');
			head.push({ label: '지급 완료', tone: 'grey' });
			meta = paidText;
		} else if (p.sending) {
			tabs.push('sending');
			head.push({ label: '송금 중', tone: 'orange' });
			meta = `${p.sending.at} · ${p.sending.why ?? '토스 처리 중'}`;
			const nr = p.sending.noReply;
			notes.push({ tone: 'grey', text: `송금 중 · 토스가 처리하고 있어요 결과가 나오면 자동으로 바뀌어요${nr ? ` · 은행이 아직 답을 안 줘서 매시간 자동으로 확인해요(${nr.waited} · 다음 확인 ${nr.nextCheck})` : ''}` });
			actions.push('query');
		} else {
			if (failTab) tabs.push('fail');
			if (holds.length) tabs.push('hold');
			if (!failTab && !holds.length) tabs.push('ready');

			// 상태 칩 — 실패 종류 · 계좌 확인 필요(주황) · 지급 보류 · 지급 대기(+잔액 부족)
			if (failTab) head.push({ label: FAIL_META[failTab.kind].label, tone: FAIL_META[failTab.kind].tone });
			else if (holds.includes('account')) head.push({ label: HOLD_LABEL.account, tone: 'orange' });
			else if (holds.length) head.push({ label: '지급 보류', tone: 'red' });
			else {
				head.push({ label: '지급 대기', tone: 'mint' });
				if (short) head.push({ label: '잔액 부족', tone: 'orange' });
			}

			// 목록 메타 — 실패 시각 · 사유(재시도 · 조회 기록) / 운영 보류 메모 / 다음 이체 / 새로 낸 정산 정보
			if (fail) {
				const q = p.queries?.length ?? 0;
				const tail = failTab?.kind === 'retry' ? (holds.length ? ' · 보류 중이라 자동 재시도 안 함' : ' · 다음 영업일 오후 1시 자동 재시도') : failTab?.kind === 'check' && q ? ` · 조회 ${q}번 · 아직 결과 없음` : '';
				meta = `${fail.at} · ${fail.why}${tail}`;
			} else if (p.opsHold) meta = `메모 · ${p.opsHold.memo}`;
			else if (!holds.length) meta = short ? '잔액이 채워지면 자동 이체' : `${day} 오후 1시 자동 이체`;
			else if (c.settle === 'wait' && c.biz) meta = `${c.biz.submittedAt} · ${c.resubmitNote ?? '새로 낸 정산 정보 확인 대기'}`;

			// 상세 안내 — 보류 이유 목록(토스 인증이 먼저) → 실패 안내 → 지급 대기
			if (reasons.length) {
				const TOSS_SAY: Partial<Record<HoldKind, string>> = { toss: '크리에이터가 토스 본인인증을 하면 자동으로 지급 대기가 돼요', kyc: '크리에이터가 토스 추가 인증(KYC)을 마치면 자동으로 지급 대기가 돼요' };
				const sorted = [...reasons].sort((a, b) => Number(!!TOSS_SAY[b]) - Number(!!TOSS_SAY[a]));
				notes.push({ tone: 'red', list: sorted.map((h) => TOSS_SAY[h] ?? (h === 'ops' && p.opsHold ? `운영 보류 · ${p.opsHold.memo}` : HOLD_LABEL[h])) });
			}
			if (fail?.kind === 'check') {
				notes.push({ tone: 'red', text: '하루 넘게 확인했지만 토스 응답이 없어요 · 토스 상점관리자에서 결과를 확인해 주세요' });
				notes.push({ tone: 'red', title: '결과 확인 방법', nums: CHECK_GUIDE, foot: p.tries ? { k: '토스 요청 번호', v: this.tossRef(p) } : undefined });
			} else if (fail?.kind === 'ops') {
				notes.push({ tone: 'red', text: `${fail.why} · ${fail.safe ? '돈이 나가지 않았어요 — 다시 보내도 두 번 지급되지 않아요' : '조치한 뒤 다시 보내거나 다음 자동 이체를 기다려요'}` });
			} else if (fail?.kind === 'account' && !holds.includes('ops')) {
				// 계좌 확인 필요(보류) — 다시 냈으면 정산 정보 확인 대기 · 아직이면 실패 원인 + 할 일
				notes.push({ tone: 'orange', text: c.settle === 'wait' ? '크리에이터가 계좌를 다시 입력했어요 — 정산 정보를 확인하면 다음 자동 이체(영업일 오후 1시)에 보내요' : `${fail.why} · 크리에이터가 ${fail.holder ? '계좌를 다시' : '새 계좌를'} 입력하면 정보 확인 뒤 영업일 오후 1시에 자동으로 보내요` });
			} else if (fail?.kind === 'retry') {
				notes.push({ tone: 'grey', text: holds.length ? `${fail.why} · 보류 중이라 자동 재시도를 하지 않아요` : `${p.tries}번 시도 · 영업일 오후 1시에 자동으로 다시 보내요` });
			} else if (!holds.length) {
				notes.push(short ? { tone: 'orange', text: '토스 지급 가능 잔액이 모자라요 · 잔액이 채워지면 영업일 오후 1시에 자동으로 보내요' } : { tone: 'grey', text: `지급 대기 · ${day} 오후 1시에 자동으로 이체돼요` });
			}

			// 버튼(시안 payActs) — 실패 종류별 하나 · 송금 중 [결과 조회] · 지급 대기 [운영 보류] · 보류 [보류 해제] 또는 [크리에이터 열기]
			if (failTab?.kind === 'check') actions.push('record');
			else if (failTab?.kind === 'ops') actions.push('resend');
			else if (failTab?.kind === 'retry') {
				if (p.opsHold) actions.push('release');
			} else if (!holds.length) actions.push('hold');
			else actions.push(p.opsHold ? 'release' : 'openCreator');
		}

		const left = holds.filter((h) => h !== 'ops');
		const tax = this.taxOf(p.creatorId);
		return {
			...p,
			name: c.name,
			handle: c.handle,
			initial: c.initial,
			avatarBg: c.avatarBg,
			tabs,
			failKind: fail?.kind ?? null,
			holdKinds: holds,
			chips: [...head, ...reasons.map((h): Chip => ({ label: HOLD_LABEL[h], tone: 'red' }))],
			headChips: head,
			meta,
			holdText: holds.length ? holds.map((h) => HOLD_LABEL[h]).join(' · ') : null,
			notes,
			actions,
			taxConfirm: holds.includes('tax') && tax?.status === 'chk',
			recordLink: failTab?.kind === 'ops',
			releaseLeft: holds.includes('ops') ? (left.length ? `운영 보류를 풀어도 ${left.map((h) => HOLD_LABEL[h]).join(' · ')}이라 계속 지급 보류예요` : `보류를 풀면 바로 지급 대기로 바뀌고 ${day} 오후 1시에 자동 이체돼요`) : null,
			taxId: tax?.id ?? null,
			// 토스 요청 번호(목 — 시안 payRef 형식) · 시도가 없으면 없음
			tossRef: p.tries ? this.tossRef(p) : null,
			accountRaw: c.biz ? `${c.biz.bank} ${c.biz.account}` : p.account,
			holder: c.biz?.holder ?? '—',
			paidText,
			short
		};
	};
	private tossRef(p: PayoutRaw) {
		return `MYR-2610-${p.creatorId.toUpperCase()}-${p.tries}`;
	}

	/** 지급 목록 — 실패(결과 확인 → 운영 조치 → 재시도) · 보류 · 대기 · 송금 중 · 완료 · 없음 순 */
	get payouts(): PayoutView[] {
		const rank = (v: PayoutView) => {
			const f: Record<FailKind, number> = { check: 0, ops: 1, account: 2, retry: 3 };
			if (v.failKind && v.failKind !== 'account') return f[v.failKind];
			const order: PayoutTab[] = ['hold', 'ready', 'sending', 'paid', 'none'];
			return 4 + order.indexOf(v.tabs[0]);
		};
		return this.payoutsRaw.map(this.payoutView).sort((a, b) => rank(a) - rank(b));
	}

	/** 지급 목록 탭(시안) — 지급 실패 · 지급 보류(빨간 숫자) · 지급 대기(+송금 중) · 지급 완료(+지급 없음) · 전체. 실패가 있으면 실패가 기본 */
	private static LIST_TABS: { id: PayoutListTab; name: string; of: PayoutTab[] | null; hot?: boolean }[] = [
		{ id: 'fail', name: '지급 실패', of: ['fail'], hot: true },
		{ id: 'hold', name: '지급 보류', of: ['hold'], hot: true },
		{ id: 'ready', name: '지급 대기', of: ['ready', 'sending'] },
		{ id: 'paid', name: '지급 완료', of: ['paid', 'none'] },
		{ id: 'all', name: '전체', of: null }
	];
	payoutList({ month, tab, q }: { month: string; tab: string; q: string }) {
		const oct = month === '10월분';
		const all = oct ? this.payouts : [];
		const inTab = (t: (typeof MockServer.LIST_TABS)[number]) => (v: PayoutView) => !t.of || v.tabs.some((x) => t.of!.includes(x));
		const tabs = MockServer.LIST_TABS.map((t) => ({ id: t.id, name: t.name, count: all.filter(inTab(t)).length, hot: t.hot }));
		const defaultTab: PayoutListTab = all.some((v) => v.tabs.includes('fail')) ? 'fail' : 'hold';
		const cur = MockServer.LIST_TABS.find((t) => t.id === tab) ?? MockServer.LIST_TABS.find((t) => t.id === defaultTab)!;
		const s = q.trim().toLowerCase();
		const rows = all.filter(inTab(cur)).filter((v) => !s || `${v.name}${v.handle}`.toLowerCase().includes(s));
		const m = this.monthSummary;
		const EMPTY: Record<PayoutListTab, string> = { fail: '실패한 지급 건이 없어요', hold: '보류된 지급 건이 없어요', ready: '자동 이체를 기다리거나 송금 중인 지급 건이 없어요', paid: '지급 완료된 지급 건이 없어요', all: '지급 건이 없어요' };
		return {
			tabs,
			tab: cur.id,
			rows,
			months: PAY_MONTHS,
			// 머리 요약 — "10월분 · 지급 합계 ₩… · 자동 지급 완료 N/N건 · 실패 N · 보류 N"(합계는 흰색 · 실패가 있으면 빨강)
			sum: oct
				? [
						{ t: `${month} · 지급 합계 ` },
						{ t: m.totalText, tone: 'white' as const },
						{ t: ` · 자동 지급 완료 ${m.paidN}/${m.n}건 · 실패 ` },
						{ t: String(m.failN), tone: m.failN ? ('red' as const) : undefined },
						{ t: ` · 보류 ${m.holdN}` }
					]
				: [{ t: `${month}은 모두 자동 이체됐어요` }],
			empty: oct ? (s ? '찾는 지급 건이 없어요' : EMPTY[cur.id]) : `${month}은 모두 자동 이체됐어요`
		};
	}

	/** 영업일 오후 1시 자동 이체 — 다음 실행에 나갈 건 = 지급 대기 + 재시도 대기(보류 없는 것) 중 토스 지급 가능 금액 안에 드는 것(runPlan) */
	get schedule() {
		const plan = this.runPlan;
		const v = this.payouts.filter((x) => plan.send.includes(x.id));
		const sum = v.reduce((a, x) => a + x.amount, 0);
		return { n: v.length, sum, sumText: won(sum), availableText: won(this.provider.available) };
	}

	get monthSummary() {
		const v = this.payouts.filter((x) => x.amount);
		const total = v.reduce((a, x) => a + x.amount, 0);
		const paid = v.filter((x) => x.tabs.includes('paid'));
		return {
			month: '10월분',
			totalText: won(total),
			paidN: paid.length,
			n: v.length,
			failN: v.filter((x) => x.tabs.includes('fail')).length,
			holdN: v.filter((x) => x.tabs.includes('hold')).length
		};
	}

	taxView = (t: TaxRaw): TaxView => {
		const c = this.creator(t.creatorId);
		const p = this.payoutsRaw.find((x) => x.id === t.payoutId)!;
		const pv = this.payoutView(p);
		const blocked = t.status === 'chk' && t.sentTotal !== null ? `낸 합계 ${won(t.sentTotal)} · 지금 합계 ${won(t.total)} — 다시 발행을 요청하세요` : null;
		let confirmNote: string | null = null;
		let confirmNoteTone: Tone = 'mint';
		if (t.status === 'chk' && !blocked) {
			const otherHold = pv.holdKinds.filter((h) => h !== 'tax' && h !== 'taxSub');
			if (otherHold.length) {
				confirmNote = `확인해도 ${otherHold.map((h) => HOLD_LABEL[h]).join(' · ')}이라 계속 보류돼요`;
				confirmNoteTone = 'orange';
			} else confirmNote = `지금 확인하면 ${runDay()} 오후 1시 지급`;
		}
		// 버튼(시안 2026-12-01) — 확인 중이면 [다시 제출 요청] · [수취 확인](낸 뒤 합계가 바뀌었으면 수취 확인 없음) · 그 밖에는 [크리에이터 열기]만(화면)
		const actions: TaxView['actions'] = [];
		if (t.status === 'chk') actions.push('redo');
		if (t.status === 'chk' && !blocked) actions.push('confirm');
		const late = t.status === 'none' || t.status === 'redo';
		// 낸 세금계산서 금액 — 낸 합계가 지금과 다르면 그때 값(공급가액 · 세액도 서버가 나눈 값) · 아니면 지금 값
		const sentOld = t.approvalNo && t.sentTotal !== null && t.sentSplit ? { total: t.sentTotal, ...t.sentSplit } : null;
		return {
			...t,
			name: c.name,
			handle: c.handle,
			initial: c.initial,
			avatarBg: c.avatarBg,
			firm: c.biz?.firm ?? '—',
			bizNo: c.biz?.bizNo ?? '',
			bizNoMasked: c.biz?.bizNoMasked ?? '—',
			chip: TAX_CHIP[t.status],
			payChips: pv.chips,
			confirmNote,
			confirmNoteTone,
			blocked,
			actions,
			rowChips: [TAX_CHIP[t.status], ...(late ? [{ label: '기한 지남', tone: 'red' as const }] : []), ...pv.headChips.slice(0, 1)],
			sent: sentOld ? { ...sentOld, diff: true } : { total: t.total, supply: t.supply, vat: t.vat, diff: false },
			dueText: late && t.overdue ? `${t.due}까지 · 기한 지남` : null
		};
	};

	get taxes(): TaxView[] {
		return this.taxesRaw.map(this.taxView);
	}

	/** 세금계산서 목록(시안 2026-12-01 · 지급 › 세금계산서) — 탭 확인 중(기본) · 다시 제출 필요 · 확인 완료 · 제출 전(둘은 빨간 숫자) + 정산월 · 검색(이름 · 상호 · 사업자번호 · 승인번호) */
	private static TAX_TABS: { id: TaxRaw['status']; name: string; hot?: boolean }[] = [
		{ id: 'chk', name: '확인 중' },
		{ id: 'redo', name: '다시 제출 필요', hot: true },
		{ id: 'ok', name: '확인 완료' },
		{ id: 'none', name: '제출 전', hot: true }
	];
	taxList({ month, tab, q }: { month: string; tab: string; q: string }) {
		const oct = month === '10월분';
		const all = oct ? this.taxes : [];
		const tabs = MockServer.TAX_TABS.map((t) => ({ id: t.id, name: t.name, count: all.filter((x) => x.status === t.id).length, hot: t.hot }));
		const cur = MockServer.TAX_TABS.find((t) => t.id === tab)?.id ?? 'chk';
		const s = q.trim().toLowerCase().replace(/-/g, '');
		const rows = all.filter((x) => x.status === cur).filter((x) => !s || `${x.name}${x.firm}${x.bizNo}${x.approvalNo ?? ''}`.toLowerCase().replace(/-/g, '').includes(s));
		const chkN = all.filter((x) => x.status === 'chk').length;
		const lateN = all.filter((x) => x.status === 'none' || x.status === 'redo').length;
		const EMPTY: Record<TaxRaw['status'], string> = { chk: '확인을 기다리는 세금계산서가 없어요', redo: '다시 제출을 요청한 세금계산서가 없어요', ok: '확인 완료한 세금계산서가 없어요', none: '아직 내지 않은 크리에이터가 없어요' };
		return {
			tabs,
			tab: cur,
			rows,
			months: PAY_MONTHS,
			// 머리 요약 — "확인 대기 N건(주황) · 발행 기한 11월 10일 지남 N명(빨강)"
			sum: oct
				? [{ t: '확인 대기 ' }, { t: `${chkN}건`, tone: chkN ? ('orange' as const) : undefined }, { t: ' · 발행 기한 11월 10일 지남 ' }, { t: `${lateN}명`, tone: lateN ? ('red' as const) : undefined }]
				: [{ t: `${month}은 모두 확인 완료했어요` }],
			tip: oct ? { strong: '확인하면 다음 자동 이체(영업일 오후 1시)에 지급돼요', rest: ' · 세금계산서가 확인되지 않으면 지급이 보류돼요' } : null,
			empty: oct ? (s ? '찾는 세금계산서가 없어요' : EMPTY[cur]) : `${month}은 모두 확인 완료했어요`
		};
	}

	/** 지급 메뉴 하위 화면(시안 paySubs) — [지급](결과 확인 · 운영 조치 · 계좌 확인 필요) · [세금계산서](확인 대기 + 기한 지남) 건수 */
	get paySubs() {
		const c = this.counts;
		return [
			{ key: 'payouts', label: '지급', href: '/payouts', n: c.check.length + c.ops.length + c.account.length },
			{ key: 'tax', label: '세금계산서', href: '/payouts/tax', n: c.taxChk.length + c.taxLate }
		];
	}

	creatorView = (c: CreatorRaw): CreatorView => {
		const ps = this.payoutsRaw.filter((p) => p.creatorId === c.id).map(this.payoutView);
		const acctFail = ps.find((p) => p.failKind === 'account');
		const toss = this.tossPending(c);
		const tabs: CreatorTab[] = [toss ? 'toss' : c.settle, ...(c.active ? [] : ['stopped' as const])];
		let payNote: string | null = null;
		let payNoteTone: Tone = 'orange';
		if (acctFail && c.settle === 'wait') payNote = '계좌 확인 필요로 이체 실패 · 확인하면 다음 자동 이체(영업일 오후 1시)에 다시 보내요';
		else if (acctFail) {
			payNote = '계좌 확인 필요로 이체 실패 · 크리에이터가 계좌를 다시 입력해야 해요';
			payNoteTone = 'red';
		} else if (c.settle !== 'ok' && ps.some((p) => p.holdKinds.includes('settle'))) payNote = '이 정보가 확인돼야 지급 보류가 풀려요';
		else if (ps.some((p) => p.holdKinds.includes('toss') || p.holdKinds.includes('kyc'))) {
			// 토스 셀러 APPROVAL_REQUIRED · KYC_REQUIRED — 운영 할 일 없음 · 크리에이터가 인증하면 웹훅(seller.changed)으로 풀린다
			payNote = '토스 본인인증 전이라 지급 보류 · 크리에이터가 인증하면 자동으로 지급 대기가 돼요';
			payNoteTone = 'red';
		}
		return {
			...c,
			settleChip: toss ? TOSS_CHIP : SETTLE_CHIP[c.settle],
			stopChip: c.active ? null : { label: '정지', tone: 'red' },
			stopNote: c.active || !c.stop ? null : `${c.stop.at} 정지 · ${c.stop.by} · ${c.stop.why}`,
			payNote,
			payNoteTone,
			verifyNote: acctFail
				? '확인하면 계좌 확인 필요 실패가 풀려 다음 자동 이체(영업일 오후 1시)에 새 계좌로 보내요'
				: '확인하면 사업자 정보 때문에 걸린 지급 보류가 풀려요(다른 이유가 있으면 계속 보류)',
			tabs,
			payouts: ps.map((p) => ({ id: p.id, month: p.month, amount: p.amount, chips: p.chips, holdText: p.holdText, paidAt: p.paid?.at ?? null }))
		};
	};

	get creators(): CreatorView[] {
		const rank: Record<CreatorTab, number> = { wait: 0, redo: 1, none: 2, toss: 3, ok: 4, stopped: 5 };
		return this.creatorsRaw.map(this.creatorView).sort((a, b) => rank[a.tabs[0]] - rank[b.tabs[0]]);
	}

	creatorTabs() {
		const v = this.creators;
		const n = (t: CreatorTab) => v.filter((c) => c.tabs.includes(t)).length;
		return [
			{ id: 'wait', name: '확인 대기', count: n('wait') },
			{ id: 'redo', name: '다시 입력 요청', count: n('redo') },
			{ id: 'none', name: '미입력', count: n('none') },
			{ id: 'toss', name: '토스 인증 대기', count: n('toss') },
			{ id: 'ok', name: '확인 완료', count: n('ok') },
			{ id: 'stopped', name: '정지', count: n('stopped') },
			{ id: 'all', name: '전체', count: this.creatorsRaw.length }
		];
	}

	// ───────── 크리에이터(§5 · 시안 "MYR Admin PC" · "MYR Admin" 크리에이터 · 2026-11-25) ─────────

	/** 대기 = 정지 아니고 사업자 · 정산 정보가 확인 전이거나 토스 인증이 남은 크리에이터(목록 대기 탭) */
	private crPending = (c: CreatorRaw) => c.active && (c.settle !== 'ok' || c.toss === 'APPROVAL_REQUIRED' || c.toss === 'KYC_REQUIRED');
	private crTs(c: CreatorRaw): 'ok' | 'limited' | 'ci' | 'kyc' | 'none' {
		return c.toss === 'APPROVED' ? 'ok' : c.toss === 'PARTIALLY_APPROVED' ? 'limited' : c.toss === 'APPROVAL_REQUIRED' ? 'ci' : c.toss === 'KYC_REQUIRED' ? 'kyc' : 'none';
	}
	private crBizChip(c: CreatorRaw): Chip {
		return ({ ok: { label: '확인 완료', tone: 'grey' }, wait: { label: '확인 대기', tone: 'orange' }, redo: { label: '다시 입력 요청', tone: 'red' }, none: { label: '미입력', tone: 'red' } } as Record<CreatorRaw['settle'], Chip>)[c.settle];
	}
	private crTsChip(c: CreatorRaw): Chip {
		return ({ ok: { label: '토스 지급 가능', tone: 'grey' }, limited: { label: '토스 지급 가능', tone: 'grey' }, ci: { label: '토스 본인인증 대기', tone: 'orange' }, kyc: { label: '토스 추가 인증 필요', tone: 'red' }, none: { label: '토스 셀러 등록 전', tone: 'grey' } } as Record<string, Chip>)[this.crTs(c)];
	}
	private crJoined = (c: CreatorRaw) => c.joinedAt.replace(/^\d{4}년\s*/, '');

	/** 목록 탭 3개 — 전체 · 대기 · 정지 */
	crTabs() {
		const v = this.creatorsRaw;
		return [
			{ id: 'all' as const, name: '전체', count: v.length },
			{ id: 'wait' as const, name: '대기', count: v.filter(this.crPending).length },
			{ id: 'stopped' as const, name: '정지', count: v.filter((c) => !c.active).length }
		];
	}

	/** 목록 표 — 크리에이터(아바타 · 이름 · 핸들) · 상태 칩(없으면 "정상") · 채널 · 상품 · 가입일 */
	crList(tab: 'all' | 'wait' | 'stopped') {
		const inTab = { all: () => true, wait: this.crPending, stopped: (c: CreatorRaw) => !c.active }[tab];
		const rows = this.creatorsRaw.filter(inTab).map((c) => {
			const ts = this.crTs(c);
			const biz = this.crBizChip(c);
			const chips: Chip[] = [...(c.settle === 'ok' ? [] : [{ ...biz, label: `사업자 정보 ${biz.label}` }]), ...(ts === 'ci' || ts === 'kyc' ? [this.crTsChip(c)] : []), ...(c.active ? [] : [{ label: '정지', tone: 'red' } as Chip])];
			const ps = products.byCreator(c.id);
			return { id: c.id, initial: c.initial, avatarBg: c.avatarBg, name: c.name, handle: c.handle, channel: c.channel ?? '인스타그램', chips, prod: `판매 중 ${ps.live}개 · 전체 ${ps.total}개`, joined: this.crJoined(c), href: `/creators/${c.id}` };
		});
		return { rows, empty: { all: '크리에이터가 없어요', wait: '확인이나 인증을 기다리는 크리에이터가 없어요', stopped: '정지한 크리에이터가 없어요' }[tab] };
	}

	/** 상세 — 머리 칩 · 기본 정보 · 사업자 · 정산 정보 · 토스 지급대행 · 상품 · 지급 이력 · 활동 · 오른쪽(판매 중 상품 · 안내 · 버튼) */
	crDetail(id: string) {
		const c = this.creatorsRaw.find((x) => x.id === id);
		if (!c) return null;
		const ts = this.crTs(c);
		const ps = products.byCreator(c.id);
		const TS = { ok: ['지급 가능', '한도 없음', 'plain'], limited: ['지급 가능', '7일에 1,000만 원까지', 'plain'], ci: ['본인인증 대기', '인증 전에는 지급할 수 없어요', 'orange'], kyc: ['추가 인증 필요', '인증 전에는 지급할 수 없어요', 'red'], none: ['셀러 등록 전', '—', 'grey'] }[ts] as [string, string, Tone | 'plain'];
		const pays = this.payoutsRaw.filter((p) => p.creatorId === c.id).map(this.payoutView);
		return {
			id: c.id,
			name: c.name,
			handle: c.handle,
			initial: c.initial,
			avatarBg: c.avatarBg,
			headChips: [c.active ? ({ label: '활성', tone: 'mint' } as Chip) : ({ label: '정지', tone: 'red' } as Chip), this.crBizChip(c), ...(ts === 'ci' || ts === 'kyc' ? [this.crTsChip(c)] : [])],
			liveText: `판매 중 상품 ${ps.live}개`,
			basic: { name: `${c.name} ${c.handle}`, channel: c.channel ?? '인스타그램', phone: { masked: c.phoneMasked, raw: c.phoneMasked.replace('****', '2048') }, joined: this.crJoined(c) },
			biz: {
				chip: this.crBizChip(c),
				info: c.biz ? { firm: c.biz.firm, bizNo: { masked: c.biz.bizNoMasked, raw: c.biz.bizNo }, owner: c.biz.owner, email: c.biz.email, account: { masked: c.biz.accountMasked, raw: `${c.biz.bank} ${c.biz.account}` }, submittedAt: c.biz.submittedAt } : null,
				note:
					c.settle === 'wait'
						? (c.resubmitNote ?? '새로 제출한 정보예요 · 확인해 주세요')
						: c.settle === 'redo'
							? `다시 입력 요청 사유 | ${c.redoWhy ?? ''}`
							: !c.biz
								? '아직 사업자, 정산 정보를 입력하지 않았어요 · 크리에이터 콘솔 내 정보에서 입력해요 · 입력 전까지 지급 보류예요'
								: null,
				noteGrey: !c.biz
			},
			toss: c.biz
				? {
						chip: this.crTsChip(c),
						state: { text: TS[0], tone: TS[2] },
						limit: ts === 'ok' || ts === 'limited' ? null : TS[1],
						note: { ci: '토스 본인인증 전이라 지급 보류, 크리에이터가 인증하면 자동으로 지급 대기가 돼요', kyc: '최근 7일 지급액이 1,000만 원을 넘었어요 · 추가 인증(KYC)을 마치기 전까지 지급이 모두 막혀요', none: '크리에이터가 정산 정보를 넣으면 토스에 셀러로 등록되고 본인인증 문자가 나가요', ok: null, limited: null }[ts]
					}
				: null,
			products: ps.rows,
			payouts: pays.map((p) => ({ id: p.id, month: p.month, reason: p.holdText ?? '—', reasonRed: !!p.holdText, chip: p.chips[0], amountText: won(p.amount), href: `/payouts/${p.id}` })),
			activity: [
				{ at: this.crJoined(c), text: '초대 링크로 가입했어요', who: '' },
				...(c.biz ? [{ at: c.biz.submittedAt, text: '사업자 · 정산 정보를 제출했어요', who: '' }] : []),
				...c.log
			],
			sideNote: c.settle === 'wait' ? '사업자 정보가 확인돼야 지급 보류가 풀려요' : null,
			can: { verify: c.settle === 'wait', kyc: ts === 'kyc', stop: c.active, restore: !c.active },
			stopNote: '정지하면 크리에이터의 판매 중인 상품이 모두 내려가고, 로그인할 수 없어요',
			talkHref: `/talk?cr=${c.id}`
		};
	}

	// ───────── 홈 · 메뉴 숫자(배지 = 홈 숫자 · §1-1) ─────────

	get counts() {
		const v = this.payouts;
		const fk = (k: FailKind) => v.filter((x) => x.failKind === k);
		const tx = this.taxesRaw;
		return {
			check: fk('check'),
			ops: fk('ops'),
			/** 계좌 확인 필요 — 보류 이유 기준(예금주 불일치 · 크리에이터가 아직 다시 안 냄) */
			account: v.filter((x) => x.holdKinds.includes('account')),
			retry: fk('retry').length,
			sending: v.filter((x) => x.tabs.includes('sending')).length,
			taxChk: this.taxes.filter((t) => t.status === 'chk'),
			taxOverdue: tx.filter((t) => t.overdue).length,
			taxRedo: tx.filter((t) => t.status === 'redo').length,
			/** 크리에이터 차례(제출 전 · 다시 제출 필요) — 지급 › 세금계산서 건수 · 상단 지급 배지 */
			taxLate: tx.filter((t) => t.status === 'none' || t.status === 'redo').length,
			settleWait: this.creatorsRaw.filter((c) => c.settle === 'wait').length,
			/** 정산 정보 확인 대기 중 계좌 확인 필요 실패가 걸린 크리에이터 — 확인하면 다음 자동 이체(영업일 오후 1시)에 다시 보낸다 */
			settleAcct: fk('account').filter((p) => this.creator(p.creatorId).settle === 'wait').length
		};
	}

	get nav(): Record<string, NavBadge> {
		const c = this.counts;
		const o = OTHER_COUNTS;
		return {
			products: { n: products.counts.newReview + products.counts.revReview, hot: false },
			creators: { n: creatorCounts.counts.settleWait + creatorCounts.counts.inviteAsk, hot: false },
			orders: { n: orderCounts.counts.ebutFail, hot: orderCounts.counts.ebutFail > 0 },
			// CS 배지 — 서버 합계 · 빨강 그대로(0143 myr_app_admin_cs_counts todo · urgent — CS 하위 화면 배지와 같은 응답)
			cs: { n: csCounts.counts.todo, hot: csCounts.counts.urgent },
			talk: { n: talk.counts.waiting, hot: false },
			// 정산 배지 = 제조금액 없음 탭 건수(0146 myr_app_admin_ledger_counts)
			settle: { n: ledgerCounts.counts.noMfg, hot: false },
			// 세금계산서는 지급 안 하위 화면(시안 2026-12-01) — 지급 배지에 확인 대기 · 기한 지남을 더한다
			payouts: { n: c.check.length + c.ops.length + c.account.length + c.taxChk.length + c.taxLate, hot: c.check.length + c.ops.length + c.account.length + c.taxOverdue > 0 }
		};
	}

	/** 홈(시안 "MYR Admin" · "MYR Admin PC" 홈 · 2026-11-24) — 화면은 이 값만 그린다.
	 *  ① 히어로: 10월분 아직 지급하지 않은 금액 · 지급 합계 · 지급 완료 · 운영 확인 필요 · 토스 지급 가능 잔액(다음 실행에 보낼 금액보다 적으면 "₩○ 모자라요") · 들어올 예정
	 *  ② 세금계산서 확인 대기(확인하면 다음 자동 이체에 지급) · 심사 대기 상품
	 *  ③ 처리할 일 — 메뉴 8줄 고정 순서 · 빨강 칩 수 = 급한 일
	 *  ④ 정산 일정 — 회차 둘(10월분 지급 흐름 · 11월분 확정 전) × 4단계 · 단계 상태 끝남 · 진행 중 · 아직 */
	get home() {
		const c = this.counts;
		const o = OTHER_COUNTS;
		const pc = products.counts;
		const v = this.payouts.filter((x) => x.amount);
		const paid = v.filter((x) => x.tabs.includes('paid'));
		const total = v.reduce((a, x) => a + x.amount, 0);
		const done = paid.reduce((a, x) => a + x.amount, 0);
		const opsN = c.check.length + c.ops.length;
		const plan = this.runPlan;
		// 다음 실행에 보내야 할 금액(지급 가능 안에 든 것 + 모자라 넘어가는 것) — 잔액과 비교
		const due = this.payoutsRaw.filter((p) => plan.send.includes(p.id) || plan.defer.includes(p.id)).reduce((a, p) => a + p.amount, 0);
		const { available, pending } = this.provider;
		const short = Math.max(0, due - available);
		const payDay = NOW.beforeRun ? '오늘' : '다음 영업일';
		const tx = this.taxesRaw;
		const late = tx.filter((t) => t.status === 'none' || t.status === 'redo').length;
		const chk = c.taxChk.length;

		const chip = (label: string, n: number, tone: HomeChip['tone'], href: string): HomeChip | null => (n ? { label, n, tone, href } : null);
		const row = (key: string, name: string, icon: string, href: string, chips: (HomeChip | null)[]): HomeRow => {
			const cs = chips.filter((x): x is HomeChip => !!x);
			return { key, name, icon, href, chips: cs, tone: cs.some((x) => x.tone === 'red') ? 'red' : cs.some((x) => x.tone === 'orange') ? 'orange' : 'grey' };
		};
		const rows: HomeRow[] = [
			row('products', '상품', 'm_products', '/products', [
				chip('신규 심사', pc.newReview, 'orange', '/products?tab=review'),
				chip('수정 심사', pc.revReview, 'orange', '/products?tab=review')
			]),
			row('orders', '주문 · 배송', 'm_orders', '/orders', [
				chip('이벗 발주 실패', orderCounts.counts.ebutFail, 'red', '/orders?tab=paid'),
				// 일부 줄만 보낸 주문(남은 줄은 결제 완료 탭)도 예외일 수 있어 전체 탭으로 연다(시안은 배송 중 탭 · 2026-12-02)
				chip('배송 완료 예외', orderCounts.counts.noDelivered, 'orange', '/orders?tab=all')
			]),
			row('cs', 'CS', 'm_claims', '/cs', [
				chip('환불 실패', csCounts.counts.refundFailed, 'red', '/cs?tab=refunds'),
				chip('회수 신청 실패', csCounts.counts.pickupFailed, 'red', '/cs?tab=all'),
				chip('교환 발주 실패', csCounts.counts.reshipFailed, 'red', '/cs?tab=exchanges'),
				chip('회수 확인 필요', csCounts.counts.claimCollect, 'orange', '/cs?tab=collect')
			]),
			row('talk', '파트너팀 톡', 'm_talk', '/talk', [chip('답할 차례', talk.counts.waiting, 'orange', '/talk?tab=wait')]),
			row('creators', '크리에이터', 'm_creators', '/creators', [
				chip('사업자 · 정산 정보 확인 대기', creatorCounts.counts.settleWait, 'orange', '/creators?tab=wait'),
				chip('토스 인증 대기', creatorCounts.counts.tossWait, 'grey', '/creators?tab=wait')
			]),
			row('settle', '정산', 'm_settle', '/settle', [
				chip('제조금액 미입력', ledgerCounts.counts.noMfg, 'red', '/settle?tab=none')
			]),
			row('payouts', '지급', 'm_payouts', '/payouts', [
				chip('운영 확인 필요', opsN, 'red', '/payouts?tab=fail'),
				chip('계좌 확인 필요', c.account.length, 'orange', '/payouts?tab=hold')
				// 재시도 대기(자동으로 다시 보냄) · 지급 보류(크리에이터 · 다른 화면에서 풀림)는 운영 할 일이 아니라 뺐다(2026-12-01)
			]),
			// 세금계산서 — 확인 대기가 운영 할 일이라 먼저 · 빨강(확인해야 지급된다) · 기한 지남(크리에이터 차례)은 뒤로 · 주황 숫자(계좌 확인 필요와 같은 모양 · 2026-12-01)
			row('tax', '세금계산서', 'm_tax', '/payouts/tax', [
				chip('확인 대기', chk, 'red', '/payouts/tax?tab=chk'),
				chip('기한 지남', late, 'orange', tx.some((t) => t.status === 'none') ? '/payouts/tax?tab=none' : '/payouts/tax?tab=redo')
			])
		];
		const hot = rows.reduce((a, r) => a + r.chips.filter((x) => x.tone === 'red').length, 0);

		// 정산 일정 — 10월분 지급 흐름(지급 건이 있는 크리에이터 기준)
		const conf = v.length;
		const txs = tx.filter((t) => v.some((p) => p.creatorId === t.creatorId));
		const sub = txs.filter((t) => t.status !== 'none').length;
		const okN = txs.filter((t) => t.status === 'ok').length;
		const heldN = settle.counts.heldLines;
		const exc = opsN + c.account.length + c.retry;
		const pct = (a: number, b: number) => Math.round((a / (b || a || 1)) * 100);
		const curSteps: Omit<HomeStep, 'state' | 'pill'>[] = [
			{ no: '1', title: '정산 확정', when: '11월 1일 오후 1시 · 자동', val: String(conf), of: '건', pct: 100, desc: heldN ? `제조금액 미입력 ${heldN}개 상품은 다음 회차로` : '보류 없이 확정됐어요', tone: heldN ? 'orange' : 'plain', href: '/settle/rounds' },
			{ no: '2', title: '세금계산서 제출', when: '11월 10일까지 · 크리에이터', val: String(sub), of: `/ ${conf}`, pct: pct(sub, conf), desc: late ? `기한 지남 ${late}명` : '모두 냈어요', tone: late ? 'red' : 'plain', href: tx.some((t) => t.status === 'none') ? '/payouts/tax?tab=none' : '/payouts/tax?tab=redo' },
			{ no: '3', title: '수취 확인', when: '제출되는 대로 · 운영', val: String(okN), of: `/ ${conf}`, pct: pct(okN, conf), desc: chk ? `확인 대기 ${chk}건` : '확인할 게 없어요', tone: chk ? 'orange' : 'plain', href: '/payouts/tax?tab=chk' },
			{ no: '4', title: '자동 이체', when: '영업일 오후 1시 · 자동', val: String(paid.length), of: `/ ${conf}`, pct: pct(paid.length, conf), desc: `${payDay} ${plan.send.length}건 예정 · 송금 중 ${c.sending} · 예외 ${exc}`, tone: exc ? 'red' : 'plain', href: exc ? '/payouts?tab=fail' : '/payouts?tab=ready' }
		];
		// 단계 상태(시안 2026-11-24) — 끝남(✓) · 진행 중(강조 · "진행 중") · 아직(흐리게)
		const curSt: HomeStep['state'][] = [
			'done',
			sub === conf ? 'done' : 'now',
			okN === conf ? 'done' : sub ? 'now' : 'wait',
			paid.length === conf ? 'done' : okN || paid.length ? 'now' : 'wait'
		];
		// 다음 회차(11월분) — 매월 1일 오후 1시에 확정되기 전까지는 일정만(값 없음 · "확정 전")
		const nextSteps: Omit<HomeStep, 'state' | 'pill'>[] = [
			{ no: '1', title: '정산 확정', when: `${o.settle.nextAt} · 자동`, val: `D-${o.settle.dday}`, of: '', pct: 0, desc: '11월 판매분을 자동으로 계산하고 확정해요', tone: 'plain', href: '/settle' },
			{ no: '2', title: '세금계산서 제출', when: '12월 10일까지 · 크리에이터', val: '—', of: '', pct: 0, desc: '정산이 확정되면 크리에이터에게 안내가 가요', tone: 'plain', href: '/payouts/tax' },
			{ no: '3', title: '수취 확인', when: '제출되는 대로 · 운영', val: '—', of: '', pct: 0, desc: '제출된 건부터 확인해요', tone: 'plain', href: '/payouts/tax' },
			{ no: '4', title: '자동 이체', when: '영업일 오후 1시 · 자동', val: '—', of: '', pct: 0, desc: '수취 확인된 건부터 건마다 나가요', tone: 'plain', href: '/payouts' }
		];
		const withSt = (list: Omit<HomeStep, 'state' | 'pill'>[], st: HomeStep['state'][], nowPill: string): HomeStep[] =>
			list.map((x, i) => ({ ...x, state: st[i], pill: st[i] === 'now' ? nowPill : null }));
		const cycles: HomeCycle[] = [
			{ key: 'cur', label: '10월분', steps: withSt(curSteps, curSt, '진행 중') },
			{ key: 'next', label: '11월분', steps: withSt(nextSteps, ['now', 'wait', 'wait', 'wait'], '확정 전') }
		];

		return {
			heroLabel: '10월분 · 아직 지급하지 않은 금액',
			heroValue: won(total - done),
			payHref: c.check.length + c.ops.length + c.retry ? '/payouts?tab=fail' : '/payouts?tab=hold',
			heroStats: [
				{ k: '지급 합계', v: won(total), warn: false },
				{ k: '지급 완료', v: `${paid.length}/${conf}건`, warn: false },
				{ k: '운영 확인 필요', v: `${opsN}건`, warn: opsN > 0 }
			],
			bal: won(available),
			balNote: short ? `${won(short)} 모자라요` : '충분해요',
			balShort: short > 0,
			// 모자란 건은 실패가 아니다 — 지급 대기 그대로 다음 영업일 자동 이체로(§11 "잔액")
			balMore: short ? `모자란 ${plan.defer.length}건은 다음 영업일에 자동으로 보내요` : null,
			pend: pending ? won(pending) : null,
			// 확인할 게 없으면 회색 카드(급해 보이지 않게)
			tax: { n: chk, tone: chk ? 'orange' : 'grey', when: chk ? `지금 확인하면 ${payDay} 오후 1시 지급` : null },
			review: { n: pc.newReview + pc.revReview, sub: `신규 ${pc.newReview} · 수정 ${pc.revReview}`, href: '/products?tab=review' },
			rows,
			hot,
			hotText: hot ? `급한 일 ${hot}가지` : '급한 일이 없어요',
			cycles,
			stepsNote: '지급은 매월 1일 한 번이 아니라 세금계산서가 확인된 다음 자동 이체(영업일 오후 1시)에 건마다 나가요.'
		};
	}

	// ───────── 동작(RPC 자리) — 결과 문구를 돌려준다 ─────────

	private patchPayout(id: string, f: (p: PayoutRaw) => Partial<PayoutRaw>, log: { text: string; who?: string }) {
		this.payoutsRaw = this.payoutsRaw.map((p) => (p.id === id ? { ...p, ...f(p), log: [...p.log, { at: stamp(), text: log.text, who: log.who ?? me() }] } : p));
	}

	/** 토스 잔액 새로고침(GET /v2/balances) — 목: 정산 전이던 돈이 정산돼 지급 가능으로 넘어온 것으로 */
	refreshBalance() {
		const { available, pending } = this.provider;
		this.provider = { ...this.provider, available: available + pending, pending: 0 };
		return `토스 잔액을 다시 불러왔어요 · 지급 가능 ${won(available + pending)}`;
	}

	resend(id: string): { ok: boolean; msg: string } {
		if (this.resendClosed) return { ok: false, msg: this.resendClosed };
		const p = this.payoutsRaw.find((x) => x.id === id)!;
		const { available } = this.provider;
		if (available < p.amount) return { ok: false, msg: `지급 가능 잔액이 모자라요 — 잔액 ${won(available)} · 필요 ${won(p.amount)}` };
		this.provider = { ...this.provider, available: available - p.amount };
		this.patchPayout(
			id,
			(x) => ({ fail: null, queries: [], sending: { at: stamp(), why: '운영 다시 보내기' }, tries: x.tries + 1, attempts: [...x.attempts, { at: stamp(), result: '송금 중', tone: 'orange', raw: `POST /v2/payouts · REQUESTED · Idempotency-Key myr-po-${x.id}-${x.tries + 1}` }] }),
			{ text: '다시 보내기 · 송금 중' }
		);
		return { ok: true, msg: `${this.creator(p.creatorId).name}에게 다시 보냈어요 · 송금 중` };
	}

	hold(id: string, memo: string) {
		this.patchPayout(id, () => ({ opsHold: { memo, by: `${me()} · ${stamp()}` } }), { text: `운영 보류 · ${memo}` });
		return `지급 건을 보류했어요 · ${runDay()} 오후 1시 이체에서 빠져요`;
	}

	release(id: string) {
		this.patchPayout(id, () => ({ opsHold: null }), { text: '운영 보류 해제' });
		const v = this.payoutView(this.payoutsRaw.find((x) => x.id === id)!);
		return v.holdKinds.length ? '운영 보류를 풀었어요 · 다른 이유로 아직 지급 보류예요' : v.failKind ? '보류를 풀었어요 · 실패 건은 그대로예요' : '보류를 풀었어요 · 바로 지급 대기로 바뀌었어요';
	}

	/** 지급 완료 기록(예외 처리 · §11-2) — 결과 확인 필요를 토스에서 "나갔다"로 확인했거나 직접 이체했을 때. 거절은 문구로 돌려준다 */
	recordPaid(id: string, date: string, typed: number): { ok: boolean; msg: string } {
		const p = this.payoutsRaw.find((x) => x.id === id)!;
		if (p.paid) return { ok: false, msg: `이미 ${p.paid.at}에 지급 완료로 기록됐어요` };
		if (!date) return { ok: false, msg: '이체한 날을 골라 주세요' };
		if (date > TODAY) return { ok: false, msg: '이체한 날은 오늘보다 뒤일 수 없어요' };
		if (date < SETTLED_ON) return { ok: false, msg: '이체한 날이 정산 계산일(11월 1일) 전이에요' };
		if (!typed) return { ok: false, msg: '보낸 금액을 적어 주세요' };
		if (typed !== p.amount) return { ok: false, msg: this.recordDiff(id) };
		const [, m, d] = date.split('-').map(Number);
		const dt = `${m}월 ${d}일`;
		this.patchPayout(id, () => ({ fail: null, queries: [], paid: { at: `${dt} 이체`, by: '운영 확인', manual: true } }), { text: `지급 완료 기록 · ${dt} 이체 · ${won(p.amount)}` });
		return { ok: true, msg: `${this.creator(p.creatorId).name} 지급을 ${dt} 지급 완료로 기록했어요` };
	}
	/** 보낸 금액이 다를 때 문구 — 입력하는 동안 바로 보여 준다 */
	recordDiff(id: string) {
		const p = this.payoutsRaw.find((x) => x.id === id)!;
		return `보낸 금액이 지급 건 금액(${won(p.amount)})과 달라요`;
	}

	/** 토스 결과 조회(GET /v2/payouts/{id}) — 송금 중 건의 실제 상태. 목은 queryQueue 앞에서 하나씩 꺼낸다(비면 COMPLETED).
	 *  완료 → 지급 완료 · 처리 중 → 송금 중 그대로 · 실패 → 실패 종류 · 접수 안 됨 → 운영 조치 필요(다시 보내도 안전) · 응답 없음 → 그대로(조회 기록만) */
	query(id: string): PayoutQueryResult {
		const p = this.payoutsRaw.find((x) => x.id === id)!;
		const [head, ...rest] = p.queryQueue ?? [];
		// 문자열 FAILED 는 종류 없이 실패 확정 — 운영 조치 필요(시안 기본값)
		const r = head === 'FAILED' ? { r: 'FAILED' as const, kind: 'ops' as FailKind, why: '이체 실패' } : (head ?? 'COMPLETED');
		const at = stamp();
		const base = { queryQueue: rest };
		if (r === 'TIMEOUT') {
			this.patchPayout(id, (x) => ({ ...base, queries: [...(x.queries ?? []), { at, text: '토스 응답 없음' }] }), { text: '결과 조회 · 토스가 응답하지 않았어요 · 자동 확인은 계속해요' });
			return 'TIMEOUT';
		}
		if (r === 'IN_PROGRESS') {
			this.patchPayout(id, (x) => ({ ...base, queries: [], fail: null, sending: x.sending ?? { at: x.fail?.at ?? at, why: '토스 처리 중' } }), { text: '결과 조회 · 토스 처리 중 · 송금 중' });
			return 'IN_PROGRESS';
		}
		if (r === 'NOT_FOUND') {
			this.patchPayout(id, () => ({ ...base, queries: [], sending: null, fail: { kind: 'ops', at, why: '토스에 접수되지 않은 요청', safe: true } }), { text: '결과 조회 · 토스에 접수되지 않음 · 다시 보낼 수 있어요' });
			return 'NOT_FOUND';
		}
		if (r !== 'COMPLETED') {
			this.patchPayout(id, (x) => ({ ...base, queries: [], sending: null, fail: { kind: r.kind, at, why: r.why }, attempts: [...x.attempts, { at, result: `실패 · ${FAIL_META[r.kind].label}`, tone: 'red', raw: `GET /v2/payouts · FAILED · ${r.why}` }] }), { text: `결과 조회 · 토스 실패 확정 · ${r.why}` });
			return 'FAILED';
		}
		this.patchPayout(id, () => ({ ...base, queries: [], fail: null, sending: null, paid: { at: '11월 17일 이체', by: '결과 조회로 확인', manual: false } }), { text: '결과 조회 · 이체 완료로 확인 · 지급 완료' });
		return 'COMPLETED';
	}
	/** 결과 조회 창 — 조회 전(계좌 · 토스 요청 번호 · 지금 상태 · 조회 기록) */
	queryInfo(id: string) {
		const v = this.payoutView(this.payoutsRaw.find((x) => x.id === id)!);
		const q = v.queries ?? [];
		const last = q[q.length - 1];
		const unk = !v.sending;
		return {
			title: '토스 결과 조회',
			desc: `${v.name} · ${won(v.amount)} · ${v.sending?.at ?? v.fail?.at ?? ''} 요청`,
			rows: [
				{ k: '계좌', v: v.account },
				{ k: '토스 요청 번호', v: v.tossRef ?? '—' },
				{ k: '지금 상태', v: unk ? (v.fail?.why ?? '—') : '송금 중 · 토스 처리 중', tone: unk ? ('red' as const) : ('orange' as const) },
				...(last ? [{ k: '조회 기록', v: `${q.length}번 · 마지막 ${last.at} · ${last.text}` }] : [])
			],
			warn: unk ? '결과를 확인하기 전에 다시 보내면 두 번 지급될 수 있어요' : null,
			info: '토스페이먼츠에 이 지급 요청의 실제 상태를 조회해요'
		};
	}
	/** 결과 조회 뒤 창 — 토스 상태 · 지급 상태 · 실패 사유 · 안내 */
	queryDone(id: string, res: PayoutQueryResult) {
		const v = this.payoutView(this.payoutsRaw.find((x) => x.id === id)!);
		const q = v.queries ?? [];
		const R: Record<PayoutQueryResult, [string, string, string]> = {
			COMPLETED: ['이체 완료로 확인했어요', '지급 완료 (COMPLETED)', '지급 완료로 바꿨어요 · 다시 보낼 필요가 없어요'],
			IN_PROGRESS: ['토스가 아직 처리 중이에요', '처리 중 (IN_PROGRESS)', '송금 중으로 두었어요 · 결과가 나오면 자동으로 바뀌어요 · 그동안은 다시 보낼 수 없어요'],
			FAILED: ['이체 실패로 확정됐어요', '실패 (FAILED)', `돈이 나가지 않았어요 · ${v.failKind === 'retry' ? '다음 영업일 오후 1시에 자동으로 다시 보내요' : v.failKind === 'account' ? '크리에이터가 정산 계좌를 고쳐야 해요' : '원인을 해결한 뒤 다시 보내세요'}`],
			NOT_FOUND: ['토스에 접수되지 않은 요청이에요', '요청 없음', '돈이 나가지 않았어요 · 다시 보내도 두 번 지급되지 않아요'],
			TIMEOUT: ['토스가 응답하지 않았어요', '알 수 없음 · 조회 응답 없음', '상태를 그대로 두었어요 · 다시 보내기는 계속 잠겨 있어요 — 잠시 뒤 다시 조회하고, 계속 안 되면 토스 상점관리자에서 확인하세요']
		};
		const [title, toss, info] = R[res];
		const st = v.headChips[0];
		return {
			title,
			desc: `${v.name} · ${won(v.amount)}`,
			rows: [
				{ k: '토스 상태', v: toss },
				{ k: '지급 상태', v: st?.label ?? '—', tone: st?.tone },
				...(res === 'FAILED' && v.fail ? [{ k: '실패 사유', v: v.fail.why }] : []),
				...(res === 'TIMEOUT' && q.length ? [{ k: '조회 기록', v: `${q.length}번 · 마지막 ${q[q.length - 1].at}` }] : [])
			],
			info
		};
	}

	confirmTax(id: string) {
		const t = this.taxesRaw.find((x) => x.id === id)!;
		this.taxesRaw = this.taxesRaw.map((x) => (x.id === id ? { ...x, status: 'ok', waited: null, log: [...x.log, { at: stamp(), text: '수취 확인', who: me() }] } : x));
		const v = this.payoutView(this.payoutsRaw.find((p) => p.id === t.payoutId)!);
		this.patchPayout(t.payoutId, () => ({}), { text: v.holdKinds.length ? `세금계산서 확인 · ${v.holdText}으로 계속 보류` : `세금계산서 확인 · 지급 대기 · ${runDay()} 오후 1시 자동 이체 예정` });
		return v.holdKinds.length ? `확인했어요 · ${v.holdText}이라 계속 보류돼요` : `확인했어요 · ${runDay()} 오후 1시에 자동으로 지급돼요`;
	}

	redoTax(id: string, why: string) {
		this.taxesRaw = this.taxesRaw.map((x) => (x.id === id ? { ...x, status: 'redo', redoWhy: why, sentTotal: null, waited: null, log: [...x.log, { at: stamp(), text: `다시 제출 요청 · ${why}`, who: me() }] } : x));
		return '다시 제출을 요청했어요 · 크리에이터 정산 화면에 사유가 보여요';
	}

	verifySettle(id: string) {
		this.creatorsRaw = this.creatorsRaw.map((c) => (c.id === id ? { ...c, settle: 'ok', resubmitNote: null, log: [...c.log, { at: stamp(), text: '사업자 · 정산 정보 확인 완료', who: me() }] } : c));
		// 계좌 확인 필요 실패는 확인된 새 계좌로 다음 자동 이체(영업일 오후 1시)에 다시 보낸다(실패 기록은 지우고 대기로)
		const moved: string[] = [];
		this.payoutsRaw.filter((p) => p.creatorId === id && p.fail?.kind === 'account').forEach((p) => {
			this.patchPayout(p.id, () => ({ fail: null }), { text: '정산 정보 확인 · 새 계좌로 다음 자동 이체(영업일 오후 1시)에 다시 보내요' });
		});
		this.payoutsRaw.filter((p) => p.creatorId === id && p.amount && !p.paid).forEach((p) => {
			const v = this.payoutView(p);
			moved.push(v.chips.map((x) => x.label).join(' · '));
		});
		return moved.length ? `확인했어요 · 이 크리에이터의 지급 건 ${moved.length}건이 ${moved[0]}로 바뀌었어요` : '확인했어요';
	}

	redoSettle(id: string, why: string) {
		this.creatorsRaw = this.creatorsRaw.map((c) => (c.id === id ? { ...c, settle: 'redo', redoWhy: why, log: [...c.log, { at: stamp(), text: `다시 입력 요청 · ${why}`, who: me() }] } : c));
		return '다시 입력을 요청했어요 · 크리에이터 콘솔에 사유가 보여요';
	}
}

export const server = new MockServer();
export { NOW, ME };
