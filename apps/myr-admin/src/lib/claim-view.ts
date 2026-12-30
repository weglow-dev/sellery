/**
 * 운영 콘솔 교환 · 환불 화면 — 서버 응답(0143 · 0144 `myr_app_admin_claim_list` · `myr_app_admin_claim` · `myr_app_admin_cs_counts`)을 화면 모양으로(목록 · 상세 · 승인 창 · 결과 문구).
 * `$env` · `$app` 을 import 하지 않는 순수 모듈 — `src/test/claim-view.test.ts`.
 * 판정은 서버 값 그대로(백엔드 원칙 1): 지금 상태 `phase`(myr_admin_claim_phase — 회수 확인 필요 · 회수 신청 실패 · 환불 실패 …) · 속한 곳 `home_tab` ·
 * 처리 방법 선택지 · 회수 필요 · 환불 여부(option_collects · option_deductions) · 예상 금액(refundQuote) · 회수 상태 · 환불 실패 횟수 · 메시지 한도 ·
 * 교환 발송 상태 · 방법 · 다음 발주 시각(0144 myr_claim_reship_state · _route · myr_prepare_next_run) · [송장 직접 입력] 허용(reship_typable). 여기서는 글자 · 칩 · 버튼만 고른다.
 */
import type { Claim, ClaimApproveNext, ClaimQuotes, ClaimReshipRoute, ClaimReshipState, Resolution } from '@sellery/myr-core/claim-rules';
import { resolutionOption } from '@sellery/myr-core/claim-rules';
import { displayCode } from '@sellery/myr-core/order-view';
import { trackingUrl } from '@sellery/myr-core/ship-rules';
import { won } from './format';
import { kstStamp, thumbOf } from './product-view';
import type { AdminClaimBrief } from './inquiry-view';
import type { Chip, LogEntry, Tone } from './mock/types';

export type ClaimTab = 'exchanges' | 'refunds' | 'collect' | 'done' | 'all';
export const CLAIM_TABS: ClaimTab[] = ['exchanges', 'refunds', 'collect', 'done', 'all'];
export const isClaimTab = (v: unknown): v is ClaimTab => CLAIM_TABS.includes(v as ClaimTab);

/** 0143 myr_admin_claim_phase(0144 교환 발주 실패 reship_failed) */
export type ClaimPhase = 'waiting' | 'pickup' | 'pickup_failed' | 'collect' | 'refund' | 'refund_failed' | 'reship' | 'reship_failed' | 'progress' | 'done' | 'rejected';
/** 0143 myr_admin_claim_home_tab */
export type ClaimHome = 'exchanges' | 'refunds' | 'done' | 'inq_claims' | 'inq_answered';

/** 0143 myr_admin_claim_row = 0140 줄 + 상태 · 처리 방법 · 회수 · 환불 실패 · 금액 */
export type AdminClaimRow = AdminClaimBrief & {
	phase: ClaimPhase;
	home_tab: ClaimHome;
	resolution: Resolution | null;
	needs_refund: boolean;
	needs_collect: boolean;
	needs_reship: boolean;
	decided_role: 'seller' | 'admin' | null;
	done_at: string | null;
	amount: number;
	refund_amount: number | null;
	courier: string | null;
	pickup: { state: string | null; route: 'ebut' | 'manual' | null; code: string | null; at: string | null; failed_at: string | null; tracking_no: string | null; tracking_at: string | null };
	refund_fail: { failed: boolean; count: number; at: string | null; reason: string | null };
	/** 교환 발송(0144) — 상태 · 방법은 서버 값 · next_run = 다음 이벗 발주 시각(발주 예정 · 실패일 때만) */
	reship: { state: ClaimReshipState | null; route: ClaimReshipRoute | null; courier: string | null; tracking_no: string | null; next_run: string | null };
};
/** 목록 응답 — 탭 숫자 · 회수 확인 필요(그중 환불 · 그중 재발송 — 셋 다 서버가 센다) · 줄 */
export type AdminClaimList = { tabs: Record<ClaimTab, number>; collect: number; collect_refund: number; collect_reship: number; rows: AdminClaimRow[] };
export type AdminClaimLog = { at: string; action: string; detail: Record<string, unknown> };
/** [회수 완료]를 어떻게 누를 수 있나 — 서버 collect_mode(0143 myr_claim_collect_mode · 회수 완료 RPC 거절과 같은 함수).
 *  ready = 회수 운송장 나옴 · 직접 회수([회수 완료]) · no_tracking = 회수 신청 실패 · 운송장 대기([운송장 없이 회수 완료]) · null = 못 누름 */
export type ClaimCollectMode = 'ready' | 'no_tracking' | null;
export const collectModeOf = (v: unknown): ClaimCollectMode => (v === 'ready' || v === 'no_tracking' ? v : null);
export type AdminClaimDetail = {
	row: AdminClaimRow;
	claim: Claim;
	messageMax: number;
	collectMode: ClaimCollectMode;
	/** 처리 방법마다 승인하면 일어나는 일 — 서버 option_next(0143 myr_claim_approve_next · 승인 응답 next 와 같은 함수) */
	optionNext: Partial<Record<Resolution, ClaimApproveNext>>;
	/** [송장 직접 입력] — 서버 reship_typable(0144 myr_claim_reship_typable · 직접 입력 RPC 거절과 같은 함수) */
	reshipTypable: boolean;
	log: AdminClaimLog[];
	photoUrls: string[];
	quotes: ClaimQuotes;
};

/* ---------------- 글자 ---------------- */

