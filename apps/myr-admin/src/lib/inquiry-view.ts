/**
 * 운영 콘솔 고객 문의 화면 — 서버 응답(0140 `myr_app_admin_inquiries` · `myr_app_admin_inquiry` · `myr_app_admin_cs_counts`)을 화면 모양으로(목록 · 상세 · 숫자).
 * `$env` · `$app` 을 import 하지 않는 순수 모듈 — `src/test/inquiry-view.test.ts`.
 * 판정(답변 대기 · 48시간 넘음 · 기한 지남 · 반려 · 답변할 수 있나 · 가림 · 기다린 분 · 기한 시간 · 답변 한도)은 서버 값을 그대로 쓰고, 여기서는 글자 · 칩만 고른다(백엔드 원칙 1).
 */
import { displayCode } from '@sellery/myr-core/order-view';
import { kstStamp, thumbOf } from './product-view';
import type { Chip } from './mock/types';

export type InquiryTab = 'open' | 'claims' | 'late' | 'answered';
export const INQUIRY_TABS: InquiryTab[] = ['open', 'claims', 'late', 'answered'];
export const isInquiryTab = (v: unknown): v is InquiryTab => INQUIRY_TABS.includes(v as InquiryTab);

type Thumb = { name: string; tile: string | null; icon: string; thumb_url: string | null };
type Who = { id: string; name: string; handle: string };

/** 0140 myr_admin_inquiry_row */
export type AdminInquiryRow = {
	kind: 'inquiry';
	code: string;
	status: 'OPEN' | 'ANSWERED' | 'CLOSED';
	type: string;
	waiting: boolean;
	overdue: boolean;
	/** 마지막 메시지부터 지난 분(답변 대기면 고객이 기다린 분) */
	mins: number | null;
	/** 가린 고객 이름 */
	buyer: string;
	first_body: string | null;
	last_message_at: string;
	created_at: string;
	product: (Thumb & { id: string }) | null;
	seller: Who | null;
};
/** 0140 myr_admin_claim_brief */
export type AdminClaimBrief = {
	kind: 'claim';
	code: string;
	claim_kind: 'refund' | 'exchange';
	status: string;
	reason: string;
	qty: number;
	waiting: boolean;
	overdue: boolean;
	rejected: boolean;
	due: { at: string; days: number; overdue: boolean; urgent: boolean } | null;
	buyer: string;
	order_code: string;
	created_at: string;
	decided_at: string | null;
	product: (Thumb & { id: string }) | null;
	option: string | null;
	seller: Who | null;
};
export type AdminInquiryList = { tabs: Record<InquiryTab, number>; late: number; answer_hours: number; rows: (AdminInquiryRow | AdminClaimBrief)[] };
export type AdminCsMessage = { id: string; sender: 'customer' | 'seller' | 'admin'; actor_role: 'customer' | 'seller' | 'admin'; body: string; created_at: string };
export type AdminInquiryDetail = { row: AdminInquiryRow; can_answer: boolean; body_max: number; order_code: string | null; messages: AdminCsMessage[] };
/** 0140 · 0143 · 0144 myr_app_admin_cs_counts — 고객 문의 · 승인 전 요청 · 기한 지남 + 교환 · 환불 운영 할 일(회수 확인 필요 · 그중 환불 · 그중 재발송 · 회수 신청 실패 · 환불 실패 · 교환 발주 실패) */
export type AdminCsCounts = {
	answerHours: number;
	inquiryWaiting: number;
	claimWaiting: number;
	late: number;
	claimCollect: number;
	claimCollectRefund: number;
	claimCollectReship: number;
	pickupFailed: number;
	refundFailed: number;
	reshipFailed: number;
	/** 배지 — 교환 · 환불 할 일 · 고객 문의 할 일 · 둘의 합(메뉴) · 빨강(기한 지남 · 회수 신청 실패 · 환불 실패 · 교환 발주 실패) — 서버가 더한다(0143 · 0144) */
	claimsTodo: number;
	inquiriesTodo: number;
	todo: number;
	urgent: boolean;
};

/* ---------------- 글자 ---------------- */

