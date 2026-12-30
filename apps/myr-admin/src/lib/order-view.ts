/**
 * 운영 콘솔 주문 화면 — 서버 응답(0133 `myr_app_admin_orders` · `myr_app_admin_order`)을 화면 모양으로(목록 · 상세 · 처리 이력 · 0134 송장 · 배송 완료 창 문구 · 0138 이벗 실패).
 * `$env` · `$app` 을 import 하지 않는 순수 모듈 — `src/test/order-view.test.ts`.
 * 판정(탭 · 배송 완료 예외 · 발송 날 수 · 배송 준비 중 · 버튼 · 가림 · 남은 금액)은 서버 `console` · 행 값을 그대로 쓰고, 여기서는 글자 · 칩만 고른다(백엔드 원칙 1).
 * 송장 상자 묶기는 고객 주문 화면과 같은 공용 `shipBoxes`(줄 JSON 도 같은 myr_order_item_json).
 */
import { displayCode, itemFromJson, shipBoxes, type OrderItem } from '@sellery/myr-core/order-view';
import { REASON_MAX, refundMessage } from '@sellery/myr-core/refund-rules';
import { won } from './format';
import { kstStamp, thumbOf } from './product-view';
import type { Chip, LogEntry, Tone } from './mock/types';

export type OrderTab = 'paid' | 'wait' | 'shipping' | 'delivered' | 'refunded' | 'all';
type StatusTab = Exclude<OrderTab, 'all'>;
export const ORDER_TABS: OrderTab[] = ['paid', 'wait', 'shipping', 'delivered', 'refunded', 'all'];
export const isOrderTab = (v: unknown): v is OrderTab => ORDER_TABS.includes(v as OrderTab);
export const DEFAULT_ORDER_TAB: OrderTab = 'paid';

/** 0133 myr_admin_order_console */
export type AdminOrderConsole = {
	/** null = 입금 기한이 지나 취소된 주문(전체 탭에만) */
	tab: StatusTab | null;
	/** 버튼 — 4-1b 쓰기 RPC 허용도 같은 함수(myr_admin_order_can) · refund = 예외 환불(0145 · 상태 ok) */
	can: { ship: boolean; fix_ship: boolean; deliver: boolean };
	overdue: boolean;
	/** 배송 완료 예외 줄의 가장 오래된 발송 날 수(myr_days_since) */
	overdue_days: number | null;
	/** 남은 줄이 전부 이벗 발주(배송 준비 중) */
	preparing: boolean;
	claim: 'pending' | 'progress' | null;
	/** 부분 환불 주문(myr_order_status_partial_refunded) — 줄 칩 "부분 환불" */
	partial_refund: boolean;
	/** 남은 금액(myr_order_net) */
	net: number;
	/** 0138 이벗 실패 종류(myr_order_ebut_fail) — 발주 · 송장 수집 · 없으면 null */
	ebut_fail: EbutFailKind | null;
};
export type EbutFailKind = 'prepare' | 'sync';
/** 0138 myr_order_ebut_fail — 아직 실패한 줄마다 상품명 · 옵션 · 우리 상품코드(이벗 주문 등록 코드) */
export type AdminEbutFail = { kind: EbutFailKind; at: string; reason: string | null; tries: number; items: { id: string; name: string; option: string | null; code: string | null }[] };

/** 0133 myr_admin_order_row */
export type AdminOrderRow = {
	id: string;
	code: string;
	status: string;
	paid_at: string | null;
	created_at: string;
	deposit_due_at: string | null;
	amount: number;
	refund_amount: number;
	/** 가린 주문자 이름(myr_mask_name) */
	buyer: string;
	first: { name: string; option: string; qty: number; tile: string | null; icon: string; thumb_url: string | null } | null;
	/** 첫 줄 말고 남은 줄 수(취소 줄 제외) */
	more: number;
	seller: { id: string; name: string; handle: string } | null;
	/** 첫 크리에이터 말고 남은 크리에이터 수 */
	seller_more: number;
	courier: string | null;
	tracking_no: string | null;
	shipped_at: string | null;
	delivered_at: string | null;
	refunded_at: string | null;
	console: AdminOrderConsole;
};
export type AdminOrderList = { tabs: Record<OrderTab, number>; rows: AdminOrderRow[] };

