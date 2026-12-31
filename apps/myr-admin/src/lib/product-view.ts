/**
 * 운영 콘솔 상품 화면 — 서버 응답(0129 `myr_app_admin_products` · `myr_app_admin_product` · 0132 처리 이력 log)을 화면 모양으로(목록 · 상품 관리 · 신규 심사 · 수정 심사).
 * `$env` · `$app` 을 import 하지 않는 순수 모듈 — `src/test/product-view.test.ts`.
 * 판정(탭 · 줄 종류 · 기다린 날 · 버튼 · 재고 잠금 · 원장 칸 · 품절 · 남은 재고)은 서버 `console` · 행 값을 그대로 쓰고, 여기서는 글자 · 칩 · 링크만 고른다(백엔드 원칙 1).
 * 바뀐 섹션은 공용 `changedPayloadSections`(크리에이터 콘솔 "변경됨"과 같은 함수).
 */
import { myrCategoryName } from '@sellery/myr-core/categories';
import { PRODUCT_SECTION_BY_STEP, changedPayloadSections, comparablePayload } from '@sellery/myr-core/product-sections';
import { rejectItemsOf, type RejectItem, type SellerProductPayload } from '@sellery/myr-core/seller-products';
import { won } from './format';
import type { Chip, LogEntry, SecItem, SecNo } from './mock/types';

export type ProductTab = 'review' | 'live' | 'ended';
export type DbProductStatus = 'draft' | 'pending' | 'listed' | 'paused' | 'rejected' | 'ended';

/** 0129 myr_admin_product_console */
export type AdminProductConsole = {
	tabs: ProductTab[];
	counted: ProductTab[];
	kind: 'new' | 'rev' | 'etc';
	waiting: boolean;
	wait_since: string | null;
	wait_days: number | null;
	since: string | null;
	since_days: number | null;
	rev_open: boolean;
	/** 판매 중인데 품절 — 품절 칩 · 재고 빨강 */
	sold_out_live: boolean;
	/** 버튼 — review(신규 심사 승인 · 반려) · pause · resume · stock · end. 서버 RPC 허용도 같은 함수(0130 myr_admin_product_can) */
	can: { review: boolean; pause: boolean; resume: boolean; stock: boolean; end: boolean };
	stock_locked: boolean;
	/** 승인된 적 있는 상품(판매 중 · 일시중지 · 판매 종료) — 이벗 상품코드 줄 */
	was_approved: boolean;
	has_ledger: boolean;
	show_ledger: boolean;
};

/** 0129 myr_admin_product_row */
export type AdminProductRow = {
	id: string;
	code: string;
	name: string;
	status: DbProductStatus;
	category: string | null;
	unit: string;
	price: number;
	tile: string | null;
	icon: string;
	thumb_url: string | null;
	stock: number;
	stock_left: number | null;
	sold_out: boolean;
	ebut_goods_code: string | null;
	/** 0139 재고 출처(myr_ebut_stock_state) — none 이벗 코드 없음 · ok 이벗 재고 · missing 이벗에 없는 코드 · unknown 아직 못 가져옴 */
	ebut_stock?: 'none' | 'ok' | 'missing' | 'unknown';
	reject_reason: string | null;
	reject_items: RejectItem[];
	submitted_at: string | null;
	reviewed_at: string | null;
	seller: { id: string; name: string; handle: string; platform: string | null; avatar_url: string | null };
	groupbuy_pct: number | null;
	revision: { id: string; status: string; submitted_at: string | null; reviewed_at: string | null; reject_reason: string | null } | null;
	console: AdminProductConsole;
};

export type AdminProductList = { ok: true; tabs: Record<ProductTab, number>; rows: AdminProductRow[] };
export type AdminLedger = { total: number; offset: number; remaining: number; pct: number; paid_off: boolean; deposit: { total: number; held: number; refunded: number; state: 'held' | 'unpaid' | 'refunded' } };
export type AdminProductDetail = {
	row: AdminProductRow;
	product: SellerProductPayload;
	revision: { id: string; submittedAt: string | null; fields: SellerProductPayload } | null;
	revisions: { status: string; submitted_at: string | null; reviewed_at: string | null; reject_reason: string | null }[];
	ledger: AdminLedger | null;
	/** 처리 이력(0132 myr_admin_product_log) — 오래된 것부터 · 서버가 순서를 정한다 */
	log: AdminProductLog[];
};