const KST_MS = 9 * 3600 * 1000;
const DOW = ['일', '월', '화', '수', '목', '금', '토'];
/** "12월 30일(화)" */
export function kstDay(iso: string | null | undefined): string {
	const t = iso ? Date.parse(iso) : NaN;
	if (!Number.isFinite(t)) return '—';
	const d = new Date(t + KST_MS);
	return `${d.getUTCMonth() + 1}월 ${d.getUTCDate()}일(${DOW[d.getUTCDay()]})`;
}
/** "12월 31일(수) 오전 11시" — 서버가 준 시각 그대로(발주 시각을 화면이 정하지 않는다) */
export function kstAt(iso: string | null | undefined): string {
	const t = iso ? Date.parse(iso) : NaN;
	if (!Number.isFinite(t)) return '—';
	const h = new Date(t + KST_MS).getUTCHours();
	return `${kstDay(iso)} ${h < 12 ? '오전' : '오후'} ${h % 12 === 0 ? 12 : h % 12}시`;
}
const TAB_NAME: Record<ClaimTab, string> = { exchanges: '교환', refunds: '환불', collect: '회수 확인 필요', done: '완료', all: '전체' };
const EMPTY: Record<ClaimTab, string> = {
	exchanges: '진행 중인 교환이 없어요',
	refunds: '진행 중인 환불이 없어요',
	collect: '회수 확인을 기다리는 요청이 없어요',
	done: '완료한 요청이 없어요',
	all: '교환 · 환불 요청이 없어요'
};
export const PROXY_NOTE = '운영이 대신 처리해요 — 고객 메일은 크리에이터가 처리할 때와 같아요';
const KIND: Record<AdminClaimRow['claim_kind'], string> = { refund: '환불', exchange: '교환' };

/** 처리 방법 이름(시안) — 서버 값(환불이 나가나 · 회수가 필요한가)으로: 환불(회수 없이) · 반품(회수 후 환불) · 재발송(회수 없이) · 회수 후 재발송 */
export function routeName(refunds: boolean, collects: boolean): string {
	if (refunds) return collects ? '반품' : '환불';
	return collects ? '회수 후 재발송' : '재발송';
}
const decided = (r: Pick<AdminClaimRow, 'phase'>) => r.phase !== 'waiting';
const who = (r: Pick<AdminClaimRow, 'decided_role' | 'seller'>) => (r.decided_role === 'admin' ? '운영' : (r.seller?.name ?? '크리에이터'));

/** 첫 칩 — 승인 전 · 반려는 고객이 요청한 종류, 승인 뒤는 처리 방법 이름 · 환불 쪽은 주황 */
export function kindChip(r: AdminClaimRow): Chip {
	if (r.phase === 'waiting' || r.phase === 'rejected') return { label: KIND[r.claim_kind], tone: r.claim_kind === 'refund' ? 'orange' : 'plain' };
	return { label: routeName(r.needs_refund, r.needs_collect), tone: r.needs_refund ? 'orange' : 'plain' };
}
/** 지금 상태 칩 — 주황 운영 할 일 · 빨강 막힘 · 민트 자동 진행 · 회색 끝 · 회수 운송장 전 · 환불 진행 중에는 칩 없음 */
export function stateChip(r: AdminClaimRow): Chip | null {
	switch (r.phase) {
		case 'waiting':
			return r.overdue ? { label: '답변 기한 지남', tone: 'red' } : { label: '크리에이터 답변 대기', tone: 'grey' };
		case 'pickup_failed':
			return { label: '회수 신청 실패', tone: 'red' };
		case 'collect':
			return { label: '회수 확인 필요', tone: 'orange' };
		case 'refund_failed':
			return { label: '환불 실패', tone: 'red' };
		case 'reship':
			return { label: '자동 발송', tone: 'mint' };
		case 'reship_failed':
			return { label: '교환 발주 실패', tone: 'red' };
		case 'done':
			return { label: r.needs_refund ? '환불 완료' : '교환 완료', tone: 'grey' };
		case 'rejected':
			return { label: '반려', tone: 'grey' };
		default:
			return null;
	}
}
/** 운영이 직접 눌러야 하는 일 — 없으면 null */
export function claimTodo(r: AdminClaimRow): { t: string; tone: Tone } | null {
	switch (r.phase) {
		case 'pickup_failed':
			return { t: '회수 다시 신청', tone: 'red' };
		case 'collect':
			return { t: '회수 확인', tone: 'orange' };
		case 'refund_failed':
			return { t: '환불 다시', tone: 'red' };
		case 'reship_failed':
			return { t: '이벗 상품 확인', tone: 'red' };
		case 'waiting':
			return r.overdue ? { t: '대신 승인 · 반려', tone: 'orange' } : null;
		default:
			return null;
	}
}
/** 운영 할 일이 없을 때 "없음 · …" */
const IDLE: Partial<Record<ClaimPhase, string>> = {
	waiting: '없음 · 크리에이터 답변 대기',
	pickup: '없음 · 회수 운송장 수집 대기',
	refund: '없음 · 환불 자동 진행',
	reship: '없음 · 이벗 자동 진행'
};
/** "택배사 운송장" 한 줄 — 값이 없으면 null(표시만 · 회수가 어디까지 왔는지는 서버 pickup.state · route 로 고른다) */
const courierNo = (courier: string | null, no: string | null): string | null => (no ? `${courier ?? '택배'} ${no}` : null);
const pickupTracking = (r: Pick<AdminClaimRow, 'courier' | 'pickup'>) => courierNo(r.courier, r.pickup.tracking_no);

