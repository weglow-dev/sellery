/**
 * 운영 콘솔 상품 검수 쓰기(0130) — 요청 본문 읽기 · 입력 형식 확인 · 거절 문구. `$env` · `$app` 을 import 하지 않는 순수 모듈(`src/test/product-actions.test.ts`).
 * 판정(어느 상태에서 어떤 버튼이 되나 · 재고 한도 · 이벗 코드 형식 · 원장)은 서버 RPC(`myr_app_admin_review_product` · `myr_app_admin_set_stock`)가 한다.
 * 여기서 보는 것은 입력 형식뿐이다 — 숫자인지 · 필수 칸(백엔드 원칙 1 예외). 재고 한도 숫자는 거절 응답의 `max` 로 받는다.
 */
import { won } from './format';

export type ProductDecision = 'approve' | 'reject' | 'pause' | 'resume' | 'end';
export type RevisionDecision = 'approve' | 'reject';
/** 섹션 의견(0074 reject_items) — step 1~7 · null = 전체 */
export type ReviewItem = { step: number | null; msg: string };

export type ReviewInput = { decision: ProductDecision; stock: number | null; ebut: string | null; mfg: number | null; items: ReviewItem[] };
type Parsed<T> = { ok: true; value: T } | { ok: false; message: string };

const PRODUCT_DECISIONS: readonly ProductDecision[] = ['approve', 'reject', 'pause', 'resume', 'end'];
const REVISION_DECISIONS: readonly RevisionDecision[] = ['approve', 'reject'];

/** "1,200" · " 300 " · "₩400,000" → 숫자 · 비면 null · 숫자가 아니면 NaN */
export function digitsOf(input: unknown): number | null {
	if (typeof input === 'number') return Number.isInteger(input) ? input : NaN;
	const t = String(input ?? '').replace(/[,\s₩]/g, '');
	if (!t) return null;
	return /^\d+$/.test(t) ? Number(t) : NaN;
}

function itemsOf(v: unknown): ReviewItem[] {
	if (!Array.isArray(v)) return [];
	return v
		.map((x) => (x && typeof x === 'object' ? (x as Record<string, unknown>) : null))
		.filter((x): x is Record<string, unknown> => !!x && typeof x.msg === 'string')
		.map((x) => ({ step: typeof x.step === 'number' && x.step >= 1 && x.step <= 7 ? x.step : null, msg: String(x.msg) }));
}

/** POST /api/products/[id]/review 본문 */
export function parseReviewInput(body: unknown): Parsed<ReviewInput> {
	const b = body && typeof body === 'object' ? (body as Record<string, unknown>) : {};
	const decision = b.decision as ProductDecision;
	if (!PRODUCT_DECISIONS.includes(decision)) return { ok: false, message: '알 수 없는 처리예요' };
	const stock = digitsOf(b.stock);
	if (Number.isNaN(stock)) return { ok: false, message: '재고는 0 이상의 숫자로 적어 주세요' };
	const mfg = digitsOf(b.mfg);
	if (Number.isNaN(mfg)) return { ok: false, message: '제조금액은 숫자로 적어 주세요' };
	// 이벗 상품코드는 그대로 넘긴다 — 정리(공백 빼기)와 형식은 서버(myr_ebut_code_clean · myr_ebut_code_ok)
	const ebut = typeof b.ebut === 'string' && b.ebut !== '' ? b.ebut : null;
	return { ok: true, value: { decision, stock, ebut, mfg, items: itemsOf(b.items) } };
}

/** POST /api/products/[id]/revision 본문 */
export function parseRevisionInput(body: unknown): Parsed<{ decision: RevisionDecision; items: ReviewItem[] }> {
	const b = body && typeof body === 'object' ? (body as Record<string, unknown>) : {};
	const decision = b.decision as RevisionDecision;
	if (!REVISION_DECISIONS.includes(decision)) return { ok: false, message: '알 수 없는 처리예요' };
	return { ok: true, value: { decision, items: itemsOf(b.items) } };
}

/** POST /api/products/[id]/stock 본문 */
export function parseStockInput(body: unknown): Parsed<{ stock: number }> {
	const b = body && typeof body === 'object' ? (body as Record<string, unknown>) : {};
	const stock = digitsOf(b.stock);
	if (stock === null) return { ok: false, message: '재고를 적어 주세요' };
	if (Number.isNaN(stock)) return { ok: false, message: '재고는 0 이상의 숫자로 적어 주세요' };
	return { ok: true, value: { stock } };
}

/** POST /api/products/[id]/ebut 본문 — 빈 값은 지우기 · 정리 · 형식은 서버(myr_ebut_code_clean · myr_ebut_code_ok) */
export function parseEbutInput(body: unknown): Parsed<{ code: string }> {
	const b = body && typeof body === 'object' ? (body as Record<string, unknown>) : {};
	if (b.code !== undefined && b.code !== null && typeof b.code !== 'string') return { ok: false, message: '이벗 상품코드를 확인해 주세요' };
	return { ok: true, value: { code: typeof b.code === 'string' ? b.code : '' } };
}

/** 승인 창 입력 형식 — 필수 칸(이벗 코드를 비우면 처음 재고) · 숫자인지. 문제가 없으면 null */
export function approveFormError(f: { stock: string; mfg: string; ebut: string }): string | null {
	const ebutBlank = !/\S/.test(f.ebut);
	const stock = digitsOf(f.stock);
	if (ebutBlank && stock === null) return '처음 재고를 적거나 이벗 상품코드를 넣어 주세요';
	if (ebutBlank && Number.isNaN(stock)) return '재고는 0 이상의 숫자로 적어 주세요';
	const mfg = digitsOf(f.mfg);
	if (mfg === null) return '제조금액을 적어 주세요';
	if (Number.isNaN(mfg)) return '제조금액은 숫자로 적어 주세요';
	return null;
}