/** 0132 myr_admin_product_log 한 줄 — by: operator(운영 처리 기록) · creator(심사 요청 시각) */
export type AdminProductLog = {
	at: string;
	by: 'operator' | 'creator';
	action: string;
	/** 제조금액 원장 기록(0147 mfg_add · mfg_fix · mfg_note) — seq · from_seq · amount · deposit · first · held_confirmed */
	detail: {
		reason?: string; items?: number; stock_left?: number; ebut_code?: string; mfg_amount?: number; before?: number | string; after?: number | string;
		seq?: number; from_seq?: number; amount?: number; deposit?: number; first?: boolean; held_confirmed?: number;
	};
};

/* ---------------- 공통 글자 ---------------- */

const STATUS_CHIP: Record<DbProductStatus, Chip> = {
	draft: { label: '임시저장', tone: 'grey' },
	pending: { label: '심사 대기', tone: 'orange' },
	listed: { label: '판매 중', tone: 'mint' },
	paused: { label: '일시중지', tone: 'grey' },
	rejected: { label: '반려', tone: 'red' },
	ended: { label: '판매 종료', tone: 'grey' }
};
const STATUS_DAYS: Record<DbProductStatus, string> = { draft: '저장', pending: '요청', listed: '승인', paused: '일시중지', rejected: '반려', ended: '판매 종료' };
const PLATFORM: Record<string, string> = { instagram: '인스타그램', youtube: '유튜브', tiktok: '틱톡', blog: '블로그' };
const SEC_NAME: Record<SecNo, string> = { 0: '전체', 1: '기본 정보', 2: '레시피 노트', 3: '왜 만들었나요', 4: '성분', 5: '섭취법', 6: '제품 정보', 7: 'FAQ' };
const secLabel = (k: SecNo) => (k ? `0${k} ${SEC_NAME[k]}` : '전체');
/** 미리보기 안 소제목 — 샵 상세 번호(01 · 왜 만들었나요 ~ 05 · FAQ) */
const shopHead = (k: SecNo) => `0${k - 2} · ${SEC_NAME[k]}`;

const KST_MS = 9 * 3_600_000;
/** "11월 16일 오후 2:40"(한국 시각) — 시각을 글자로만 바꾼다 */
export function kstStamp(iso: string | null | undefined): string {
	const t = iso ? Date.parse(iso) : NaN;
	if (!Number.isFinite(t)) return '—';
	const d = new Date(t + KST_MS);
	const h = d.getUTCHours();
	const h12 = h % 12 === 0 ? 12 : h % 12;
	return `${d.getUTCMonth() + 1}월 ${d.getUTCDate()}일 ${h < 12 ? '오전' : '오후'} ${h12}:${String(d.getUTCMinutes()).padStart(2, '0')}`;
}
/** 서버 날 수 → "N일 전 승인" · "오늘 승인" */
const ago = (days: number | null, what: string) => (days ? `${days}일 전 ${what}` : `오늘 ${what}`);
const stockText = (r: AdminProductRow) => (r.stock_left === null ? '—' : `${r.stock_left.toLocaleString('ko-KR')}개`);
/** 품절 이유 — 이벗 재고를 못 가져온 상품(서버 재고 출처별 표 · 0139) · 그 밖은 이유 없음 */
const SOLD_OUT_WHY: Partial<Record<NonNullable<AdminProductRow['ebut_stock']>, string>> = { missing: '이벗에 없는 코드', unknown: '이벗 재고 확인 전' };
const soldOutText = (r: AdminProductRow) => {
	const why = r.ebut_stock ? SOLD_OUT_WHY[r.ebut_stock] : undefined;
	return why ? `품절 · ${why}` : '품절 · 0개';
};
/** 상품 상태 칩 · 재고 글자 — 크리에이터 상세 상품 표도 같이 쓴다(글자만 · 판정은 서버 행 값) */
export const productStatusChip = (r: Pick<AdminProductRow, 'status'>): Chip => STATUS_CHIP[r.status];
export const productStockText = stockText;
const catText = (r: { category: string | null }) => myrCategoryName(r.category) || '—';
export const platformName = (p: string | null | undefined) => (p && PLATFORM[p]) || p || '—';
/** 상품 사진 자리 — 대표 사진이 있으면 사진, 없으면 타일 색 · 그림 */
export const thumbOf = (r: { thumb_url?: string | null; image_urls?: string[]; tile: string | null; icon: string }) => ({ img: r.thumb_url ?? r.image_urls?.[0] ?? null, tile: r.tile ?? 'slate', icon: r.icon });

