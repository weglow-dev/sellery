import { describe, expect, it } from 'vitest';
import { approveFormError, digitsOf, ebutCheckNote, parseEbutInput, parseReviewInput, parseRevisionInput, parseStockInput, readActionResponse, reviewDoneMessage, reviewMessage, toReviewItems } from '../lib/product-actions';

const won = (n: number) => `₩${n.toLocaleString('ko-KR')}`;

describe('digitsOf — 입력 형식(숫자)', () => {
	it('쉼표 · 공백 · ₩ 를 빼고 읽는다', () => {
		expect(digitsOf(' 1,200 ')).toBe(1200);
		expect(digitsOf('₩400,000')).toBe(400000);
		expect(digitsOf(0)).toBe(0);
	});
	it('비면 null · 숫자가 아니면 NaN(음수 · 소수 포함)', () => {
		expect(digitsOf('')).toBeNull();
		expect(digitsOf(null)).toBeNull();
		expect(digitsOf('-1')).toBeNaN();
		expect(digitsOf('1.5')).toBeNaN();
		expect(digitsOf(1.5)).toBeNaN();
	});
});

describe('parseReviewInput', () => {
	it('승인 — 재고 · 제조금액은 숫자로, 이벗 코드는 그대로(정리 · 형식은 서버)', () => {
		expect(parseReviewInput({ decision: 'approve', stock: '300', mfg: '400,000', ebut: ' EB-1 ' })).toEqual({
			ok: true,
			value: { decision: 'approve', stock: 300, mfg: 400000, ebut: ' EB-1 ', items: [] }
		});
	});
	it('빈 칸은 null', () => {
		const r = parseReviewInput({ decision: 'pause' });
		expect(r).toEqual({ ok: true, value: { decision: 'pause', stock: null, mfg: null, ebut: null, items: [] } });
	});
	it('모르는 처리 · 숫자가 아닌 재고 · 제조금액은 거절', () => {
		expect(parseReviewInput({ decision: 'delete' }).ok).toBe(false);
		expect(parseReviewInput({ decision: 'approve', stock: '삼백' })).toEqual({ ok: false, message: '재고는 0 이상의 숫자로 적어 주세요' });
		expect(parseReviewInput({ decision: 'approve', stock: '3', mfg: 'abc' })).toEqual({ ok: false, message: '제조금액은 숫자로 적어 주세요' });
		expect(parseReviewInput(null).ok).toBe(false);
	});
	it('의견 — 섹션 1~7 밖은 전체(null) · 글이 없는 줄은 뺀다', () => {
		const r = parseReviewInput({ decision: 'reject', items: [{ step: 2, msg: '효능 표현' }, { step: 0, msg: '전체' }, { step: 9, msg: '이상한 칸' }, { step: 3 }, 'x'] });
		expect(r.ok && r.value.items).toEqual([
			{ step: 2, msg: '효능 표현' },
			{ step: null, msg: '전체' },
			{ step: null, msg: '이상한 칸' }
		]);
	});
});

describe('parseRevisionInput · parseStockInput', () => {
	it('수정본은 approve · reject 만', () => {
		expect(parseRevisionInput({ decision: 'approve' })).toEqual({ ok: true, value: { decision: 'approve', items: [] } });
		expect(parseRevisionInput({ decision: 'pause' }).ok).toBe(false);
	});
	it('재고는 필수 · 숫자', () => {
		expect(parseStockInput({ stock: '1,000' })).toEqual({ ok: true, value: { stock: 1000 } });
		expect(parseStockInput({ stock: '' })).toEqual({ ok: false, message: '재고를 적어 주세요' });
		expect(parseStockInput({ stock: 'x' }).ok).toBe(false);
	});
});

describe('parseEbutInput — 이벗 상품코드 입력 · 지우기', () => {
	it('글자는 그대로(정리 · 형식은 서버) · 없거나 null 이면 빈 값(지우기)', () => {
		expect(parseEbutInput({ code: ' EB-1 ' })).toEqual({ ok: true, value: { code: ' EB-1 ' } });
		expect(parseEbutInput({})).toEqual({ ok: true, value: { code: '' } });
		expect(parseEbutInput({ code: null })).toEqual({ ok: true, value: { code: '' } });
	});
	it('글자가 아니면 거절', () => {
		expect(parseEbutInput({ code: 123 }).ok).toBe(false);
	});
});

describe('approveFormError — 승인 창 필수 칸 · 숫자', () => {
	it('이벗 코드를 비우면 처음 재고가 필요하다', () => {
		expect(approveFormError({ stock: '', mfg: '400000', ebut: '  ' })).toBe('처음 재고를 적거나 이벗 상품코드를 넣어 주세요');
		expect(approveFormError({ stock: '-3', mfg: '400000', ebut: '' })).toBe('재고는 0 이상의 숫자로 적어 주세요');
	});
	it('이벗 코드가 있으면 재고 칸은 보지 않는다', () => {
		expect(approveFormError({ stock: '', mfg: '400000', ebut: 'EB1' })).toBeNull();
		expect(approveFormError({ stock: '엉뚱', mfg: '400000', ebut: 'EB1' })).toBeNull();
	});
	it('제조금액은 필수 · 숫자', () => {
		expect(approveFormError({ stock: '10', mfg: '', ebut: '' })).toBe('제조금액을 적어 주세요');
		expect(approveFormError({ stock: '10', mfg: '사십만', ebut: '' })).toBe('제조금액은 숫자로 적어 주세요');
		expect(approveFormError({ stock: '0', mfg: '400,000', ebut: '' })).toBeNull();
	});
});

