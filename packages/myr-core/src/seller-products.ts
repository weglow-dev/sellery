/**
 * 크리에이터 "내 제품" 행(순수) — 0071 `myr_app_seller_products` 응답 모양과 방어적 파서. DB·환경 없음 · src/test/seller-products.test.ts.
 * 콘솔(apps/myr-influencer)이 화면 모양으로 바꾸고(lib/product-row.ts), 이후 운영 콘솔(크리에이터 상세)도 같은 행을 쓴다.
 */

/** 0071 상태 — draft 임시저장 · pending 심사 중 · listed 판매 중 · paused 일시중지 · rejected 반려 · ended 판매 종료 */
export const SELLER_PRODUCT_STATUSES = ['draft', 'pending', 'listed', 'paused', 'rejected', 'ended'] as const;
export type SellerProductStatus = (typeof SELLER_PRODUCT_STATUSES)[number];
export const isSellerProductStatus = (v: unknown): v is SellerProductStatus => SELLER_PRODUCT_STATUSES.includes(v as SellerProductStatus);

/** 반려 의견(0074 · 섹션별) — step 1~7 = 에디터 단계 · null = 상품 전체 */
export type RejectItem = { step: number | null; msg: string };

/** 콘솔 상품 화면 값(0116 myr_seller_product_console — 상태 · 수정본 상태로 서버가 한 곳에서 정한다 · 화면은 글자만 고른다)
 *  tabs 내 제품 탭(판매 중 · 심사 중 · 임시저장 · 종료 — 수정 심사 중인 판매 상품은 둘) · homeLive · homePending 홈 개수 ·
 *  actions 메뉴(continue 이어서 작성 · revise 내용 수정 · review 심사 결과 · groupbuy 공구 링크 · delete 삭제) · opensReview 누르면 바로 심사 결과 ·
 *  editMode 수정 화면(new 새로 · fix_new 반려 고치기 · edit 수정 심사 · fix_rev 수정 반려 고치기 · null 열 수 없음) ·
 *  soldOutLive 판매 중인데 품절 — 품절 칩(0129 myr_product_sold_out_live · 운영 콘솔과 같은 함수) */
export type ProductConsoleTab = 'live' | 'review' | 'draft' | 'ended';
export type ProductConsoleAction = 'continue' | 'revise' | 'review' | 'groupbuy' | 'delete';
export type ProductEditMode = 'new' | 'fix_new' | 'edit' | 'fix_rev';
export type SellerProductConsole = { tabs: ProductConsoleTab[]; homeLive: boolean; homePending: boolean; actions: ProductConsoleAction[]; opensReview: boolean; editMode: ProductEditMode | null; soldOutLive: boolean };
const CONSOLE_TABS: readonly string[] = ['live', 'review', 'draft', 'ended'];
const CONSOLE_ACTIONS: readonly string[] = ['continue', 'revise', 'review', 'groupbuy', 'delete'];
const EDIT_MODES: readonly string[] = ['new', 'fix_new', 'edit', 'fix_rev'];
export function parseProductConsole(v: unknown): SellerProductConsole {
	const o = v && typeof v === 'object' && !Array.isArray(v) ? (v as Record<string, unknown>) : {};
	const list = (x: unknown, ok: readonly string[]) => (Array.isArray(x) ? x.filter((y): y is string => typeof y === 'string' && ok.includes(y)) : []);
	return {
		tabs: list(o.tabs, CONSOLE_TABS) as ProductConsoleTab[],
		homeLive: o.home_live === true,
		homePending: o.home_pending === true,
		actions: list(o.actions, CONSOLE_ACTIONS) as ProductConsoleAction[],
		opensReview: o.opens_review === true,
		editMode: typeof o.edit_mode === 'string' && EDIT_MODES.includes(o.edit_mode) ? (o.edit_mode as ProductEditMode) : null,
		soldOutLive: o.sold_out_live === true
	};
}