/** 0133 myr_admin_order_log 한 줄 — by: auto(시각 칸에서) · operator(운영 처리 기록 0132) */
export type AdminOrderLog = {
	at: string;
	by: 'auto' | 'operator';
	action: string;
	detail: { due?: string; method?: string; amount?: number; lines?: number; courier?: string | null; tracking_no?: string; ebut?: boolean; code?: string; kind?: string; qty?: number; reason?: string; before?: string; before_courier?: string; delivered_at?: string; tries?: number; /** 예외 환불 때 이벗에 발주돼 있던 줄 수(0145 · 있을 때만) */ ebut_waiting?: number };
};
/** 상세 줄 — 고객 화면과 같은 줄(OrderItem) + 운영 칸 */
export type AdminOrderLine = OrderItem & { refundAmount: number; hasRefund: boolean; sellerId: string; ebut: boolean; overdue: boolean; /** 배송 중인 대상 줄(0134 myr_line_in_transit) — 정정 창 고칠 상자 */ inTransit: boolean };
export type AdminOrderClaim = { code: string; kind: 'refund' | 'exchange'; status: string; created_at: string };
export type AdminOrderDetail = {
	row: AdminOrderRow;
	order: { payment_method: string | null; items_amount: number; shipping_fee: number; net: number; refund_reason: string | null; memo: string | null };
	/** 가린 값(0133 myr_mask_*) — 원문은 [보기] 때만 서버에서(열람 기록) */
	recipient: { name: string; phone: string | null; address: string | null };
	lines: AdminOrderLine[];
	claims: AdminOrderClaim[];
	log: AdminOrderLog[];
	ebut_fail: AdminEbutFail | null;
	/** 0145 예외 환불 — 대상이 아니면 null(입금 대기 · 취소 · 환불 끝) · claim = 진행 중인 교환 · 환불 요청이 있어 잠김(그 요청 코드) · amount = 바로 환불될 금액(실제 환불과 같은 precheck) */
	refund: AdminOrderRefund | null;
};
export type AdminOrderRefund = { state: 'ok' | 'claim'; claim: string | null; amount: number | null; reason_max: number; /** 이벗에 발주됐고 아직 안 나간 줄 수(myr_order_ebut_waiting) — 환불해도 이벗 주문은 그대로 */ ebut_waiting?: number };

/** 서버 줄 JSON → 상세 줄(공용 itemFromJson + 운영 칸) */
export function lineFromJson(v: unknown): AdminOrderLine | null {
	const it = itemFromJson(v);
	if (!it || !v || typeof v !== 'object') return null;
	const o = v as Record<string, unknown>;
	return {
		...it,
		refundAmount: typeof o.refund_amount === 'number' ? o.refund_amount : 0,
		hasRefund: o.has_refund === true,
		sellerId: typeof o.seller_id === 'string' ? o.seller_id : '',
		ebut: o.ebut === true,
		overdue: o.overdue === true,
		inTransit: o.in_transit === true
	};
}

/* ---------------- 공통 글자 ---------------- */

const TAB_NAME: Record<OrderTab, string> = { paid: '결제 완료', wait: '입금 대기', shipping: '배송 중', delivered: '배송 완료', refunded: '환불', all: '전체' };
const STATUS_CHIP: Record<StatusTab, Chip> = {
	paid: { label: '결제 완료', tone: 'orange' },
	wait: { label: '입금 대기', tone: 'grey' },
	shipping: { label: '배송 중', tone: 'mint' },
	delivered: { label: '배송 완료', tone: 'grey' },
	refunded: { label: '환불', tone: 'red' }
};
const CANCELED_CHIP: Chip = { label: '주문 취소', tone: 'grey' };
const EMPTY = '해당하는 주문이 없어요';

/** "11월 17일"(한국 날짜) — kstStamp 의 날짜 부분 */
export const kstDay = (iso: string | null | undefined) => kstStamp(iso).replace(/ (오전|오후) .*$/, '');

/** 상태 칩 — 서버 탭 그대로 · 결제 완료인데 이벗 발주가 끝났으면 "배송 준비 중" */
export function statusChip(k: AdminOrderConsole): Chip {
	if (!k.tab) return CANCELED_CHIP;
	if (k.tab === 'paid' && k.preparing) return { label: '배송 준비 중', tone: 'orange' };
	return STATUS_CHIP[k.tab];
}
const overdueChip = (k: AdminOrderConsole, withDays: boolean): Chip | null =>
	k.overdue ? { label: withDays ? `배송 완료 예외 · 발송 ${k.overdue_days ?? 0}일째` : '배송 완료 예외', tone: 'red' } : null;