/** "32분 전" · "5시간 전" · "3일 전" — 서버 분 그대로 */
export function agoText(mins: number | null): string {
	if (mins === null) return '—';
	if (mins < 1) return '방금';
	if (mins < 60) return `${mins}분 전`;
	if (mins < 60 * 24) return `${Math.floor(mins / 60)}시간 전`;
	return `${Math.floor(mins / (60 * 24))}일 전`;
}
const TAB_NAME: Record<InquiryTab, (h: number) => string> = { open: () => '문의', claims: () => '교환 · 환불', late: (h) => `${h}시간 넘은 미답변`, answered: () => '답변 완료' };
const EMPTY: Record<InquiryTab, string> = {
	open: '답변을 기다리는 문의가 없어요',
	claims: '크리에이터 승인을 기다리는 요청이 없어요',
	late: '오래 기다린 문의 · 요청이 없어요',
	answered: '답변한 문의가 없어요'
};
const CLAIM_KIND: Record<AdminClaimBrief['claim_kind'], string> = { refund: '환불', exchange: '교환' };

/** 답변 대기가 아닌 문의의 칩 글자 — 서버 상태별 표 */
const DONE_LABEL: Record<AdminInquiryRow['status'], string> = { OPEN: '답변 대기', ANSWERED: '답변 완료', CLOSED: '처리 종료' };
/** 말풍선 쪽 · 이름 — 서버 보낸 사람 · 역할별 표 */
const SIDE: Record<AdminCsMessage['sender'], 'c' | 's'> = { customer: 'c', seller: 's', admin: 's' };
const PROXY: Record<AdminCsMessage['actor_role'], string> = { customer: '', seller: '', admin: ' · 운영 대행' };

/** 문의 칩 — 답변 대기(지난 시간 · 넘으면 빨강) · 답변 완료(회색) */
function inquiryChip(r: AdminInquiryRow, hours: number): Chip {
	if (!r.waiting) return { label: DONE_LABEL[r.status] ?? '답변 완료', tone: 'grey' };
	return r.overdue ? { label: `${agoText(r.mins)} · ${hours}시간 넘음`, tone: 'red' } : { label: agoText(r.mins), tone: 'mint' };
}
/** 요청 칩 — 종류 · 기한(서버 due) · 반려. 기한 글자는 크리에이터 콘솔(claims.ts dueText)과 같은 순서 — 지남(overdue) → 오늘까지(urgent · 하루 이하) → D-N */
function claimChips(r: AdminClaimBrief): Chip[] {
	const kind: Chip = { label: `${CLAIM_KIND[r.claim_kind]} 요청`, tone: 'orange' };
	if (r.rejected) return [kind, { label: '반려', tone: 'grey' }];
	if (!r.due) return [kind];
	if (r.overdue) return [kind, { label: '답변 기한 지남', tone: 'red' }];
	return [kind, r.due.urgent ? { label: '오늘까지', tone: 'orange' } : { label: `D-${r.due.days}`, tone: 'grey' }];
}
const productOf = (p: AdminInquiryRow['product']) => (p ? thumbOf(p) : { img: null, tile: 'slate', icon: 'pill' });
const whoOf = (s: Who | null) => (s ? s.name : '—');

/* ---------------- 목록(§7-1) ---------------- */

export function inquiryListView(res: AdminInquiryList, tab: InquiryTab, q: string) {
	const h = res.answer_hours;
	return {
		tabs: INQUIRY_TABS.map((id) => ({ id, name: TAB_NAME[id](h), count: res.tabs[id] ?? 0, hot: id === 'late' })),
		summary: `${h}시간 넘은 미답변 ${res.late.toLocaleString('ko-KR')}건`,
		rows: res.rows.map((r) =>
			r.kind === 'inquiry'
				? {
						id: r.code,
						href: `/cs/inquiries/${encodeURIComponent(r.code)}?tab=${tab}`,
						thumb: productOf(r.product),
						chips: [inquiryChip(r, h)],
						meta: `${displayCode(r.code)} · ${r.buyer}${r.waiting ? '' : ` · ${agoText(r.mins)}`}`,
						title: r.first_body ?? '—',
						sub: `${r.product?.name ?? '—'} · ${whoOf(r.seller)}`
					}
				: {
						id: r.code,
						href: `/cs/${encodeURIComponent(r.code)}?from=inq&tab=${tab}`,
						thumb: productOf(r.product),
						chips: claimChips(r),
						meta: `${displayCode(r.code)} · ${r.buyer} · ${kstStamp(r.created_at)} 요청`,
						title: r.option ? `${r.product?.name ?? '—'} · ${r.option}` : (r.product?.name ?? '—'),
						sub: `${whoOf(r.seller)} · ${r.reason} · ${r.qty}개`
					}
		),
		empty: q.trim() && !res.rows.length ? '검색 결과가 없어요' : EMPTY[tab]
	};
}