export type SellerProductRow = {
	id: string;
	code: string;
	name: string;
	status: SellerProductStatus;
	rejectReason: string | null;
	/** 상품 반려(status rejected)의 섹션별 의견 — 비면 rejectReason 하나 */
	rejectItems: RejectItem[];
	category: string;
	price: number;
	optionCount: number;
	stock: number;
	soldQty: number;
	/** 남은 재고 = 입고 − 판매(0 아래면 0) — 읽기 전용 */
	stockLeft: number;
	/** 품절(남은 재고 0) · 직접 수정할 수 있는 상태(임시저장 · 반려) · 심사를 통과한 상태(판매 중 · 일시중지 — 수정 심사 · 재고 표시) — 서버 값 그대로(0099).
	 *  콘솔이 상태 묶음 · 재고 비교를 다시 쓰지 않는다. 옛 응답이면 false */
	soldOut: boolean;
	editable: boolean;
	approved: boolean;
	/** 타일 배경(CSS gradient) · 제형 아이콘 id · 제품 사진 — 샵과 같은 비주얼 */
	tile: string | null;
	icon: string;
	thumbUrl: string | null;
	submittedAt: string | null;
	reviewedAt: string | null;
	/** 심사 N일차(심사 중일 때만 · 제출한 날 1일차 — 0129 myr_review_day) · 그 밖은 null */
	reviewDay: number | null;
	createdAt: string;
	updatedAt: string;
	/** 판매 중 상품의 수정 심사(0074) — 가장 최근 수정본이 심사 중 · 반려일 때만(반영 · 취소면 null) */
	revision: SellerProductRevisionState | null;
	/** 콘솔 탭 · 홈 개수 · 메뉴 · 수정 화면(서버 0116) */
	console: SellerProductConsole;
};

/** 수정본 상태(0074) — 목록 · 에디터가 보는 것은 심사 중 · 반려 둘뿐 */
export type SellerRevisionStatus = 'pending' | 'rejected';
export type SellerProductRevisionState = { status: SellerRevisionStatus; rejectReason: string | null; rejectItems: RejectItem[]; submittedAt: string | null; reviewedAt: string | null; reviewDay: number | null };

const str = (v: unknown, d = ''): string => (typeof v === 'string' ? v : d);
const strOrNull = (v: unknown): string | null => (typeof v === 'string' && v ? v : null);
/** 서버 날 수(심사 N일차) — 1 이상 정수만 · 없으면 null */
const dayOrNull = (v: unknown): number | null => (typeof v === 'number' && Number.isInteger(v) && v >= 1 ? v : null);
const int = (v: unknown): number => (typeof v === 'number' && Number.isFinite(v) ? Math.max(0, Math.round(v)) : 0);

/** 반려 의견 — 모양이 어긋난 줄 · 빈 의견은 버리고, 1~7 밖 단계는 전체(null) */
export function parseRejectItems(v: unknown): RejectItem[] {
	if (!Array.isArray(v)) return [];
	const out: RejectItem[] = [];
	for (const x of v as Record<string, unknown>[]) {
		if (!x || typeof x !== 'object' || typeof x.msg !== 'string' || !x.msg.trim()) continue;
		const step = typeof x.step === 'number' && Number.isInteger(x.step) && x.step >= 1 && x.step <= 7 ? x.step : null;
		out.push({ step, msg: x.msg.trim() });
	}
	return out;
}

/** 화면에 보일 반려 의견 — 섹션 의견이 없으면 사유 한 줄을 전체 의견(step null)으로.
 *  크리에이터 콘솔 "심사 결과" · 반려 고치기와 운영 콘솔 상품 관리 "보낸 의견"이 같이 쓴다(2026-12-01 크리에이터 콘솔 product-review.ts 에서 옮김) */
export function rejectItemsOf(items: RejectItem[], reason: string | null): RejectItem[] {
	if (items.length) return items;
	return reason?.trim() ? [{ step: null, msg: reason.trim() }] : [];
}