describe('문구', () => {
	it('거절 코드 — 재고 한도는 서버 max', () => {
		expect(reviewMessage('BAD_STOCK', 99999)).toBe('재고는 0~99,999개로 적어 주세요');
		expect(reviewMessage('WRONG_STATUS')).toContain('상태가 바뀌었어요');
		expect(reviewMessage('STOCK_LOCKED')).toContain('이벗');
		expect(reviewMessage('MFG_REQUIRED')).toBe('제조금액을 적어 주세요');
		// 0147 — 승인의 제조금액도 원장 입력과 같은 범위 · 한도는 거절 응답 값
		expect(reviewMessage('BAD_AMOUNT', 500000000, 10000)).toBe('제조금액은 ₩10,000 이상 ₩500,000,000 이하로 적어 주세요');
		expect(reviewMessage('BAD_AMOUNT')).toBe('제조금액을 확인해 주세요');
		expect(reviewMessage('NO_CHANGE')).toBe('바뀐 내용이 없어요');
		expect(reviewMessage('???')).toContain('잠시 후');
	});
	it('승인 완료 — 서버 남은 재고 · 원장 보증금 그대로', () => {
		expect(reviewDoneMessage('approve', { stock_left: 300, ebut_goods_code: null, ledger: { deposit_amount: 100000 } }, won)).toBe(
			'승인했어요 · 샵에 올라갔어요 · 재고 300개 · 제조금액 원장 1차를 만들었어요(보증금 ₩100,000)'
		);
		expect(reviewDoneMessage('approve', { stock_left: 0, ebut_goods_code: 'EB1', ledger: null }, won)).toBe('승인했어요 · 샵에 올라갔어요 · 재고는 이벗에서 가져와요');
		expect(reviewDoneMessage('resume', {}, won)).toBe('다시 판매를 시작했어요');
	});
	it('화면 의견 → 서버 의견(0 = 전체 · 빈 의견 제외)', () => {
		expect(toReviewItems([{ sec: 4, text: '함량' }, { sec: 0, text: '전체' }, { sec: 2, text: '   ' }])).toEqual([
			{ step: 4, msg: '함량' },
			{ step: null, msg: '전체' }
		]);
	});
	it('응답 읽기 — 거절이면 서버 문구 · 없으면 코드 문구', async () => {
		const ok = await readActionResponse(new Response(JSON.stringify({ ok: true, status: 'listed' }), { status: 200 }));
		expect(ok).toEqual({ ok: true, data: { ok: true, status: 'listed' } });
		const no = await readActionResponse(new Response(JSON.stringify({ ok: false, code: 'BAD_STOCK', max: 99999 }), { status: 409 }));
		expect(no).toEqual({ ok: false, msg: '재고는 0~99,999개로 적어 주세요' });
		const broken = await readActionResponse(new Response('oops', { status: 500 }));
		expect(broken.ok).toBe(false);
	});
});

describe('이벗 상품코드 확인 문구(0139)', () => {
	it('있음 · 응답 없음 · 키 없음 · 없는 코드(거절)', () => {
		expect(ebutCheckNote({ state: 'found', qty: 1200 })).toBe('이벗 재고 1,200개를 가져왔어요');
		expect(ebutCheckNote({ state: 'slow' })).toBe('이벗 응답이 늦어지고 있어요 · 5분마다 다시 가져와요');
		expect(ebutCheckNote({ state: 'off' })).toBeNull();
		expect(ebutCheckNote(null)).toBeNull();
		expect(reviewMessage('EBUT_CODE_NOT_FOUND')).toBe('이벗에 없는 상품코드예요 · 코드를 확인해 주세요');
	});
	it('승인 토스트 — 이벗 코드로 승인하면 확인 결과 · 키 없으면 예전 문구', () => {
		const won = (n: number) => `₩${n}`;
		expect(reviewDoneMessage('approve', { ebut_goods_code: 'EB-1', ebut_check: { state: 'found', qty: 30 } }, won)).toBe('승인했어요 · 샵에 올라갔어요 · 이벗 재고 30개를 가져왔어요');
		expect(reviewDoneMessage('approve', { ebut_goods_code: 'EB-1', ebut_check: { state: 'slow' } }, won)).toContain('이벗 응답이 늦어지고 있어요');
		expect(reviewDoneMessage('approve', { ebut_goods_code: 'EB-1', ebut_check: { state: 'off' } }, won)).toBe('승인했어요 · 샵에 올라갔어요 · 재고는 이벗에서 가져와요');
	});
});