/* ---------------- 목록(§4-1) ---------------- */

const TAB_NAME: Record<ProductTab, string> = { review: '심사', live: '판매 중', ended: '판매 종료' };
const EMPTY: Record<ProductTab, string> = { review: '심사를 기다리는 상품이 없어요', live: '판매 중인 상품이 없어요', ended: '판매 종료한 상품이 없어요' };

export function listView(res: AdminProductList, tab: ProductTab) {
	const rows = res.rows.map((r) => {
		const k = r.console;
		const kind = tab === 'review' ? k.kind : 'etc';
		const chips: Chip[] = [kind === 'new' ? { label: '신규 심사', tone: 'orange' } : kind === 'rev' ? { label: '수정 심사', tone: 'orange' } : STATUS_CHIP[r.status]];
		// 공구 할인율은 서버가 판매 중 상품에만 보낸다(0129)
		if (kind === 'etc' && r.groupbuy_pct) chips.push({ label: `공구 중 ${r.groupbuy_pct}%`, tone: 'mint' });
		if (k.rev_open && kind !== 'rev') chips.push({ label: '수정 심사 중', tone: 'orange' });
		if (k.sold_out_live) chips.push({ label: '품절', tone: 'red' });
		const meta =
			kind === 'new'
				? `${k.wait_days ? `심사 ${k.wait_days}일째` : '오늘 요청'} · ${kstStamp(r.submitted_at)} 제출`
				: kind === 'rev'
					? `${k.wait_days ? `요청 ${k.wait_days}일째` : '오늘 요청'} · ${kstStamp(r.revision?.submitted_at)}`
					: ago(k.since_days, STATUS_DAYS[r.status]);
		return {
			id: r.id,
			code: r.code,
			name: r.name,
			thumb: thumbOf(r),
			creator: `${r.seller.name} ${r.seller.handle}`,
			cat: `${catText(r)} · ${r.unit || '—'}`,
			priceText: won(r.price),
			stockText: stockText(r),
			stockTone: (r.stock_left === null ? 'dim' : k.sold_out_live ? 'red' : 'plain') as 'dim' | 'red' | 'plain',
			chips,
			meta,
			href: kind === 'rev' ? `/products/${r.id}/revision` : `/products/${r.id}`
		};
	});
	return {
		tabs: (['review', 'live', 'ended'] as const).map((id) => ({ id, name: TAB_NAME[id], count: res.tabs[id] })),
		summary: { reviewN: res.tabs.review, liveN: res.tabs.live },
		rows,
		empty: EMPTY[tab]
	};
}

/* ---------------- 상품 관리(§4-4) ---------------- */

const DEPOSIT_CHIP: Record<AdminLedger['deposit']['state'], Chip> = {
	held: { label: '보증금 보관 중', tone: 'orange' },
	unpaid: { label: '보증금 입금 전', tone: 'orange' },
	refunded: { label: '보증금 환급 완료', tone: 'grey' }
};