/** 목록 둘째 줄 진행 문구 — 회수가 어디까지 왔는지는 서버 회수 상태(pickup.state · 0142 myr_claim_pickup_state)로 */
function claimEvt(r: AdminClaimRow): string {
	if (r.phase === 'pickup') return r.pickup.state === 'requested' ? (r.pickup.code ? `회수 접수 ${r.pickup.code}` : '회수 접수됨') : '이벗 회수 신청 대기';
	if (r.phase === 'collect') return r.pickup.state === 'tracking' ? `회수 운송장 ${pickupTracking(r) ?? ''}`.trim() : '운영 직접 회수';
	if (r.phase === 'refund_failed') return `환불 ${r.refund_fail.count}번 실패`;
	// 교환 발송 — 어디까지 왔는지는 서버 교환 발송 상태(reship.state · 0144 myr_claim_reship_state)
	if (r.phase === 'reship_failed') return '이벗 교환 발주 실패';
	if (r.phase === 'reship') {
		if (r.reship.state === 'shipping') return `배송 중 · ${courierNo(r.reship.courier, r.reship.tracking_no) ?? ''}`.trim();
		if (r.reship.state === 'registered') return '교환 발주 완료 · 오후 6시 운송장 수집';
		return `${kstAt(r.reship.next_run)} 이벗 교환 발주`;
	}
	return '';
}
/** 목록 오른쪽 둘째 줄 */
function claimRightSub(r: AdminClaimRow): string {
	const todo = claimTodo(r);
	if (todo && r.phase !== 'collect') return todo.t;
	switch (r.phase) {
		case 'waiting':
			return r.due ? `${kstDay(r.due.at)}까지 답변` : '';
		case 'collect':
			return r.pickup.state === 'tracking' ? '택배 조회 후 회수 확인' : '직접 회수 후 확인';
		case 'pickup':
			return '회수 운송장 수집 대기';
		case 'refund':
			return '환불 진행 중';
		case 'reship':
			if (r.reship.state === 'shipping') return `배송 중 · ${r.reship.courier ?? '택배'}`;
			if (r.reship.state === 'registered') return '이벗 발주됨 · 재발송 운송장 대기';
			return `${kstAt(r.reship.next_run)} 발주 예정`;
		default:
			return '';
	}
}
const productOf = (p: AdminClaimRow['product']) => (p ? thumbOf(p) : { img: null, tile: 'slate', icon: 'pill' });
const title = (r: Pick<AdminClaimRow, 'product' | 'option' | 'qty'>) => `${r.product?.name ?? '—'}${r.option ? ` · ${r.option}` : ''} × ${r.qty}`;

/* ---------------- 목록(§8-1) ---------------- */

export function claimListView(res: AdminClaimList, tab: ClaimTab, q: string) {
	return {
		tabs: CLAIM_TABS.map((id) => ({ id, name: TAB_NAME[id], count: res.tabs[id] ?? 0 })),
		summary: `회수 확인 필요 ${res.collect.toLocaleString('ko-KR')}건(환불 ${res.collect_refund.toLocaleString('ko-KR')} · 재발송 ${res.collect_reship.toLocaleString('ko-KR')})`,
		rows: res.rows.map((r) => {
			const st = stateChip(r);
			const evt = claimEvt(r);
			const todo = claimTodo(r);
			return {
				id: r.code,
				href: `/cs/${encodeURIComponent(r.code)}?tab=${tab}`,
				thumb: productOf(r.product),
				chips: st ? [kindChip(r), st] : [kindChip(r)],
				meta: `${displayCode(r.code)} · ${displayCode(r.order_code)} · ${kstStamp(r.created_at)} 접수`,
				title: title(r),
				sub: `${r.seller?.name ?? '—'} · ${r.reason}${evt ? ` · ${evt}` : decided(r) && r.decided_at ? ` · ${kstDay(r.decided_at)} ${who(r)} ${r.phase === 'rejected' ? '반려' : '승인'}` : ''}`,
				right: won(r.amount),
				rightSub: claimRightSub(r),
				rightSubTone: (todo ? todo.tone : 'grey') as Tone
			};
		}),
		empty: q.trim() && !res.rows.length ? '검색 결과가 없어요' : EMPTY[tab]
	};
}

/* ---------------- 상세(§8-2) ---------------- */

type StepState = 'done' | 'now' | 'todo' | 'fail';
type Step = { label: string; at: string; state: StepState };
/** 단계 줄 — 끝난 시각이 있으면 끝남 · 처음 비는 단계가 지금(끝난 요청이면 지금 없음) */
function steps(defs: [string, string | null][], finished: boolean): Step[] {
	const first = defs.findIndex(([, at]) => !at);
	return defs.map(([label, at], i) => ({ label, at: at ? kstStamp(at) : '', state: at ? 'done' : i === first && !finished ? 'now' : 'todo' }));
}

/** 물류 대행사 처리 칸 — 회수만(반품) · 회수 후 재발송(회수 3단계 + 재발송 3단계) · 재발송(교환 접수 + 재발송 3단계).
 *  회수 · 재발송이 필요한지는 서버 값(승인 때 정해진다 — 승인 전 · 반려는 둘 다 false라 칸이 없다 · 회수 없는 환불도 없음) ·
 *  직접 회수인지는 서버 회수 방법(pickup.route · 0143 myr_claim_pickup_route — 회수가 끝난 뒤에도 남는다) · 단계 시각은 기록 그대로 */