const claimChip = (k: AdminOrderConsole): Chip | null => (k.claim ? { label: '교환 · 환불 요청', tone: 'orange' } : null);
/** 이벗 실패 칩 · 둘째 줄 글자 — 서버 종류별 표(시안 §6-1 "이벗 발주 실패" · 송장 수집 실패는 같은 모양) */
const EBUT_FAIL_NAME: Record<EbutFailKind, string> = { prepare: '이벗 발주 실패', sync: '이벗 송장 수집 실패' };
const ebutFailChip = (k: AdminOrderConsole): Chip | null => (k.ebut_fail ? { label: EBUT_FAIL_NAME[k.ebut_fail], tone: 'red' } : null);
/** 상세 빨간 상자(시안 §6-2) — 종류별 안내 세 줄 */
const EBUT_FAIL_BOX: Record<EbutFailKind, (f: AdminEbutFail) => string[]> = {
	prepare: (f) => [`이벗 발주가 ${f.tries}번 실패했어요(${kstStamp(f.at)})`, '이벗 관리자에서 아래 상품코드로 상품이 등록돼 있는지 확인해 주세요', '해결하면 다음 영업일 11시에 다시 발주돼요'],
	sync: (f) => [`이벗 송장 수집이 ${f.tries}번 실패했어요(${kstStamp(f.at)})`, '이벗 관리자에서 아래 상품의 출고 · 송장을 확인해 주세요', '오후 6시 수집 때 다시 가져와요 · 급하면 [송장 입력]으로 직접 넣어 주세요']
};

const creatorText = (r: AdminOrderRow) => (r.seller ? `${r.seller.name}${r.seller_more ? ` 외 ${r.seller_more}명` : ''}` : '—');
const titleOf = (r: AdminOrderRow) => (r.first ? `${r.first.name}${r.more ? ` 외 ${r.more}개` : ` × ${r.first.qty}`}` : '—');

/* ---------------- 목록(§6-1) ---------------- */

export function listView(res: AdminOrderList) {
	const rows = res.rows.map((r) => {
		const k = r.console;
		const chips = [statusChip(k), ebutFailChip(k), overdueChip(k, true), claimChip(k), k.partial_refund ? ({ label: '부분 환불', tone: 'grey' } as Chip) : null].filter((c): c is Chip => !!c);
		const ship = k.ebut_fail
			? `${EBUT_FAIL_NAME[k.ebut_fail]}(확인 필요)`
			: r.tracking_no
			? `${r.courier ?? '택배'} ${r.tracking_no}`
			: k.tab === 'paid'
				? k.preparing
					? '이벗 발주됨 · 송장 대기'
					: '송장 입력 전'
				: k.tab === 'wait'
					? `${kstDay(r.deposit_due_at)}까지 입금`
					: '송장 없음';
		return {
			code: r.code,
			href: `/orders/${encodeURIComponent(r.code)}`,
			thumb: r.first ? thumbOf(r.first) : { img: null, tile: 'slate', icon: 'pill' },
			chips,
			meta: `${displayCode(r.code)} · ${r.paid_at ? `${kstDay(r.paid_at)} 결제` : `${kstDay(r.created_at)} 주문`} · ${r.buyer}`,
			title: titleOf(r),
			sub: `${creatorText(r)} · ${ship}`,
			right: won(r.amount)
		};
	});
	return {
		tabs: ORDER_TABS.map((id) => ({ id, name: TAB_NAME[id], count: res.tabs[id] ?? 0 })),
		rows,
		empty: EMPTY
	};
}

/* ---------------- 상세(§6-2) ---------------- */

export type OrderAction = 'ship' | 'fixShip' | 'delivered';
const CLAIM_KIND: Record<string, string> = { refund: '환불', exchange: '교환' };
const CLAIM_STATUS: Record<string, string> = { pending: '크리에이터 확인 대기', progress: '진행 중', done: '완료', rejected: '거절' };