function parseRevisionState(v: unknown): SellerProductRevisionState | null {
	const r = v as Record<string, unknown> | null;
	if (!r || typeof r !== 'object' || (r.status !== 'pending' && r.status !== 'rejected')) return null;
	return { status: r.status, rejectReason: strOrNull(r.reject_reason), rejectItems: parseRejectItems(r.reject_items), submittedAt: strOrNull(r.submitted_at), reviewedAt: strOrNull(r.reviewed_at), reviewDay: dayOrNull(r.review_day) };
}

/** RPC 응답(jsonb 배열) → 행. 모양이 어긋난 행(id · 상태 없음)은 버린다 */
export function parseSellerProductRows(data: unknown): SellerProductRow[] {
	if (!Array.isArray(data)) return [];
	const out: SellerProductRow[] = [];
	for (const r of data as Record<string, unknown>[]) {
		if (!r || typeof r !== 'object' || typeof r.id !== 'string' || !isSellerProductStatus(r.status)) continue;
		out.push({
			id: r.id,
			code: str(r.code),
			name: str(r.name),
			status: r.status,
			rejectReason: strOrNull(r.reject_reason),
			rejectItems: parseRejectItems(r.reject_items),
			category: str(r.category),
			price: int(r.price),
			optionCount: int(r.option_count),
			stock: int(r.stock),
			soldQty: int(r.sold_qty),
			stockLeft: int(r.stock_left),
			soldOut: r.sold_out === true,
			editable: r.editable === true,
			approved: r.approved === true,
			tile: strOrNull(r.tile),
			icon: str(r.icon, 'pill') || 'pill',
			thumbUrl: strOrNull(r.thumb_url),
			submittedAt: strOrNull(r.submitted_at),
			reviewedAt: strOrNull(r.reviewed_at),
			reviewDay: dayOrNull(r.review_day),
			createdAt: str(r.created_at),
			updatedAt: str(r.updated_at),
			revision: parseRevisionState(r.revision),
			console: parseProductConsole(r.console)
		});
	}
	return out;
}

/* ---------------- 상품 등록 저장(0073 · 4-1) ---------------- */

/** 저장 요청 본문 — 0073 myr_app_seller_save_product p_payload 와 같은 키 */
export type SellerProductPayload = {
	name: string;
	price: number;
	unit: string;
	category: string | null;
	tile: string | null;
	icon: string;
	image_urls: string[];
	chips: string[];
	note: string;
	story_title: string;
	story: string;
	ingredient_rows: { name: string; why: string; amount: string }[];
	howto_steps: { t: string; d: string }[];
	faq: { q: string; a: string }[];
	form: string;
	pack: string;
	shelf_life: string;
	storage_method: string;
};

/** 에디터로 다시 여는 상품 1건(0073 myr_app_seller_product) */
export type SellerProductDetail = SellerProductPayload & {
	id: string;
	code: string;
	status: SellerProductStatus;
	/** 직접 수정할 수 있는 상태 · 심사를 통과한 상태(수정 심사로 고친다) — 서버 값 그대로(0099 myr_product_status_editable · approved) */
	editable: boolean;
	approved: boolean;
	rejectReason: string | null;
	/** 상품 반려 의견(0074) · 검수 시각 — "심사 결과" 화면 · 반려 고치기 */
	rejectItems: RejectItem[];
	reviewedAt: string | null;
};

const arrOf = <T>(v: unknown, f: (x: Record<string, unknown>) => T): T[] => (Array.isArray(v) ? v.filter((x) => x && typeof x === 'object').map((x) => f(x as Record<string, unknown>)) : []);
const strs = (v: unknown): string[] => (Array.isArray(v) ? v.filter((x): x is string => typeof x === 'string') : []);