function logi(r: AdminClaimRow, c: Claim): { chip: Chip; steps: Step[]; rows: { k: string; v: string; tone: Tone }[] } | null {
	if (!r.needs_collect && !r.needs_reship) return null;
	const finished = r.phase === 'done';
	const manual = c.pickup.route === 'manual';
	const failed = r.phase === 'pickup_failed';
	const pick: [string, string | null][] = manual
		? [['회수(운영 직접)', null], ['회수 완료(운영 확인)', c.collectedAt]]
		: [
				['회수 접수', c.pickup.at],
				['회수 운송장(매일 오전 10시 자동)', c.pickup.trackingAt],
				['회수 완료(운영 확인)', c.collectedAt]
			];
	const pickRows: { k: string; v: string; tone: Tone }[] = manual
		? [{ k: '회수', v: '이벗 발송이 아닌 주문이라 운영이 직접 회수해요', tone: 'grey' }]
		: [
				{ k: '이벗 회수 접수', v: c.pickup.code ?? '—', tone: c.pickup.code ? 'plain' : 'grey' },
				{ k: '회수 운송장', v: pickupTracking(r) ?? (failed ? '—' : '매일 오전 10시에 받아와요'), tone: pickupTracking(r) ? 'plain' : 'grey' }
			];
	if (!r.needs_reship) {
		const st = steps(pick, finished || !!c.collectedAt);
		if (failed) st[0] = { label: '회수 접수 실패', at: kstStamp(c.pickup.failedAt), state: 'fail' };
		const chip: Chip = failed
			? { label: '회수 신청 실패', tone: 'red' }
			: c.collectedAt
				? { label: '회수 완료', tone: 'grey' }
				: r.phase === 'collect'
					? { label: manual ? '회수 확인 필요' : '운송장 확인 필요', tone: 'orange' }
					: { label: '회수 중', tone: 'grey' };
		return { chip, steps: st, rows: pickRows };
	}
	// 재발송(0144) — 교환 발주(평일 11시 이벗 · ordGbn 2) · 재발송 운송장(18시 자동) · 배송 완료(택배사 91 · 발송 10일) / 송장 직접 입력이면 발주 대신 직접 입력
	const rs = c.reship;
	const typed = rs.route === 'manual';
	const reship: [string, string | null][] = typed
		? [
				['송장 직접 입력(운영)', c.reshippedAt],
				['배송 완료(발송 10일 자동)', rs.deliveredAt]
			]
		: [
				['교환 발주', rs.ebutAt],
				['재발송 운송장(오후 6시 자동)', c.reshippedAt],
				['배송 완료', rs.deliveredAt]
			];
	const defs: [string, string | null][] = r.needs_collect ? [...pick, ...reship] : [['교환 접수', c.decidedAt], ...reship];
	const st = steps(defs, finished);
	if (failed) st[0] = { label: '회수 접수 실패', at: kstStamp(c.pickup.failedAt), state: 'fail' };
	// 발주 단계 — 예정이면 서버 다음 발주 시각 · 실패면 빨간 점(다음 평일 11시에 다시)
	const order = st.length - reship.length;
	if (!typed && rs.state === 'due') st[order] = { ...st[order], at: `${kstAt(r.reship.next_run)} 예정` };
	if (!typed && rs.state === 'failed') st[order] = { label: '교환 발주 실패', at: kstStamp(rs.failedAt), state: 'fail' };
	const chip: Chip = failed
		? { label: '회수 신청 실패', tone: 'red' }
		: finished
			? { label: '배송 완료', tone: 'grey' }
			: rs.state
				? RESHIP_CHIP[rs.state]
				: r.phase === 'collect'
					? { label: manual ? '회수 확인 필요' : '운송장 확인 필요', tone: 'orange' }
					: { label: '회수 중', tone: 'grey' };
	const orderRow: { k: string; v: string; tone: Tone } = typed
		? { k: '교환 주문', v: '이벗이 아닌 곳에서 보냈어요(송장 직접 입력)', tone: 'grey' }
		: rs.route === 'ebut'
			? { k: '교환 주문', v: `이벗 발주 ${kstStamp(rs.ebutAt)} · ₩0 · 결제 없음`, tone: 'plain' }
			: { k: '교환 주문', v: r.reship.next_run ? `${kstAt(r.reship.next_run)}에 발주해요` : '회수를 확인하면 평일 오전 11시에 발주해요', tone: 'grey' };
	return {
		chip,
		steps: st,
		rows: [
			...(r.needs_collect ? pickRows : []),
			orderRow,
			{ k: '재발송 운송장', v: courierNo(c.reshipCourier, c.reshipTrackingNo) ?? (typed || finished ? '—' : '오후 6시에 자동으로 받아와요'), tone: c.reshipTrackingNo ? 'plain' : 'grey' }
		]
	};
}
/** 물류 칸 칩 — 서버 교환 발송 상태마다(시안 "발송 예약" → "이벗 발주됨" → "배송 중") */
const RESHIP_CHIP: Record<ClaimReshipState, Chip> = {
	due: { label: '발송 예약', tone: 'grey' },
	failed: { label: '교환 발주 실패', tone: 'red' },
	registered: { label: '이벗 발주됨', tone: 'grey' },
	shipping: { label: '배송 중', tone: 'mint' }
};