export function detailView(d: AdminOrderDetail) {
	const r = d.row;
	const k = r.console;
	const { boxes, single } = shipBoxes(d.lines);
	const multiCreator = r.seller_more > 0;
	const done = r.delivered_at
		? { text: kstDay(r.delivered_at), tone: 'plain' as Tone }
		: k.overdue
			? { text: `기록 없음 · 발송 ${k.overdue_days ?? 0}일째`, tone: 'red' as Tone }
			: k.tab === 'refunded'
				? { text: `${kstDay(r.refunded_at)} 환불`, tone: 'plain' as Tone }
				: { text: '배송 중', tone: 'plain' as Tone };
	const actions: OrderAction[] = [];
	if (k.can.ship) actions.push('ship');
	if (k.can.fix_ship) actions.push('fixShip');
	if (k.can.deliver) actions.push('delivered');
	const creators = [...new Map(d.lines.map((l) => [l.sellerId, `${l.creator} ${l.creatorHandle}`])).values()];
	return {
		code: r.code,
		title: displayCode(r.code),
		headChips: [statusChip(k), ebutFailChip(k), overdueChip(k, false), claimChip(k)].filter((c): c is Chip => !!c),
		sub: `${r.paid_at ? `${kstDay(r.paid_at)} 결제` : `${kstDay(r.created_at)} 주문`} · ${r.buyer}`,
		lines: d.lines.map((l) => ({
			id: l.id,
			name: [l.option ? `${l.name} · ${l.option}` : l.name, multiCreator ? l.creator : null].filter(Boolean).join(' · '),
			qtyText: l.hasRefund ? `${l.qty}개 · 환불 ${l.refundedQty}` : `${l.qty}개`,
			amountText: won(l.amount),
			dim: !l.valid
		})),
		recipient: [
			{ k: '수취인', masked: d.recipient.name, field: 'name' as const },
			{ k: '연락처', masked: d.recipient.phone ?? '—', field: 'phone' as const },
			{ k: '주소', masked: d.recipient.address ?? '—', field: 'address' as const }
		],
		payment:
			k.tab === 'wait'
				? `${d.order.payment_method ?? '가상계좌'} · ${kstDay(r.deposit_due_at)}까지 입금 · ${won(r.amount)}`
				: `${d.order.payment_method ?? '결제'} · ${r.paid_at ? kstDay(r.paid_at) : '—'} · ${won(r.amount)}`,
		refund: r.refund_amount ? `환불 ${won(r.refund_amount)} · 남은 금액 ${won(k.net)}${d.order.refund_reason ? ` · ${d.order.refund_reason}` : ''}` : null,
		creators: creators.join(', ') || '—',
		memo: d.order.memo,
		claims: d.claims.map((c) => `${c.code} · ${CLAIM_KIND[c.kind] ?? c.kind} · ${CLAIM_STATUS[c.status] ?? c.status}`),
		/** 송장 상자 — 보통 하나(single) · 크리에이터가 나눠 보내면 상자마다 담긴 상품 */
		ship: boxes.map((b) => ({ carrier: b.courier ?? '택배', tracking: b.trackingNo, shippedText: kstDay(b.shippedAt), names: single ? null : b.names.join(', ') })),
		done,
		noShip: k.ebut_fail
			? { text: EBUT_FAIL_NAME[k.ebut_fail], tone: 'red' as Tone }
			: k.tab === 'paid'
				? k.preparing
					? { text: '이벗 발주됨 · 오후 6시 송장 수집', tone: 'grey' as Tone }
					: { text: '아직 입력하지 않았어요', tone: 'orange' as Tone }
				: { text: '—', tone: 'plain' as Tone },
		/** [송장 정정] 창의 고칠 상자 — 배송 중인 줄(서버 in_transit)의 상자만 · 송장 칸과 같은 순서 · 고른 상자의 송장을 서버로(0134 fix from).
		 *  배송 완료된 상자는 빠진다(받은 상품에 배송 시작 메일이 다시 가지 않게 · 서버도 BOX_DELIVERED) */
		fixBoxes: shipBoxes(d.lines.filter((l) => l.inTransit)).boxes.map((b) => ({ carrier: b.courier ?? '택배', tracking: b.trackingNo, names: b.names.join(', ') })),
		/** 송장 입력 창 안내 — 이벗에 이미 발주된 주문(배송 준비 중 · 18시 이벗 송장 수집이 그 송장으로 바꿀 수 있다 · 2026-12-02 결정) */
		ebutNote: k.preparing ? '이벗에 이미 발주된 주문이에요 · 이벗 송장이 오면 그 송장으로 바뀌어요' : null,
		overdue: k.overdue
			? {
					title: '자동으로 배송 완료되지 않는 주문이에요',
					cases: ['운영이 직접 입력한 송장', '이벗에서 취소된 주문', '송장 수집이 실패한 경우'],
					foot: '택배 조회로 도착을 확인한 뒤 [배송 완료]로 기록해 주세요'
				}
			: null,
		/** 이벗 실패 빨간 상자(송장 칸 위) — 서버 판정 그대로 · 줄마다 상품명 · 상품코드([복사]) */
		ebutFail: d.ebut_fail
			? {
					lines: EBUT_FAIL_BOX[d.ebut_fail.kind](d.ebut_fail),
					reason: d.ebut_fail.reason,
					items: d.ebut_fail.items.map((i) => ({ id: i.id, name: i.option ? `${i.name} · ${i.option}` : i.name, code: i.code }))
				}
			: null,
		log: orderLogView(d.log),
		actions,
		/** [예외 환불](0145 · 시안 §6-2 빨강 옅게) — 서버 refund 그대로. 잠겼으면(진행 중인 교환 · 환불 요청) 버튼을 잠그고 그 요청으로 가는 링크 */
		exceptionRefund: d.refund
			? {
					locked: d.refund.state === 'claim',
					claim: d.refund.claim,
					claimHref: d.refund.claim ? `/cs/${encodeURIComponent(d.refund.claim)}` : null,
					amountText: d.refund.amount !== null ? won(d.refund.amount) : null,
					/** 이벗에 이미 발주된 줄이 있으면 창에 보여 줄 안내(없으면 null) — 줄 수는 서버 refund.ebut_waiting */
					ebutNote: exceptionRefundEbutNote(d.refund.ebut_waiting ?? 0),
					reasonMax: d.refund.reason_max || REASON_MAX
				}
			: null
	};
}

