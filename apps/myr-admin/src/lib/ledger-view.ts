/**
 * 운영 콘솔 제조금액 원장 화면 — 서버 응답(0146 `myr_app_admin_ledgers` · `myr_app_admin_ledger` · `myr_app_admin_ledger_counts`)을 화면 모양으로(목록 · 상세 · 홈/메뉴 숫자).
 * `$env` · `$app` 을 import 하지 않는 순수 모듈 — `src/test/ledger-view.test.ts`.
 * 판정(탭 · 상환 상태 · 금액 · 갚은 비율 · 보증금 · 차수 상태 · 보류된 정산 · 다음 정산 시각 · 남은 날 수)은 서버 값을 그대로 쓰고, 여기서는 글자 · 칩 · 링크만 고른다(백엔드 원칙 1).
 */
import { won } from './format';
import type { Chip } from './mock/types';
import { kstStamp, ledgerChips, productStatusChip, thumbOf, type AdminLedger, type DbProductStatus } from './product-view';

export type LedgerTab = 'repay' | 'done' | 'none' | 'all';
export const DEFAULT_LEDGER_TAB: LedgerTab = 'repay';
const TABS: { id: LedgerTab; name: string }[] = [
	{ id: 'repay', name: '상환 중' },
	{ id: 'done', name: '상환 완료' },
	{ id: 'none', name: '제조금액 없음' },
	{ id: 'all', name: '전체' }
];
export const isLedgerTab = (v: unknown): v is LedgerTab => TABS.some((t) => t.id === v);

/** 0146 myr_admin_ledger_row — state: 서버 탭(repay · done · none · 원장 화면이 다루지 않는 상품이면 null) · ledger: 원장 요약(없으면 null) · held: 보류된 정산 */
export type AdminLedgerRow = {
	id: string;
	code: string;
	name: string;
	status: DbProductStatus;
	tile: string | null;
	icon: string;
	thumb_url: string | null;
	seller: { id: string; name: string; handle: string };
	state: 'repay' | 'done' | 'none' | null;
	ledger: AdminLedger | null;
	held: { months: string[]; settle: number } | null;
};
/** 0146 myr_admin_settle_next — 다음 정산(정산월 · 시각 · 남은 날 수) */
export type AdminSettleNext = { month: string; at: string; days: number };
export type AdminLedgerList = { tabs: Record<LedgerTab, number>; rows: AdminLedgerRow[]; next: AdminSettleNext | null };
/** 0087 myr_mfg_batch_json + 0146 state(void 무효 · refunded 환급 완료 · held 보관 중 · unpaid 입금 확인 전) */
/** can_fix(0147) — 정정할 수 있는 차수(myr_mfg_batch_fixable · [정정] 창의 차수 칩) */
export type AdminLedgerBatch = { seq: number; amount: number; deposit_amount: number; note: string | null; created_at: string; state: 'void' | 'refunded' | 'held' | 'unpaid'; can_fix?: boolean };
/** 0147 myr_admin_ledger_form — 입력 창에 필요한 값(다음 차수 · 원장 없음 여부 · 보류된 정산 · 금액 · 메모 한도 · 보증금 비율 · 다음 정산) */
export type AdminLedgerForm = { seq: number; first: boolean; held: { months: string[]; settle: number } | null; min: number; max: number; note_max: number; deposit_pct: number; next: AdminSettleNext | null };
export type AdminLedgerDetail = {
	row: AdminLedgerRow;
	batches: AdminLedgerBatch[];
	/** 상계 이력 — 최근 회차부터(서버 순서) */
	offsets: { month: string; offset: number; after: number | null }[];
	deposit_pct: number;
	next: AdminSettleNext | null;
	/** 0147 — 버튼([제조 차수 추가] · [정정] · myr_admin_ledger_can) · 입력 창 값 */
	can?: { add: boolean; fix: boolean };
	form?: AdminLedgerForm;
};