/** 그 기록을 운영 콘솔이 남겼나 — 같은 동작의 운영 처리 기록이 그 시각(같은 트랜잭션 · 1분 안)에 있으면 운영 · 아니면 크론(자동) */
function byOps(log: AdminClaimLog[], action: string, at: string | null): string {
	const t = at ? Date.parse(at) : NaN;
	return log.some((l) => l.action === action && Math.abs(Date.parse(l.at) - t) < 60_000) ? '운영' : '자동';
}

/** 타임라인 — 서버가 남긴 시각 기록 그대로(시각이 있는 줄만 · 오래된 것부터 · 화면은 최근 것을 위로) · 운영이 한 환불은 운영 기록(log)으로 구분.
 *  실패 기록은 성공하면 서버가 지운다(회수 접수 성공 → pickup_failed_at · 환불 성공 → refund_failed_at) — 화면은 칸끼리 조합하지 않는다 */
function timeline(r: AdminClaimRow, c: Claim, log: AdminClaimLog[]): LogEntry[] {
	const res = c.resolution ? ` · ${routeName(c.needsRefund, c.needsCollect)}` : '';
	const rows: { at: string | null; text: string; who: string }[] = [
		{ at: c.createdAt, text: `${KIND[r.claim_kind]} 요청 접수 · ${c.reason}`, who: '고객' },
		{ at: c.decidedAt, text: c.status === 'rejected' ? '반려' : `승인${res}`, who: who(r) },
		{ at: c.pickup.failedAt, text: `이벗 회수 신청 실패${c.pickup.failReason ? ` · ${c.pickup.failReason}` : ''}`, who: byOps(log, 'pickup_fail', c.pickup.failedAt) },
		{ at: c.pickup.at, text: `이벗 회수 접수${c.pickup.code ? ` · ${c.pickup.code}` : ''}`, who: byOps(log, 'pickup', c.pickup.at) },
		{ at: c.pickup.trackingAt, text: `회수 운송장 · ${pickupTracking(r) ?? ''}`.trim(), who: '자동' },
		{ at: c.collectedAt, text: log.some((l) => l.action === 'collected' && l.detail.no_tracking === true) ? '회수 완료(운영 확인 · 운송장 없이)' : '회수 완료(운영 확인)', who: '운영' },
		{ at: c.refundFail.at, text: `환불 실패(${c.refundFail.count}번째)${c.refundFail.reason ? ` · ${c.refundFail.reason}` : ''}`, who: '자동' },
		{ at: c.refundedAt, text: `환불 완료 ${won(c.refundAmount ?? 0)}`, who: byOps(log, 'refund', c.refundedAt) },
		{ at: c.reship.failedAt, text: `이벗 교환 발주 실패${c.reship.failReason ? ` · ${c.reship.failReason}` : ''}`, who: '자동' },
		{ at: c.reship.ebutAt, text: '이벗 교환 발주', who: '자동' },
		{
			at: c.reshippedAt,
			text: `${c.reship.route === 'manual' ? '송장 직접 입력' : '재발송 운송장'} · ${courierNo(c.reshipCourier, c.reshipTrackingNo) ?? ''} · 고객에게 알림`,
			who: byOps(log, 'reship', c.reshippedAt)
		},
		{ at: c.reship.deliveredAt, text: '배송 완료 · 교환 완료', who: '자동' }
	];
	return rows
		.filter((x): x is { at: string; text: string; who: string } => x.at !== null)
		.sort((a, b) => Date.parse(a.at) - Date.parse(b.at))
		.map((x) => ({ at: kstStamp(x.at), text: x.text, who: x.who }));
}

export type ClaimAction = 'collect' | 'retry' | 'refund' | 'decide' | null;
type Armed = { label: string; sure: string; note: string };
/** [송장 직접 입력] 창 — 이벗 발주 전(발주 예정 · 실패) 새로 넣기 · 직접 입력한 송장 고치기(fix) */
export type ReshipButton = { label: string; info: string; fix: boolean; courier: string | null; trackingNo: string | null };
const RESHIP_INFO = '이벗이 아닌 곳에서 새 제품을 보냈을 때만 써요 · 저장하면 이벗 교환 발주가 들어가지 않고 고객에게 운송장을 알려요 · 발송 10일이 지나면 교환이 완료돼요';

/** 뒤로가기 — 주소에 온 곳(?from=inq · ?tab=)이 없으면 서버 값(속한 곳) */
export function claimBack(home: ClaimHome, from: string | null, tab: string | null): { href: string; label: string } {
	if (tab) return from === 'inq' ? { href: `/cs/inquiries?tab=${tab}`, label: '고객 문의 목록으로' } : { href: `/cs?tab=${tab}`, label: '교환 · 환불 목록으로' };
	if (home === 'inq_claims') return { href: '/cs/inquiries?tab=claims', label: '고객 문의 목록으로' };
	if (home === 'inq_answered') return { href: '/cs/inquiries?tab=answered', label: '고객 문의 목록으로' };
	return { href: `/cs?tab=${home}`, label: '교환 · 환불 목록으로' };
}