/* ---------------- 상세(§7-1) ---------------- */

export function inquiryDetailView(d: AdminInquiryDetail, hours: number) {
	const r = d.row;
	const sellerName = r.seller?.name ?? '크리에이터';
	return {
		code: r.code,
		title: r.first_body ?? '—',
		chip: inquiryChip(r, hours),
		msgs: d.messages.map((m) => ({
			id: m.id,
			who: SIDE[m.sender] ?? 's',
			name: SIDE[m.sender] === 'c' ? '고객' : `${sellerName}${PROXY[m.actor_role] ?? ''}`,
			text: m.body,
			time: kstStamp(m.created_at)
		})),
		info: [
			{ k: '문의번호', v: displayCode(r.code), href: null as string | null },
			{ k: '문의 종류', v: r.type, href: null },
			{ k: '고객', v: r.buyer, href: null },
			{ k: '상품', v: r.product?.name ?? '—', href: r.product ? `/products/${r.product.id}` : null },
			{ k: '크리에이터', v: r.seller ? `${r.seller.name} ${r.seller.handle}` : '—', href: r.seller ? `/creators/${r.seller.id}` : null },
			...(d.order_code ? [{ k: '주문', v: displayCode(d.order_code), href: `/orders/${encodeURIComponent(d.order_code)}` }] : [])
		],
		canReply: d.can_answer,
		reply: { title: '대행 답변', ph: '고객에게 보낼 답변을 적어 주세요', max: d.body_max, note: '고객에게는 크리에이터 이름으로 보여요', ok: '대행 답변 보내기' }
	};
}
export type InquiryDetailView = ReturnType<typeof inquiryDetailView>;

/* ---------------- 숫자 ---------------- */

export function csCountsFromJson(v: unknown): AdminCsCounts | null {
	if (!v || typeof v !== 'object') return null;
	const o = v as Record<string, unknown>;
	const n = (k: string) => (typeof o[k] === 'number' ? (o[k] as number) : 0);
	return {
		answerHours: n('answer_hours'),
		inquiryWaiting: n('inquiry_waiting'),
		claimWaiting: n('claim_waiting'),
		late: n('late'),
		claimCollect: n('claim_collect'),
		claimCollectRefund: n('claim_collect_refund'),
		claimCollectReship: n('claim_collect_reship'),
		pickupFailed: n('pickup_failed'),
		refundFailed: n('refund_failed'),
		reshipFailed: n('reship_failed'),
		claimsTodo: n('claims_todo'),
		inquiriesTodo: n('inquiries_todo'),
		todo: n('todo'),
		urgent: o.urgent === true
	};
}

/** 대행 답변 거절 문구 — 서버 코드(0140) */
const ANSWER_FAIL: Record<string, string> = {
	ANSWERED: '이미 답변한 문의예요 — 고객이 다시 물으면 답할 수 있어요',
	CLOSED: '처리 종료된 문의예요',
	NOT_FOUND: '문의를 찾을 수 없어요',
	BAD_BODY: '답변 내용을 확인해 주세요'
};
export const answerFailText = (code: string | undefined, max?: number): string =>
	code === 'BAD_BODY' && max ? `답변은 ${max.toLocaleString('ko-KR')}자까지 적어 주세요` : (code && ANSWER_FAIL[code]) || '잠시 후 다시 시도해주세요';
