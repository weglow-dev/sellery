/**
 * 운영 콘솔 상품 읽기(0129) — 목록 · 상세 · 홈/메뉴 숫자. service role 로 부른다 — **부르기 전에 호출자가 requireOperator 로 운영자를 확인한다**(RPC 는 service_role 만).
 * 응답 판정 값은 그대로 넘기고, 화면 모양은 `$lib/product-view`(순수)가 만든다.
 */
import './env';
import { admin } from '@sellery/myr-core/server/admin';
import { parseRejectItems, parseSellerProductDetail, parseSellerProductRevision } from '@sellery/myr-core/seller-products';
import type { AdminLedger, AdminProductDetail, AdminProductList, AdminProductRow, ProductTab } from '$lib/product-view';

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
	if (!/^[0-9a-f-]{36}$/i.test(id)) return null;
	const { data, error } = await admin().rpc('myr_app_admin_product', { p_id: id });
	if (error) throw new Error(`admin product failed: ${error.message}`);
	const r = data as { ok: boolean; row?: AdminProductRow; product?: unknown; revision?: unknown; revisions?: AdminProductDetail['revisions']; ledger?: AdminLedger | null };
	if (!r?.ok || !r.row) return null;
	const product = parseSellerProductDetail(r.product);
	if (!product) return null;
	const rev = r.revision ? parseSellerProductRevision(r.revision) : null;
	return { row: { ...r.row, reject_items: parseRejectItems(r.row.reject_items) }, product, revision: rev ? { id: rev.id, submittedAt: rev.submittedAt, fields: rev.fields } : null, revisions: r.revisions ?? [], ledger: r.ledger ?? null };
}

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