export function claimDetailView(d: AdminClaimDetail) {
	const r = d.row;
	const c = d.claim;
	const todo = claimTodo(r);
	const current = d.quotes.current?.amount ?? null;
	const side: { k: string; v: string; tone: Tone; href?: string }[] = [
		{ k: '크리에이터', v: r.seller ? `${r.seller.name} ${r.seller.handle}` : '—', tone: 'plain', ...(r.seller ? { href: `/creators/${r.seller.id}` } : {}) },
		{ k: '고객', v: r.buyer, tone: 'plain' },
		{ k: '접수', v: kstStamp(c.createdAt), tone: 'plain' },
		c.decidedAt
			? { k: r.phase === 'rejected' ? '반려' : '승인', v: `${kstStamp(c.decidedAt)} · ${who(r)}`, tone: 'plain' }
			: { k: '답변 기한', v: r.due ? `${kstDay(r.due.at)}까지${r.overdue ? ' · 지남' : ''}` : '—', tone: r.overdue ? 'red' : 'plain' },
		...(c.resolution && r.phase !== 'rejected' ? [{ k: '처리 방법', v: routeName(c.needsRefund, c.needsCollect), tone: 'plain' as Tone }] : []),
		{ k: '운영 할 일', v: todo ? todo.t : (IDLE[r.phase] ?? '없음'), tone: todo ? todo.tone : 'grey' }
	];
	const notes: { tone: 'orange' | 'red' | 'grey'; text?: string; lines?: string[] }[] = [];
	let action: ClaimAction = null;
	let armed: Armed | null = null;
	let track: string | null = null;
	// 운송장이 끝내 안 나올 때(회수 신청 실패 · 운송장 대기) — 운영이 실물을 확인하고 넘기는 버튼(2026-12-29 결정 · 서버 collect_mode 그대로)
	const after = c.needsRefund ? `회수를 확인하면 바로 환불돼요${current !== null ? ` · ${won(current)}` : ''}` : '회수를 확인하면 교환 발송 단계로 넘어가요';
	const noTrack: Armed | null =
		d.collectMode === 'no_tracking'
			? { label: '운송장 없이 회수 완료', sure: '정말 운송장 없이 회수 완료하기', note: `회수 운송장 없이 넘겨요 — 물건을 받은 걸 확인했을 때만 눌러 주세요 · ${after}` }
			: null;
	switch (r.phase) {
		case 'pickup_failed':
			action = 'retry';
			notes.push({ tone: 'red', lines: [`이벗 회수 신청이 실패했어요(${kstStamp(c.pickup.failedAt)})`, '[회수 다시 신청]을 눌러 다시 신청해 주세요'] });
			break;
		case 'pickup':
			notes.push({ tone: 'grey', text: c.pickup.state === 'requested' ? '회수 운송장이 나오면 택배 조회로 도착을 확인해요' : '이벗 회수 신청을 기다리고 있어요(5분마다 자동)' });
			break;
		case 'collect': {
			action = 'collect';
			// 회수 확인 필요 = 회수 운송장 나옴(tracking) 또는 직접 회수(manual) — 서버 회수 상태 그대로
			const manual = c.pickup.state === 'manual';
			track = c.pickup.state === 'tracking' ? trackingUrl(r.courier ?? '', c.pickup.trackingNo ?? '') : null;
			notes.push({ tone: 'orange', text: manual ? '이벗 발송이 아닌 주문이에요 — 운영이 직접 회수한 뒤 [회수 완료]를 눌러 주세요' : '택배 조회로 회수가 끝났는지 확인한 뒤 [회수 완료]를 눌러 주세요' });
			armed = { label: '회수 완료', sure: '정말 회수 완료하기', note: after };
			break;
		}
		case 'refund_failed':
			action = 'refund';
			notes.push({ tone: 'red', text: `환불이 ${c.refundFail.count}번 실패했어요${c.refundFail.reason ? ` · ${c.refundFail.reason}` : ''}` });
			armed = { label: '환불 다시', sure: '정말 환불 다시 하기', note: `결제 수단으로 ${current !== null ? won(current) : '환불 금액'}을 다시 환불해요` };
			break;
		case 'refund':
			notes.push({ tone: 'grey', text: `샵이 곧 환불해요(10분마다 자동)${c.refundFail.count ? ` · 지난 시도 ${c.refundFail.count}번 실패` : ''}` });
			break;
		case 'reship':
			notes.push({
				tone: 'grey',
				text:
					c.reship.route === 'manual'
						? '직접 입력한 송장으로 배송 중이에요 · 발송 10일이 지나면 교환이 완료돼요'
						: '이벗이 알아서 보내요 · 재발송 운송장이 붙으면 고객에게 알리고, 택배사 배송 완료(또는 발송 10일)가 찍히면 교환이 완료돼요 · 이벗이 아닌 곳에서 보낼 때만 송장을 직접 입력해 주세요'
			});
			break;
		case 'reship_failed':
			notes.push({
				tone: 'red',
				lines: [
					`이벗 교환 발주가 실패했어요(${kstStamp(c.reship.failedAt)})${c.reship.failReason ? ` · ${c.reship.failReason}` : ''}`,
					'이벗 관리자에서 이 상품이 등록돼 있는지 확인해 주세요',
					`해결하면 ${kstAt(r.reship.next_run)}에 다시 발주돼요 · 이벗이 아닌 곳에서 보냈다면 송장을 직접 입력해 주세요`
				]
			});
			break;
		case 'waiting':
			action = 'decide';
			notes.push({ tone: 'orange', text: PROXY_NOTE });
			break;
	}
	const order: { k: string; v: string; href?: string }[] = [
		{ k: '주문번호', v: displayCode(c.order.code), href: `/orders/${encodeURIComponent(c.order.code)}` },
		{ k: '상품', v: title(r) },
		{ k: c.kind === 'refund' ? '환불 대상 금액' : '상품 금액', v: won(r.amount) },
		...[
			{ k: '보낸 운송장', v: courierNo(c.order.item.courier, c.order.item.trackingNo) },
			{ k: '회수 운송장', v: pickupTracking(r) },
			{ k: '재발송 운송장', v: courierNo(c.reshipCourier, c.reshipTrackingNo) }
		].filter((x): x is { k: string; v: string } => x.v !== null),
		...(c.refundedAt ? [{ k: '환불 금액', v: won(c.refundAmount ?? 0) }] : [])
	];
	return {
		code: r.code,
		title: `${displayCode(r.code)} · ${KIND[r.claim_kind]} 요청`,
		thumb: productOf(r.product),
		request: { chip: { label: `${KIND[r.claim_kind]} · ${c.reason}`, tone: 'plain' } as Chip, text: c.note ?? '상세 내용 없이 접수했어요' },
		photos: d.photoUrls,
		photosTitle: `고객 사진 ${d.photoUrls.length}장`,
		message: c.message ? { title: `${who(r)} 메시지`, text: c.message } : null,
		order,
		timeline: timeline(r, c, d.log),
		stageChip: stateChip(r),
		side,
		logi: logi(r, c),
		notes,
		action,
		armed,
		noTrack,
		track,
		reship: d.reshipTypable
			? ({
					label: c.reship.route === 'manual' ? '송장 정정' : '송장 직접 입력',
					info: c.reship.route === 'manual' ? '정정하면 고객에게 바뀐 운송장으로 다시 알려요 · 교환 완료 시점(발송 10일)은 그대로예요' : RESHIP_INFO,
					fix: c.reship.route === 'manual',
					courier: c.reshipCourier,
					trackingNo: c.reshipTrackingNo
				} satisfies ReshipButton)
			: null
	};
}
export type ClaimDetailView = ReturnType<typeof claimDetailView>;