/** 저장 본문 모양(상품 1건 · 수정본 fields 공통) */
function parsePayload(r: Record<string, unknown>): SellerProductPayload {
	return {
		name: str(r.name),
		price: int(r.price),
		unit: str(r.unit),
		category: strOrNull(r.category),
		tile: strOrNull(r.tile),
		icon: str(r.icon, 'pill') || 'pill',
		image_urls: strs(r.image_urls),
		chips: strs(r.chips),
		note: str(r.note),
		story_title: str(r.story_title),
		story: str(r.story),
		ingredient_rows: arrOf(r.ingredient_rows, (x) => ({ name: str(x.name), why: str(x.why), amount: str(x.amount) })),
		howto_steps: arrOf(r.howto_steps, (x) => ({ t: str(x.t), d: str(x.d) })),
		faq: arrOf(r.faq, (x) => ({ q: str(x.q), a: str(x.a) })),
		form: str(r.form),
		pack: str(r.pack),
		shelf_life: str(r.shelf_life),
		storage_method: str(r.storage_method)
	};
}

export function parseSellerProductDetail(v: unknown): SellerProductDetail | null {
	const r = v as Record<string, unknown> | null;
	if (!r || typeof r !== 'object' || typeof r.id !== 'string' || !isSellerProductStatus(r.status)) return null;
	return { id: r.id, code: str(r.code), status: r.status, editable: r.editable === true, approved: r.approved === true, rejectReason: strOrNull(r.reject_reason), rejectItems: parseRejectItems(r.reject_items), reviewedAt: strOrNull(r.reviewed_at), ...parsePayload(r) };
}

/* ---------------- 판매 중 상품 수정 심사(0074 · 4-2) ---------------- */

/** 에디터가 이어서 고칠 열린 수정본(0074 myr_app_seller_product 의 revision) — 심사 중이면 에디터를 열지 않고, 반려면 이 내용으로 연다 */
export type SellerProductRevision = {
	id: string;
	status: SellerRevisionStatus;
	rejectReason: string | null;
	rejectItems: RejectItem[];
	submittedAt: string | null;
	reviewedAt: string | null;
	fields: SellerProductPayload;
};

export function parseSellerProductRevision(v: unknown): SellerProductRevision | null {
	const r = v as Record<string, unknown> | null;
	if (!r || typeof r !== 'object' || typeof r.id !== 'string' || (r.status !== 'pending' && r.status !== 'rejected')) return null;
	const f = r.fields;
	if (!f || typeof f !== 'object') return null;
	return {
		id: r.id,
		status: r.status,
		rejectReason: strOrNull(r.reject_reason),
		rejectItems: parseRejectItems(r.reject_items),
		submittedAt: strOrNull(r.submitted_at),
		reviewedAt: strOrNull(r.reviewed_at),
		fields: parsePayload(f as Record<string, unknown>)
	};
}

/** 수정 심사 요청 거절 코드(0074) */
export type SubmitRevisionCode = 'NOT_FOUND' | 'NOT_REVISABLE' | 'REVISION_PENDING' | 'NO_CHANGE' | 'INVALID_INPUT' | 'BAD_IMAGE' | 'DB_ERROR';

/** 저장 · 상태 바꾸기 거절 코드(0073) */
export type SaveProductCode = 'NOT_FOUND' | 'NOT_EDITABLE' | 'INVALID_INPUT' | 'BAD_IMAGE' | 'DB_ERROR';
/** 크리에이터 상태 바꾸기 — 임시저장 삭제만. 판매 상태(일시중지 · 다시 판매 · 판매 종료)는 운영만(0082 · 0083 · §9-6 · 재고 0 이면 샵이 품절로 보여 준다) */
export type SetStatusAction = 'delete';
export const SET_STATUS_ACTIONS: readonly SetStatusAction[] = ['delete'];
export const isSetStatusAction = (v: unknown): v is SetStatusAction => SET_STATUS_ACTIONS.includes(v as SetStatusAction);