/** 원장 칩(상환 중 / 상환 완료 · 보증금) — 상품 관리 원장 칸 · 원장 목록 · 원장 상세가 같이 쓴다(판정은 서버 paid_off · deposit.state) */
export const ledgerChips = (l: AdminLedger): Chip[] => [l.paid_off ? { label: '상환 완료', tone: 'grey' } : { label: '상환 중', tone: 'orange' }, DEPOSIT_CHIP[l.deposit.state]];

export function manageView(d: AdminProductDetail) {
	const r = d.row;
	const k = r.console;
	const ch = { name: r.seller.name, handle: r.seller.handle, channel: platformName(r.seller.platform) };
	const headChips: Chip[] = [STATUS_CHIP[r.status]];
	if (k.rev_open) headChips.push({ label: '수정 심사 중', tone: 'orange' });
	const l = d.ledger;
	return {
		id: r.id,
		/** 뒤로 가기 탭 — 서버 tabs 첫 칸(그 상품의 기본 탭 · 임시저장은 탭이 없어 심사) */
		backTab: k.tabs[0] ?? ('review' as ProductTab),
		name: r.name,
		thumb: thumbOf(r),
		headChips,
		sub: `${catText(r)} · ${won(r.price)}`,
		subMobile: `${ch.name} ${ch.handle} · ${ch.channel}`,
		info: [
			{ k: '상품코드', v: r.code, red: false },
			{ k: '카테고리', v: catText(r), red: false },
			{ k: '가격', v: won(r.price), red: false },
			{ k: '용량', v: r.unit || '—', red: false },
			// 품절 표시는 목록과 같은 서버 값(sold_out_live — 판매 중일 때만)
			{ k: '재고', v: r.stock_left === null ? '—' : k.sold_out_live ? soldOutText(r) : stockText(r), red: k.sold_out_live },
			{ k: '최근 처리', v: ago(k.since_days, STATUS_DAYS[r.status]), red: false }
		],
		ebut: k.was_approved
			? {
					code: r.ebut_goods_code,
					canEdit: k.can.stock,
					orderCode: r.code,
					info: r.ebut_goods_code
						? '이벗 상품코드를 바꾸면 재고도 새 코드의 이벗 재고로 바뀌어요. 주문은 상품코드로 보내요'
						: '등록하면 지금 넣어 둔 재고 대신 이벗 연동 재고로 바뀌어요. 주문은 상품코드로 보내요'
				}
			: null,
		revNote: k.rev_open ? `수정 심사 중이에요 · ${kstStamp(r.revision?.submitted_at)} 요청 · 승인 전까지 샵은 지금 내용으로 판매돼요` : null,
		showLedger: k.show_ledger,
		ledger: l
			? {
					chips: ledgerChips(l),
					rows: [
						['제조금액 합', won(l.total)],
						['보증금', won(l.deposit.total)],
						['남은 제조금액', won(l.remaining)]
					] as [string, string][],
					pct: l.pct,
					barText: `${l.pct}% 상계`,
					/** [원장 열기] → 제조금액 원장 상세(§10-1 · 0146) */
					href: `/settle/ledger/${r.id}` as string | null
				}
			: null,
		noLedgerNote: '제조금액 원장이 없어요 · 정산일 전에 제조금액을 입력하지 않으면 정산이 보류돼요',
		// 반려 의견 · 사유는 서버가 반려 상태일 때만 남긴다(승인 · 일시중지 때 비움 — myr_app_admin_review_product)
		sent: sentOf(r.reject_items, r.reject_reason),
		/** 처리 이력 — 서버 기록(0132) 그대로 · 여기서는 글자만 */
		log: logView(d.log),
		creator: ch,
		sideNote:
			r.status === 'ended'
				? '판매 종료한 상품은 읽기 전용이에요'
				: r.status === 'rejected'
					? '크리에이터가 고쳐서 다시 요청하면 신규 심사에 올라와요'
					: r.status === 'draft'
						? '크리에이터가 아직 심사를 요청하지 않은 임시저장이에요'
						: null,
		can: k.can,
		stockLock: k.stock_locked ? '이벗 상품코드가 등록돼 있어서 재고는 이벗에서 가져와요' : null,
		pauseNote: '일시중지하면 샵에서 바로 내려가요 · [다시 판매]로 언제든 다시 올릴 수 있어요',
		endNote: '되돌릴 수 없어요, 다시 팔려면 새 상품으로 등록해야 해요',
		stock: r.stock_left
	};
}