/** '2026-10' → '10월' */
const monthName = (ym: string) => `${Number(ym.slice(5, 7))}월`;
/** 보류된 정산월 — ['2026-10'] → '10월분' · 여러 달이면 '10월 · 11월분' */
const heldMonths = (months: string[]) => `${months.map(monthName).join(' · ')}분`;
/** "다음 정산 12월 1일 오후 1시 · D-14"(서버 시각 · 남은 날 수 그대로 · 오늘이면 "오늘") */
export function nextText(n: AdminSettleNext | null): string {
	if (!n) return '';
	return `다음 정산 ${kstStamp(n.at).replace(/:00$/, '시')} · ${n.days > 0 ? `D-${n.days}` : '오늘'}`;
}

const NONE_CHIP: Chip = { label: '제조금액 확인 중', tone: 'red' };

export function listView(res: AdminLedgerList, tab: LedgerTab) {
	return {
		tabs: TABS.map((t) => ({ id: t.id, name: t.name, count: res.tabs[t.id] ?? 0, hot: t.id === 'none' })),
		summary: nextText(res.next),
		/** 제조금액 없음 탭 위 주황 띠(시안 — 위쪽 알림 카드는 없다 · 제조금액이 없는 상품은 이 탭에서 한 번만) */
		band: tab === 'none' && (res.tabs.none ?? 0) > 0 ? '제조금액이 입력되지 않으면 정산이 보류돼요 · 정산일 전에 입력하면 다음 정산에서 지급돼요' : null,
		rows: res.rows.map((r) => {
			const l = r.ledger;
			const base = { id: r.id, thumb: thumbOf(r), title: r.name };
			return l
				? {
						...base,
						chips: ledgerChips(l),
						sub: `${r.seller.name} · 제조금액 ${won(l.total)} · 상계 ${won(l.offset)}`,
						bar: { pct: l.pct, text: `${l.pct}%` },
						right: won(l.remaining),
						rightTone: (l.paid_off ? 'grey' : 'plain') as 'plain' | 'grey',
						rightSub: '남은 제조금액',
						href: `/settle/ledger/${r.id}` as string | null
					}
				: {
						...base,
						chips: [NONE_CHIP],
						sub: r.held ? `${r.seller.name} · 제조금액이 없어요 · ${heldMonths(r.held.months)} 정산금 ${won(r.held.settle)} 보류 중` : `${r.seller.name} · 제조금액이 없어요 · 정산이 보류돼요`,
						bar: undefined,
						right: undefined,
						rightTone: 'grey' as 'plain' | 'grey',
						rightSub: undefined,
						/** 원장이 없으면 상세가 없다 — 줄 · [제조금액 입력] 이 입력 창을 연다(쓰기는 다음 단계) */
						href: null as string | null
					};
		})
	};
}

const BATCH_REFUND: Record<AdminLedgerBatch['state'], { label: string; tone: 'dim' | 'plain' | 'grey' }> = {
	void: { label: '무효', tone: 'dim' },
	refunded: { label: '환급 완료', tone: 'plain' },
	held: { label: '보관 중', tone: 'grey' },
	unpaid: { label: '입금 전', tone: 'grey' }
};

