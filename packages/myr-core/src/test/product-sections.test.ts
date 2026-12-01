import { describe, expect, it } from 'vitest';
import { PRODUCT_SECTION_BY_STEP, changedPayloadSections } from '../product-sections';
import type { SellerProductPayload } from '../seller-products';

const base: SellerProductPayload = {
	name: '포도 젤리', price: 32000, unit: '14포', category: 'inner', tile: null, icon: 'jelly', image_urls: [], chips: ['비건'],
	note: '하루 한 포', story_title: '', story: '', ingredient_rows: [{ name: '글루타치온', why: '', amount: '250mg' }], howto_steps: [], faq: [],
	form: '젤리', pack: '파우치', shelf_life: '', storage_method: ''
};
const none = { basics: false, note: false, story: false, ingredients: false, howto: false, info: false, faq: false };

describe('바뀐 섹션(크리에이터 콘솔 "변경됨" · 운영 콘솔 수정 심사가 같이 쓴다)', () => {
	it('같으면 전부 false', () => expect(changedPayloadSections(base, base)).toEqual(none));
	it('가격 → 기본 정보 · 레시피 노트 → note', () => {
		expect(changedPayloadSections({ ...base, price: 30000 }, base)).toEqual({ ...none, basics: true });
		expect(changedPayloadSections({ ...base, note: '식후 한 포' }, base)).toEqual({ ...none, note: true });
	});
	it('빈 태그 · 이름 없는 성분 · 빈 FAQ 는 바뀐 걸로 치지 않는다', () => {
		expect(changedPayloadSections({ ...base, chips: ['비건', ''], ingredient_rows: [...base.ingredient_rows, { name: '', why: '', amount: '' }], faq: [{ q: '', a: '' }] }, base)).toEqual(none);
	});
	it('제품 정보 · FAQ · 섭취법', () => {
		expect(changedPayloadSections({ ...base, pack: '스틱', faq: [{ q: '언제?', a: '식후' }], howto_steps: [{ t: '물과 함께', d: '' }] }, base)).toEqual({ ...none, info: true, faq: true, howto: true });
	});
	it('단계 번호 → 섹션', () => expect([1, 2, 3, 4, 5, 6, 7].map((n) => PRODUCT_SECTION_BY_STEP[n])).toEqual(['basics', 'note', 'story', 'ingredients', 'howto', 'info', 'faq']));
});