/* ---------------- 승인 · 반려 창 ---------------- */

export type ClaimModal = {
	title: string;
	desc: string;
	info: string;
	ok: string;
	sure: string;
	sureInfo: Record<string, string>;
	options?: { label: string; items: { id: Resolution; title: string; desc: string }[]; value: Resolution | ''; hint: string };
	msg: { label: string; ph: string; max: number; required: boolean };
};

/** 승인 두 번째 확인 문구 — 서버 승인 뒤 일 그대로(이벗 아닌 줄의 회수는 manual — 이벗을 부르지 않는다) */
const APPROVE_SURE: Record<ClaimApproveNext, (amount: string) => string> = {
	refund: (a) => `정말 승인할까요? 바로 환불돼요${a ? ` · ${a}` : ''}`,
	pickup: () => '정말 승인할까요? 이벗 회수 신청이 바로 들어가요',
	manual: () => '정말 승인할까요? 이벗 발송이 아닌 주문이라 운영이 직접 회수해야 해요',
	reship: () => '정말 승인할까요? 교환 발송 단계로 바로 넘어가요'
};

/** 처리 방법 = 서버 선택지(사유 · 종류별) · 차감 뒤 0원 이하라 막힌 처리(option_deductions null)는 빼고 · 예상 금액은 서버 견적(refundQuote) · 승인 뒤 일은 서버 option_next */
export function claimModal(d: AdminClaimDetail, which: 'approve' | 'reject'): ClaimModal {
	const c = d.claim;
	const desc = `${displayCode(c.code)} · ${title(d.row)}`;
	if (which === 'reject') {
		return {
			title: '반려',
			desc,
			info: PROXY_NOTE,
			ok: '반려',
			sure: '정말 반려하기',
			sureInfo: { _: '정말 반려할까요? 고객에게 바로 메일이 가요' },
			msg: { label: '고객에게 보낼 메시지', ph: '반려하는 이유를 고객에게 알려 주세요', max: d.messageMax, required: true }
		};
	}
	const opts = c.options.filter((o) => !(o in c.optionDeductions) || c.optionDeductions[o] !== null);
	const sureInfo: Record<string, string> = {};
	const items = opts.map((o) => {
		const refunds = o in c.optionDeductions;
		const collects = c.optionCollects[o] === true;
		const quote = d.quotes.options?.[o] ?? null;
		const next = d.optionNext[o];
		sureInfo[o] = next ? APPROVE_SURE[next](quote ? won(quote.amount) : '') : '정말 승인할까요?';
		return { id: o, title: routeName(refunds, collects), desc: resolutionOption(o, c, quote).desc };
	});
	return {
		title: '승인',
		desc,
		info: PROXY_NOTE,
		ok: '승인',
		sure: '정말 승인하기',
		sureInfo,
		options: { label: '처리 방법', items, value: items[0]?.id ?? '', hint: '환불 · 재발송은 회수 없이 바로 처리해요 · 반품 · 회수 후 재발송은 물건을 돌려받은 뒤 처리해요' },
		msg: { label: '고객에게 보낼 메시지 (선택)', ph: '비워 두면 처리 결과, 다음 단계만 메일로 안내돼요', max: d.messageMax, required: false }
	};
}

/* ---------------- 결과 · 거절 문구 ---------------- */