/* ---------------- 처리 이력(0132) ---------------- */

const count = (n: number | string | undefined) => `${Number(n ?? 0).toLocaleString('ko-KR')}개`;
const LOG_PLAIN: Record<string, string> = {
	submit: '크리에이터가 심사를 요청했어요',
	resubmit: '크리에이터가 고쳐서 다시 심사를 요청했어요',
	revision_submit: '크리에이터가 수정 심사를 요청했어요',
	pause: '일시중지',
	resume: '다시 판매',
	end: '판매 종료',
	revision_approve: '수정 심사 반영 승인'
};
/** 처리 이력 한 줄 글자 — 서버가 남긴 동작 · 내용(전후 값 · 의견 수)을 그대로 글자로.
 *  반려 내용 { reason, items } 모양은 DB myr_admin_reject_detail(0132) 하나가 만든다(상품 · 수정본 반려 공통) */
export function logText(e: Pick<AdminProductLog, 'action' | 'detail'>): string {
	const d = e.detail ?? {};
	const reject = (what: string) => (d.items ? `${what} · 의견 ${d.items}개` : d.reason ? `${what} · ${d.reason}` : what);
	switch (e.action) {
		case 'approve':
			return ['승인', d.stock_left !== undefined ? `재고 ${count(d.stock_left)}` : null, d.ebut_code ? `이벗 상품코드 ${d.ebut_code}` : null, d.mfg_amount !== undefined ? `제조금액 ${won(d.mfg_amount)}` : null]
				.filter(Boolean)
				.join(' · ');
		case 'reject':
			return reject('반려');
		case 'revision_reject':
			return reject('수정 심사 반려');
		case 'stock':
			return `재고 수정 · ${count(d.before)} → ${count(d.after)}`;
		case 'ebut_code':
			return d.before === undefined ? `이벗 상품코드 입력 · ${d.after}` : d.after === undefined ? `이벗 상품코드 지움 · ${d.before}` : `이벗 상품코드 수정 · ${d.before} → ${d.after}`;
		case 'mfg_add':
			return [`${d.first ? '제조금액 입력' : '제조 차수 추가'} · ${d.seq}차 ${won(Number(d.amount))}`, d.deposit !== undefined ? `보증금 ${won(d.deposit)}` : null, d.held_confirmed ? `보류된 정산 ${d.held_confirmed}건 확정` : null]
				.filter(Boolean)
				.join(' · ');
		case 'mfg_fix':
			return `제조금액 정정 · ${d.from_seq}차 ${won(Number(d.before))} → ${d.seq}차 ${won(Number(d.amount))}`;
		case 'mfg_note':
			return `제조 차수 메모 수정 · ${d.seq}차`;
		default:
			return LOG_PLAIN[e.action] ?? e.action;
	}
}
/** 처리 이력 → 타임라인 줄(오래된 것부터 · 서버 순서 그대로) */
export const logView = (log: AdminProductLog[]): LogEntry[] => log.map((e) => ({ at: kstStamp(e.at), text: logText(e), who: e.by === 'creator' ? '크리에이터' : '운영' }));

/** 보낸 반려 의견 — 섹션 의견이 없으면 사유 한 줄을 "전체"로(공용 rejectItemsOf · 크리에이터 콘솔 "심사 결과"와 같은 함수) */
function sentOf(items: RejectItem[], reason: string | null) {
	return rejectItemsOf(items, reason).map((it) => ({ h: it.step && SEC_NAME[it.step as SecNo] ? `${it.step} ${SEC_NAME[it.step as SecNo]}` : '전체', t: it.msg }));
}

/* ---------------- 심사(§4-2 신규 · §4-3 수정) ---------------- */