/* ---------------- 처리 이력 ---------------- */

/** 처리 이력 한 줄 글자 — 서버가 남긴 동작 · 내용을 그대로 글자로 */
export function orderLogText(e: Pick<AdminOrderLog, 'action' | 'detail'>): string {
	const d = e.detail ?? {};
	switch (e.action) {
		case 'deposit_wait':
			return `무통장 입금 주문 · ${kstDay(d.due)}까지 입금`;
		case 'paid':
			return `${d.method ? `${d.method} ` : ''}결제 완료${d.amount !== undefined ? ` · ${won(d.amount)}` : ''}`;
		case 'ebut_registered':
			return '이벗 발주 · 배송 준비 중';
		case 'ebut_fail':
			return [`${EBUT_FAIL_NAME[d.kind as EbutFailKind] ?? EBUT_FAIL_NAME.prepare}${d.tries ? `(${d.tries}번)` : ''}`, d.reason ?? null].filter(Boolean).join(' · ');
		case 'shipped':
			return `${d.ebut ? '이벗 송장 수집' : '송장 입력'} · ${d.courier ?? '택배'} ${d.tracking_no ?? ''}`.trim();
		case 'delivered':
			return '배송 완료';
		case 'claim':
			return `${CLAIM_KIND[d.kind ?? ''] ?? '교환 · 환불'} 요청${d.code ? ` ${d.code}` : ''} 접수`;
		case 'refund':
			// 토스 취소 기록은 금액 · 사유(취소 한 번 = 한 줄) · 옛 주문(줄 칸)은 수량 · 금액
			return [d.qty !== undefined ? `${d.qty}개 환불` : '환불', won(d.amount ?? 0), d.reason ?? null].filter(Boolean).join(' · ');
		case 'recipient_view':
			return '수취인 정보 열람';
		case 'ship':
			return `송장 입력 · ${d.courier ?? '택배'} ${d.tracking_no ?? ''}`.trim();
		case 'fix_ship':
			return `송장 정정 · ${d.before_courier && d.before_courier !== d.courier ? `${d.before_courier} ` : ''}${d.before ?? ''} → ${d.courier && d.before_courier !== d.courier ? `${d.courier} ` : ''}${d.tracking_no ?? ''}`;
		case 'deliver':
			return `배송 완료 기록 (${kstDay(d.delivered_at)})`;
		case 'exception_refund':
			return ['예외 환불', won(d.amount ?? 0), d.reason ?? null, (d.ebut_waiting ?? 0) > 0 ? `이벗 발주된 줄 ${d.ebut_waiting}건` : null].filter(Boolean).join(' · ');
		default:
			return e.action;
	}
}
/** 처리 이력 → 타임라인 줄(오래된 것부터 · 서버 순서 그대로) */
export const orderLogView = (log: AdminOrderLog[]): LogEntry[] => log.map((e) => ({ at: kstStamp(e.at), text: orderLogText(e), who: e.by === 'operator' ? '운영' : '자동' }));

