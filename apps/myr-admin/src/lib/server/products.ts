/**
 * 운영 콘솔 상품 — 읽기(0129 목록 · 상세 · 홈/메뉴 숫자 · 0132 처리 이력) · 쓰기(0130 승인 · 반려 · 일시중지 · 다시 판매 · 판매 종료 · 수정본 · 재고 · 이벗 코드).
 * 쓰기는 모두 세션 운영자 user id 를 넘긴다 — 서버가 처리 기록(0132 myr_admin_actions)에 남긴다.
 * service role 로 부른다 — **부르기 전에 호출자가 requireOperator · apiOperator 로 운영자를 확인한다**(RPC 는 service_role 만).
 * 응답 판정 값은 그대로 넘기고, 화면 모양은 `$lib/product-view`, 요청 · 거절 문구는 `$lib/product-actions`(둘 다 순수)가 만든다.
 */
import './env';
import { admin } from '@sellery/myr-core/server/admin';
import { parseRejectItems, parseSellerProductDetail, parseSellerProductRevision } from '@sellery/myr-core/seller-products';
import type { ReviewInput, ReviewItem, RevisionDecision } from '$lib/product-actions';
import type { AdminLedger, AdminProductDetail, AdminProductList, AdminProductLog, AdminProductRow, ProductTab } from '$lib/product-view';

export type ProductCounts = { newReview: number; revReview: number; live: number };

export async function listProducts(tab: ProductTab): Promise<AdminProductList> {
	const { data, error } = await admin().rpc('myr_app_admin_products', { p_tab: tab });
	if (error) throw new Error(`admin products failed: ${error.message}`);
	const r = data as { ok: boolean; code?: string; tabs: AdminProductList['tabs']; rows: AdminProductRow[] };
	if (!r?.ok) throw new Error(`admin products rejected: ${r?.code}`);
	return { ok: true, tabs: r.tabs, rows: r.rows ?? [] };
}

/** 없는 · 삭제된 상품이면 null */
export async function getProduct(id: string): Promise<AdminProductDetail | null> {
	if (!isId(id)) return null;
	const { data, error } = await admin().rpc('myr_app_admin_product', { p_id: id });
	if (error) throw new Error(`admin product failed: ${error.message}`);
	const r = data as { ok: boolean; row?: AdminProductRow; product?: unknown; revision?: unknown; revisions?: AdminProductDetail['revisions']; ledger?: AdminLedger | null; log?: AdminProductLog[] };
	if (!r?.ok || !r.row) return null;
	const product = parseSellerProductDetail(r.product);
	if (!product) return null;
	const rev = r.revision ? parseSellerProductRevision(r.revision) : null;
	return { row: { ...r.row, reject_items: parseRejectItems(r.row.reject_items) }, product, revision: rev ? { id: rev.id, submittedAt: rev.submittedAt, fields: rev.fields } : null, revisions: r.revisions ?? [], ledger: r.ledger ?? null, log: r.log ?? [] };
}

/* ---------------- 쓰기(0130) — 거절은 서버 응답 그대로({ ok:false, code, max?, min? }) ---------------- */

export type ActionResult = { ok: boolean; code?: string; max?: number; min?: number; [k: string]: unknown };

const isId = (id: unknown) => typeof id === 'string' && /^[0-9a-f-]{36}$/i.test(id);

async function call(fn: string, args: Record<string, unknown>): Promise<ActionResult> {
	if (!isId(args.p_product_id)) return { ok: false, code: 'NOT_FOUND' };
	const { data, error } = await admin().rpc(fn, args);
	if (error) throw new Error(`${fn} failed: ${error.message}`);
	return data as ActionResult;
}

/** 신규 심사 승인 · 반려 · 일시중지 · 다시 판매 · 판매 종료 — reviewerId = 세션 운영자(auth user id · 요청 본문에서 받지 않는다) */
export const reviewProduct = (id: string, input: ReviewInput, reviewerId: string) =>
	call('myr_app_admin_review_product', {
		p_product_id: id,
		p_decision: input.decision,
		p_reviewer: reviewerId,
		p_items: input.items,
		p_stock: input.stock,
		p_ebut_code: input.ebut,
		p_mfg_amount: input.mfg
	});

/** 수정 심사 반영 승인 · 반려(0074 · 0120 그대로) */
export const reviewRevision = (id: string, decision: RevisionDecision, items: ReviewItem[], reviewerId: string) =>
	call('myr_app_admin_review_revision', { p_product_id: id, p_decision: decision, p_reviewer: reviewerId, p_items: items });

/** 재고 수정 — 남은 재고를 stock 으로 · adminId = 세션 운영자(처리 기록) */
export const setStock = (id: string, stock: number, adminId: string) => call('myr_app_admin_set_stock', { p_product_id: id, p_stock: stock, p_admin: adminId });

/** 이벗 상품코드 입력 · 수정 · 지우기(빈 값 = 지우기 → 재고 수정 잠금 풀림) · adminId = 세션 운영자(처리 기록) */
export const setEbutCode = (id: string, code: string, adminId: string) => call('myr_app_admin_set_ebut_code', { p_product_id: id, p_code: code, p_admin: adminId });

/** 홈 · 메뉴 숫자 — 실패해도 화면은 살린다(null · 로그만) */
export async function productCounts(): Promise<ProductCounts | null> {
	try {
		const { data, error } = await admin().rpc('myr_app_admin_product_counts', {});
		if (error) throw new Error(error.message);
		const c = data as { new_review: number; rev_review: number; live: number };
		return { newReview: c.new_review, revReview: c.rev_review, live: c.live };
	} catch (e) {
		console.error('[products] counts failed:', e instanceof Error ? e.message : e);
		return null;
	}
}