type SecKind = 'note' | 'story' | 'rows' | 'faq' | 'empty';
const kindOf = (k: SecNo, has: boolean): SecKind => (!has ? 'empty' : k === 2 ? 'note' : k === 3 || k === 5 ? 'story' : k === 7 ? 'faq' : 'rows');
const paras = (s: string) => s.split(/\n\s*\n/).map((x) => x.trim()).filter(Boolean);

/** 저장 본문 → 샵 상세 섹션 2~7 내용(빈 섹션은 빈 배열 — 샵에서 숨김).
 *  빈 줄(이름 없는 성분 · 제목 없는 섭취 단계 · 빈 FAQ · 빈 태그)은 공용 comparablePayload 가 뺀다 — 바뀐 섹션 판정과 같은 규칙 하나 */
export function sectionItems(raw: SellerProductPayload): Record<Exclude<SecNo, 0 | 1>, SecItem[]> {
	const p = comparablePayload(raw);
	const story = paras(p.story);
	return {
		2: p.note.trim() ? [{ h: '', t: p.note.trim() }] : [],
		3: story.length ? story.map((t, n) => ({ h: n === 0 ? p.story_title.trim() : '', t })) : p.story_title.trim() ? [{ h: p.story_title.trim(), t: '' }] : [],
		4: p.ingredient_rows.map((r) => ({ h: r.name, t: [r.amount, r.why].filter(Boolean).join(' · ') })),
		5: p.howto_steps.map((s) => ({ h: s.t, t: s.d })),
		6: (
			[
				['제형', p.form],
				['포장', p.pack],
				['소비기한', p.shelf_life],
				['보관 방법', p.storage_method]
			] as const
		)
			.filter(([, v]) => v.trim())
			.map(([h, t]) => ({ h, t: t.trim() })),
		7: p.faq.map((f) => ({ h: f.q, t: f.a }))
	};
}
/** 기본 정보 중 상품명 · 가격을 뺀 줄(수정 심사 "그 밖의 기본 정보") */
function basicRows(raw: SellerProductPayload): SecItem[] {
	const p = comparablePayload(raw);
	return [
		{ h: '카테고리', t: myrCategoryName(p.category) || '—' },
		{ h: '용량', t: p.unit || '—' },
		{ h: '태그', t: p.chips.join(' · ') || '—' },
		{ h: '사진', t: `${p.image_urls.length}장` }
	];
}
/** 바뀐 줄 표시 — 수정본 쪽만(지금 샵과 같은 자리 줄이 다르면) */
const marked = (arr: SecItem[], old?: SecItem[]) => arr.map((it, n) => ({ ...it, changed: !!old && (!old[n] || old[n].h !== it.h || old[n].t !== it.t) }));

/** 심사 화면 공통 — 머리 · 검수 정보 줄 · 사진 · 칸 머리. ops = 지금 달린 의견 섹션(화면 상태) */
function reviewBase(d: AdminProductDetail, p: SellerProductPayload, opSecs: SecNo[], at: string | null) {
	const r = d.row;
	const photos = p.image_urls.length
		? p.image_urls.map((url, n) => ({ img: url, tile: p.tile ?? 'slate', icon: p.icon, main: n === 0, label: `사진 ${n + 1}` }))
		: [{ img: null, tile: p.tile ?? 'slate', icon: p.icon, main: true, label: '사진 1' }];
	return {
		id: r.id,
		name: p.name,
		code: r.code,
		tile: p.tile ?? 'slate',
		icon: p.icon,
		thumb: thumbOf({ thumb_url: r.thumb_url, image_urls: p.image_urls, tile: p.tile, icon: p.icon }),
		cat: myrCategoryName(p.category) || '—',
		unit: p.unit,
		priceText: won(p.price),
		creator: `${r.seller.name} ${r.seller.handle}`,
		cr: { name: r.seller.name, handle: r.seller.handle, initial: r.seller.name.slice(0, 1), bg: '#FFB088' },
		/** 연락처는 열람 기록(sensitive_access_log)을 붙일 때 보여 준다 — 지금은 숨김 */
		phone: null,
		at: kstStamp(at),
		tags: [myrCategoryName(p.category), ...p.unit.split(' / ')].filter(Boolean),
		photos,
		photoNote: `사진 ${photos.length}장 · 첫 번째가 대표 사진이에요 · 샵에서는 옆으로 넘겨서 봐요`,
		noteTitle: `${r.seller.name}의 레시피 노트`,
		box: (k: SecNo) => {
			const on = opSecs.includes(k);
			return { k, tag: k === 1 ? '01 기본 정보 · 구매 패널' : secLabel(k), on, opLabel: on ? '의견 고치기' : '의견 달기' };
		}
	};
}