const FAIL: Record<string, string> = {
	NOT_FOUND: '요청을 찾을 수 없어요',
	NOT_PENDING: '이미 처리된 요청이에요',
	BAD_DECISION: '처리 방법을 골라 주세요',
	BAD_RESOLUTION: '이 요청에 쓸 수 없는 처리 방법이에요',
	BAD_REQUEST: '처리 방법과 메시지를 확인해 주세요',
	NOT_READY: '지금 할 수 없는 처리예요 — 화면을 새로 고쳐 주세요',
	NO_TRACKING: '회수 운송장이 아직 나오지 않았어요 — 운송장이 나오면 택배 조회로 회수가 끝났는지 확인해 주세요',
	PICKUP_FAILED: '이벗 회수 신청이 실패한 요청이에요 — 먼저 [회수 다시 신청]을 눌러 주세요',
	EBUT_DISABLED: '이벗 연결 키(EBUT_*)가 없어 회수를 신청할 수 없어요',
	BUSY: '회수 신청이 진행 중이에요 — 잠시 뒤 다시 확인해 주세요',
	EBUT_REGISTERED: '이벗에 이미 교환 발주가 들어갔어요 — 재발송 운송장은 오후 6시에 자동으로 받아와요',
	RESHIP_BUSY: '지금 이벗에 교환 발주를 넣는 중이에요 — 두 번 나가지 않게 잠시 뒤 화면을 새로 고쳐 확인해 주세요',
	BAD_COURIER: '택배사를 골라 주세요',
	BAD_TRACKING: '운송장 번호는 숫자 8~30자리예요',
	NO_SERVICE_KEY: '콘솔 서버 설정이 아직 끝나지 않았어요'
};
export const claimFailText = (code: string | undefined, max?: number): string => {
	if (code === 'BAD_MESSAGE') return max ? `고객에게 보낼 메시지는 ${max.toLocaleString('ko-KR')}자까지 적어 주세요` : '고객에게 보낼 메시지를 확인해 주세요';
	return (code && FAIL[code]) || '잠시 후 다시 시도해주세요';
};

type RefundOut = { ok: boolean; amount?: number; reason?: string } | undefined;
type PickupOut = { ok: true; requested: boolean; reason?: string } | { ok: false; code: string } | undefined;
export type Toast = { text: string; tone: 'ok' | 'error' };

const refundText = (r: NonNullable<RefundOut>, okText: (amount: string) => string): Toast =>
	r.ok ? { text: okText(won(r.amount ?? 0)), tone: 'ok' } : { text: `환불은 실패했어요${r.reason ? ` · ${r.reason}` : ''}`, tone: 'error' };

/** 대행 승인 · 반려 뒤 토스트 — 서버 결과(승인 뒤 일 next · 바로 환불 · 바로 회수 신청)대로 */
export function decideToast(decision: 'approve' | 'reject', out: { next: ClaimApproveNext | null; refund?: RefundOut; pickup?: PickupOut }): Toast {
	if (decision === 'reject') return { text: '반려했어요 · 고객에게 메일을 보냈어요', tone: 'ok' };
	if (out.refund) {
		const t = refundText(out.refund, (a) => `승인했어요 · 회수 없이 ${a} 환불했어요`);
		return t.tone === 'ok' ? t : { text: `승인했어요 · ${t.text}`, tone: 'error' };
	}
	if (out.pickup) {
		if (out.pickup.ok && out.pickup.requested) return { text: '승인했어요 · 이벗에 회수를 신청했어요', tone: 'ok' };
		if (out.pickup.ok) return { text: `승인했어요 · 이벗 회수 신청은 실패했어요${out.pickup.reason ? ` · ${out.pickup.reason}` : ''}`, tone: 'error' };
		return { text: '승인했어요 · 이벗 회수는 곧 자동으로 신청돼요', tone: 'ok' };
	}
	switch (out.next) {
		case 'manual':
			return { text: '승인했어요 · 이벗 발송이 아닌 주문이에요 — 직접 회수한 뒤 [회수 완료]를 눌러 주세요', tone: 'ok' };
		case 'pickup':
			return { text: '승인했어요 · 이벗 회수는 곧 자동으로 신청돼요', tone: 'ok' };
		case 'refund':
			return { text: '승인했어요 · 곧 환불돼요', tone: 'ok' };
		case 'reship':
			return { text: '승인했어요 · 교환 발송 단계로 넘어갔어요', tone: 'ok' };
		default:
			return { text: '승인했어요', tone: 'ok' };
	}
}

/** [회수 완료] 뒤 */
export function collectToast(out: { refund?: RefundOut; already: boolean }): Toast {
	if (out.refund) {
		const t = refundText(out.refund, (a) => `회수 완료 · ${a} 환불했어요`);
		return t.tone === 'ok' ? t : { text: `회수 완료 · ${t.text}`, tone: 'error' };
	}
	return { text: out.already ? '이미 회수 완료한 요청이에요' : '회수 완료 · 교환 발송 단계로 넘어갔어요', tone: 'ok' };
}

/** [회수 다시 신청] 뒤 */
export function pickupToast(out: NonNullable<PickupOut>): Toast {
	if (!out.ok) return { text: claimFailText(out.code), tone: 'error' };
	return out.requested ? { text: '이벗 회수를 다시 신청했어요', tone: 'ok' } : { text: `회수 신청이 또 실패했어요${out.reason ? ` · ${out.reason}` : ''}`, tone: 'error' };
}

/** [송장 직접 입력] · [송장 정정] 뒤 — 같은 송장이면 already(메일 없음) */
export function reshipToast(out: { already: boolean; mailed: boolean }): Toast {
	if (out.already) return { text: '이미 같은 송장이에요', tone: 'ok' };
	return out.mailed ? { text: '송장을 저장했어요 · 배송 중이에요 · 고객에게 운송장을 알렸어요', tone: 'ok' } : { text: '송장을 저장했어요 · 고객 메일은 보내지 못했어요', tone: 'error' };
}

/** [환불 다시] 뒤 */
export const refundToast = (out: NonNullable<RefundOut>): Toast => refundText(out, (a) => `${a} 환불했어요`);