/** 원장 상세 — 원장이 없으면(서버 ledger null) null → 화면이 "제조금액 원장이 없어요" */
export function detailView(d: AdminLedgerDetail | null) {
	const r = d?.row;
	const l = r?.ledger;
	if (!d || !r || !l) return null;
	return {
		id: r.id,
		name: r.name,
		thumb: thumbOf(r),
		creator: { name: r.seller.name, handle: r.seller.handle },
		statusChip: productStatusChip(r),
		chips: ledgerChips(l),
		stats: [
			{ k: '제조금액 합', v: won(l.total), hot: false },
			{ k: '상계한 금액', v: won(l.offset), hot: false },
			{ k: '남은 제조금액', v: won(l.remaining), hot: !l.paid_off },
			{ k: `보증금 (${d.deposit_pct}%)`, v: won(l.deposit.total), hot: false }
		],
		depositHead: `보증금 (${d.deposit_pct}%)`,
		pct: l.pct,
		barText: `${l.pct}% 상계 · ${l.paid_off ? '상환 완료' : '상환 중'}`,
		/** 버튼 — 서버 can 그대로(없으면 숨김) */
		can: { add: !!d.can?.add, fix: !!d.can?.fix },
		rounds: d.batches.map((b) => ({
			n: `${b.seq}차`,
			entered: kstStamp(b.created_at).replace(/ (오전|오후) .*$/, ''),
			refund: BATCH_REFUND[b.state],
			memo: b.note || '메모 없음',
			amountText: won(b.amount),
			depositText: won(b.deposit_amount),
			void: b.state === 'void'
		})),
		/** [정정] 창의 차수 칩 — 서버 can_fix 인 차수만 · 고르면 지금 금액 · 메모를 채운다 */
		fixable: d.batches.filter((b) => b.can_fix).map((b) => ({ seq: b.seq, n: `${b.seq}차`, amount: b.amount, note: b.note ?? '' })),
		offsets: d.offsets.map((o) => ({ month: `${monthName(o.month)}분`, text: '정산금에서 상계', amountText: won(o.offset), afterText: o.after === null ? '—' : won(o.after) })),
		offsetsEmpty: '아직 상계한 금액이 없어요 · 첫 정산에서 상계가 시작돼요',
		note: '제조금액은 매달 정산금에서 상계해요, 다 갚으면 보증금을 그 정산에서 돌려줘요'
	};
}
export type LedgerDetailView = NonNullable<ReturnType<typeof detailView>>;

/** [제조금액 입력](원장 없음) · [제조 차수 추가] 창 문구 — 시안 ledNew · ledAdd. 제목 · 안내 · 버튼 이름은 서버 값(first · held · seq · deposit_pct · next)으로 고른다.
 *  보증금 금액은 화면에서 계산하지 않는다(비율만 안내 — 금액은 저장 응답의 deposit · 상품 승인 창과 같은 방식).
 *  보류된 정산의 지급액도 계산하지 않는다 — 넣는 제조금액에 따라 달라지므로 "상계하고 남은 금액"이라고만 안내하고, 금액은 저장 응답(held.payout)으로 알린다 */
export function amountModalView(f: AdminLedgerForm, who: { product: string; creator: string }) {
	const nextDay = f.next ? kstStamp(f.next.at).replace(/ (오전|오후) .*$/, '') : '';
	return {
		title: f.first ? '제조금액 입력' : '제조 차수 추가',
		desc: `${who.product} · ${who.creator} · ${f.seq}차`,
		hint: `보증금은 제조금액의 ${f.deposit_pct}%로 서버가 계산해 원장에 적어요 · 입력하면 바로 보관 중으로 기록돼요`,
		info: f.held
			? // 보류된 정산금이 그대로 나가지 않는다 — 방금 넣는 제조금액을 그 정산금에서 먼저 상계한다(지급액은 저장 응답 held.payout 으로 알린다)
			  `보류된 ${heldMonths(f.held.months)} 정산금 ${won(f.held.settle)}이 확정돼요 · 제조금액을 먼저 상계하고 남은 금액을 다음 정산${nextDay ? `(${nextDay})` : ''}에서 지급해요`
			: f.first
				? '다음 정산부터 정산금에서 상계가 시작돼요'
				: '남은 제조금액에 더해져요 · 다음 정산부터 상계해요',
		ok: f.held ? '보류 확정' : f.first ? '원장 만들기' : '차수 추가',
		noteMax: f.note_max
	};
}

/** 홈 칩 "제조금액 미입력" · 정산 메뉴 배지(0146 myr_app_admin_ledger_counts — 제조금액 없음 탭 건수) */
export type AdminLedgerCounts = { none: number };
export function ledgerCountsFromJson(v: unknown): AdminLedgerCounts | null {
	if (!v || typeof v !== 'object') return null;
	const n = Number((v as { none?: unknown }).none);
	return Number.isFinite(n) ? { none: n } : null;
}