/** 신규 심사 — 샵 상세에 보이는 모양 그대로(구매 패널 → 레시피 노트 → 01~05). 신규 심사 줄(kind new)이 아니면 null */
export function reviewView(d: AdminProductDetail, opSecs: SecNo[] = []) {
	if (d.row.console.kind !== 'new') return null;
	const b = reviewBase(d, d.product, opSecs, d.row.submitted_at);
	const items = sectionItems(d.product);
	return {
		...b,
		shopName: `${b.cr.name}의 샵`,
		basic: b.box(1),
		secs: ([2, 3, 4, 5, 6, 7] as const).map((k) => ({ ...b.box(k), kind: kindOf(k, items[k].length > 0), head: shopHead(k), ing: k === 4, items: marked(items[k]) }))
	};
}

/** 수정 심사 — 바뀐 섹션만 [지금 샵 / 수정본]을 위아래로 · 바뀐 줄 표시 · 안 바뀐 섹션은 한 줄. 수정 심사 줄(kind rev)이 아니면 null */
export function revisionView(d: AdminProductDetail, opSecs: SecNo[] = []) {
	if (d.row.console.kind !== 'rev' || !d.revision) return null;
	const cur = d.product;
	const next = d.revision.fields;
	const b = reviewBase(d, cur, opSecs, d.revision.submittedAt);
	const changed = changedPayloadSections(next, cur);
	const itemsCur = sectionItems(cur);
	const itemsNext = sectionItems(next);
	const side = (k: SecNo, p: SellerProductPayload, arr: ReturnType<typeof marked>, on: boolean, old?: SellerProductPayload) => ({
		label: on ? '수정본' : '지금 샵',
		on,
		basic: k === 1,
		kind: k === 1 ? ('rows' as SecKind) : kindOf(k, arr.length > 0),
		head: k === 1 ? '그 밖의 기본 정보' : shopHead(k),
		ing: k === 4,
		items: arr,
		bName: { t: p.name, changed: !!old && old.name !== p.name },
		bIntro: null as { t: string; changed: boolean } | null,
		bPrice: { t: won(p.price), changed: !!old && old.price !== p.price }
	});
	const ks: SecNo[] = [1, 2, 3, 4, 5, 6, 7];
	const changedN = ks.filter((k) => changed[PRODUCT_SECTION_BY_STEP[k]]).length;
	return {
		...b,
		revSum: `바뀐 섹션 ${changedN}개 · 그대로 ${7 - changedN}개`,
		history: d.revisions.map((h) => `${kstStamp(h.reviewed_at ?? h.submitted_at)} ${h.status === 'rejected' ? `반려${h.reject_reason ? ` · ${h.reject_reason}` : ''}` : h.status === 'approved' ? '반영 승인' : h.status === 'canceled' ? '취소' : h.status}`),
		secs: ks.map((k) => {
			if (!changed[PRODUCT_SECTION_BY_STEP[k]]) return { k, same: true as const, label: secLabel(k) };
			const a = k === 1 ? basicRows(cur) : itemsCur[k as Exclude<SecNo, 0 | 1>];
			const z = k === 1 ? basicRows(next) : itemsNext[k as Exclude<SecNo, 0 | 1>];
			return { ...b.box(k), same: false as const, sides: [side(k, cur, marked(a), false), side(k, next, marked(z, a), true, cur)] };
		})
	};
}