/** 제조금액 범위 거절 문구 — 한도는 거절 응답 값(BAD_AMOUNT 의 min · max · 0147 myr_mfg_amount_ok). 상품 승인 · 원장 입력 · 정정이 같이 쓴다 */
export const amountRangeMessage = (min?: number, max?: number) => (min != null && max != null ? `제조금액은 ${won(min)} 이상 ${won(max)} 이하로 적어 주세요` : '제조금액을 확인해 주세요');

/** 서버 거절 코드 → 운영자에게 보일 문구(max · min 은 거절 응답의 한도) */
export function reviewMessage(code: string | undefined, max?: number, min?: number): string {
	switch (code) {
		case 'WRONG_STATUS':
			return '상품 상태가 바뀌었어요 · 화면을 새로 고쳐 주세요';
		case 'NOT_FOUND':
			return '상품 또는 심사 중인 수정본을 찾을 수 없어요 · 목록에서 다시 열어 주세요';
		case 'REASON_REQUIRED':
			return '의견을 1개 이상 적어 주세요';
		case 'STOCK_REQUIRED':
			return '처음 재고를 적거나 이벗 상품코드를 넣어 주세요';
		case 'BAD_STOCK':
			return max != null ? `재고는 0~${max.toLocaleString('ko-KR')}개로 적어 주세요` : '재고를 확인해 주세요';
		case 'BAD_EBUT_CODE':
			return '이벗 상품코드는 영문 · 숫자 · - · _ 로 40자까지 적어 주세요';
		case 'EBUT_CODE_NOT_FOUND':
			return '이벗에 없는 상품코드예요 · 코드를 확인해 주세요';
		case 'MFG_REQUIRED':
			return '제조금액을 적어 주세요';
		case 'BAD_AMOUNT':
			return amountRangeMessage(min, max);
		case 'STOCK_LOCKED':
			return '이벗 상품코드가 등록된 상품은 재고를 이벗에서 가져와요';
		case 'NO_CHANGE':
			return '바뀐 내용이 없어요';
		case 'BAD_DECISION':
			return '알 수 없는 처리예요';
		case 'UNAUTHORIZED':
		case 'NOT_OPERATOR':
			return '운영자 로그인이 필요해요 · 다시 로그인해 주세요';
		case 'NO_SERVICE_KEY':
			return '콘솔 서버 설정이 아직 끝나지 않았어요';
		default:
			return '처리하지 못했어요 · 잠시 후 다시 시도해 주세요';
	}
}

/** 이벗 상품코드를 넣은 순간의 확인 결과(0139 · 서버가 이벗에 물어본 결과) — off(키 없음)는 안내 없음 · missing 은 거절(EBUT_CODE_NOT_FOUND) */
export type EbutCheck = { state: 'off' } | { state: 'found'; qty: number } | { state: 'missing' } | { state: 'slow' };
export function ebutCheckNote(c: EbutCheck | null | undefined): string | null {
	if (!c) return null;
	if (c.state === 'found') return `이벗 재고 ${c.qty.toLocaleString('ko-KR')}개를 가져왔어요`;
	if (c.state === 'slow') return '이벗 응답이 늦어지고 있어요 · 5분마다 다시 가져와요';
	return null;
}

/** 처리 성공 문구 — 서버 응답 값(남은 재고 · 원장 보증금 · 이벗 코드 확인)을 글자로만 */
export function reviewDoneMessage(
	decision: ProductDecision,
	r: { stock_left?: number | null; ebut_goods_code?: string | null; ledger?: { deposit_amount?: number } | null; ebut_check?: EbutCheck | null },
	won: (n: number) => string
): string {
	switch (decision) {
		case 'approve': {
			const stock = r.ebut_goods_code ? (ebutCheckNote(r.ebut_check) ?? '재고는 이벗에서 가져와요') : `재고 ${(r.stock_left ?? 0).toLocaleString('ko-KR')}개`;
			const ledger = r.ledger ? ` · 제조금액 원장 1차를 만들었어요(보증금 ${won(r.ledger.deposit_amount ?? 0)})` : '';
			return `승인했어요 · 샵에 올라갔어요 · ${stock}${ledger}`;
		}
		case 'reject':
			return '반려했어요 · 의견을 크리에이터에게 보냈어요';
		case 'pause':
			return '일시중지했어요 · 샵에서 내려갔어요';
		case 'resume':
			return '다시 판매를 시작했어요';
		case 'end':
			return '판매를 종료했어요 · 샵에서 내려갔어요';
	}
}

/** 화면 의견(섹션 번호 0~7 · 0 = 전체) → 서버 의견 */
export const toReviewItems = (ops: { sec: number; text: string }[]): ReviewItem[] =>
	ops.filter((o) => /\S/.test(o.text)).map((o) => ({ step: o.sec >= 1 && o.sec <= 7 ? o.sec : null, msg: o.text }));

/** fetch 응답 → { ok, msg, data } — 거절이면 문구를 붙인다 */
export async function readActionResponse<T extends Record<string, unknown>>(res: Response): Promise<{ ok: true; data: T } | { ok: false; msg: string }> {
	const data = (await res.json().catch(() => null)) as (T & { ok?: boolean; code?: string; message?: string; max?: number; min?: number }) | null;
	if (res.ok && data?.ok) return { ok: true, data };
	return { ok: false, msg: data?.message ?? reviewMessage(data?.code, data?.max, data?.min) };
}
