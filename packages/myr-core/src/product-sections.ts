/**
 * 상품 상세 섹션 — 크리에이터 콘솔 상품 등록 단계(1~7) · 샵 상세 순서 · 운영 콘솔 심사 칸이 같은 7개 섹션을 쓴다.
 * 수정본이 지금 샵 내용과 어느 섹션이 다른가(changedPayloadSections)는 **이 함수 하나** — 크리에이터 콘솔 "변경됨"(apps/myr-influencer lib/product-edit.ts)과
 * 운영 콘솔 수정 심사 "바뀐 섹션"(apps/myr-admin lib/product-view.ts)이 같이 부른다(docs/myr-admin-plan.md §2). DB·환경 없음 — src/test/product-sections.test.ts.
 */
import type { SellerProductPayload } from './seller-products';

export type ProductSectionKey = 'basics' | 'note' | 'story' | 'ingredients' | 'howto' | 'info' | 'faq';

/** 단계 번호(1~7 · 반려 의견 step) → 섹션 */
export const PRODUCT_SECTION_BY_STEP: Record<number, ProductSectionKey> = { 1: 'basics', 2: 'note', 3: 'story', 4: 'ingredients', 5: 'howto', 6: 'info', 7: 'faq' };

/** 섹션 → 비교할 저장 본문 키(내용량 unit 은 1단계 구매 패널) */
const SECTION_KEYS: Record<ProductSectionKey, (keyof SellerProductPayload)[]> = {
	basics: ['image_urls', 'name', 'price', 'unit', 'category', 'tile', 'icon', 'chips'],
	note: ['note'],
	story: ['story_title', 'story'],
	ingredients: ['ingredient_rows'],
	howto: ['howto_steps'],
	info: ['form', 'pack', 'shelf_life', 'storage_method'],
	faq: ['faq']
};

/** 비교용 — 빈 태그 · 이름 없는 성분 · 제목 없는 섭취 단계 · 질문/답 빈 FAQ 를 뺀다(저장 RPC 0073 이 버리는 것과 같다) */
export function comparablePayload(p: SellerProductPayload): SellerProductPayload {
	return {
		...p,
		chips: p.chips.filter(Boolean),
		ingredient_rows: p.ingredient_rows.filter((r) => r.name),
		howto_steps: p.howto_steps.filter((s) => s.t),
		faq: p.faq.filter((f) => f.q && f.a)
	};
}

/** 두 저장 본문에서 섹션마다 바뀌었나 — 공백 · 빈 줄 · 칸 개수 차이는 바꾼 걸로 치지 않는다(comparablePayload) */
export function changedPayloadSections(next: SellerProductPayload, orig: SellerProductPayload): Record<ProductSectionKey, boolean> {
	const a = comparablePayload(next);
	const b = comparablePayload(orig);
	return Object.fromEntries(
		(Object.keys(SECTION_KEYS) as ProductSectionKey[]).map((k) => [k, SECTION_KEYS[k].some((f) => JSON.stringify(a[f]) !== JSON.stringify(b[f]))])
	) as Record<ProductSectionKey, boolean>;
}