export type OrderDetailView = ReturnType<typeof detailView>;

/** 오늘(한국 날짜 'YYYY-MM-DD') — 배송 완료 창의 처음 값 · 고를 수 있는 끝 날짜(최종 판정은 서버 myr_deliver_date_ok) */
export const kstToday = (now: Date = new Date()) => new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Seoul' }).format(now);

/** 배송 완료 거절 문구 — 날짜가 틀리면 서버가 준 발송 시각을 넣는다(0134 BAD_DATE + shipped_at) */
export function deliverFailText(r: { code?: string; message?: string; shippedAt?: string | null }): string {
	if (r.code === 'BAD_DATE' && r.shippedAt) return `배송일은 발송일(${kstDay(r.shippedAt)}) 이후 · 오늘 이전이어야 해요`;
	return r.message ?? '잠시 후 다시 시도해주세요';
}

/** 예외 환불 거절 문구(0145 /api/orders/[code]/refund) — 확인 RPC 거절은 운영 문구 · 환불 함수 거절(토스 · 금액)은 refund-rules 문구 */
const EXCEPTION_REFUND_FAIL: Record<string, string> = {
	NOT_FOUND: '주문을 찾을 수 없어요',
	REASON_REQUIRED: '환불 사유를 적어 주세요',
	CLAIM_OPEN: '진행 중인 교환 · 환불 요청이 있어요 — 교환 · 환불 화면에서 먼저 처리해 주세요',
	WRONG_STATUS: '예외 환불할 수 있는 주문이 아니에요 — 화면을 새로 고쳐 확인해 주세요',
	NO_SERVICE_KEY: '환불 처리가 아직 설정되지 않았어요',
	DB_ERROR: '잠시 후 다시 시도해주세요'
};
export function exceptionRefundFailText(r: { code?: string; message?: string | null; max?: number }): string {
	if (r.code === 'BAD_REASON') return `환불 사유는 ${(r.max ?? REASON_MAX).toLocaleString('ko-KR')}자까지 적을 수 있어요`;
	return (r.code && EXCEPTION_REFUND_FAIL[r.code]) || refundMessage(r.code ?? '', r.message);
}
/** 예외 환불 창 안내 — 이벗에 이미 발주된 줄(배송 준비 중)은 환불해도 이벗 주문이 취소되지 않는다(이벗에 주문 취소 API 가 없다 · 0145). 줄 수는 서버가 센다 */
export const exceptionRefundEbutNote = (n: number): string | null =>
	n > 0 ? `이벗에 이미 발주된 상품이 ${n}건 있어요 · 환불해도 이벗 주문은 취소되지 않으니 이벗 관리자에서 따로 취소해 주세요` : null;
/** 예외 환불 성공 알림 — 이벗에 발주된 줄이 있었으면(확인 응답의 환불 직전 값) 할 일을 한 번 더 */
export const exceptionRefundToast = (title: string, r: { already: boolean; amount: number; ebutWaiting?: number }): string =>
	r.already ? '이미 환불된 주문이에요' : `${title} · ${won(r.amount)}을 환불했어요${(r.ebutWaiting ?? 0) > 0 ? ` · 이벗 관리자에서 발주 ${r.ebutWaiting}건을 취소해 주세요` : ''}`;

/** 홈 · 메뉴 숫자(0133 myr_app_admin_order_counts) */
export type AdminOrderCounts = { overdue: number; overdueOldest: number | null; /** 0138 이벗 발주 · 송장 수집 실패 주문 수(홈 "이벗 발주 실패" · 주문 메뉴 배지) */ ebutFail: number };
export function orderCountsFromJson(v: unknown): AdminOrderCounts | null {
	if (!v || typeof v !== 'object') return null;
	const o = v as Record<string, unknown>;
	return { overdue: typeof o.overdue === 'number' ? o.overdue : 0, overdueOldest: typeof o.overdue_oldest === 'number' ? o.overdue_oldest : null, ebutFail: typeof o.ebut_fail === 'number' ? o.ebut_fail : 0 };
}
