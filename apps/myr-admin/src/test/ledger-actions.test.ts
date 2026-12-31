import { describe, expect, it } from 'vitest';
import { commaDigits, fixChanges, ledgerAddDoneMessage, ledgerFixDoneMessage, ledgerMessage, parseLedgerAddInput, parseLedgerFixInput } from '../lib/ledger-actions';

describe('제조금액 입력 · 차수 추가 본문(0147) — 입력 형식만', () => {
	it('쉼표 · ₩ · 공백을 걷어 숫자로 · 메모는 그대로(정리는 서버)', () => {
		expect(parseLedgerAddInput({ amount: '₩400,000', note: ' 초도 ' })).toEqual({ ok: true, value: { amount: 400000, note: ' 초도 ' } });
		expect(parseLedgerAddInput({ amount: 400000 })).toEqual({ ok: true, value: { amount: 400000, note: '' } });
	});
	it('비었거나 숫자가 아니면 거절 · 범위는 보지 않는다(서버 BAD_AMOUNT)', () => {
		expect(parseLedgerAddInput({ amount: '' })).toEqual({ ok: false, message: '제조금액을 적어 주세요' });
		expect(parseLedgerAddInput(null)).toEqual({ ok: false, message: '제조금액을 적어 주세요' });
		expect(parseLedgerAddInput({ amount: '40만' })).toEqual({ ok: false, message: '제조금액은 숫자로 적어 주세요' });
		expect(parseLedgerAddInput({ amount: 1.5 })).toEqual({ ok: false, message: '제조금액은 숫자로 적어 주세요' });
		expect(parseLedgerAddInput({ amount: '99999999999999999999' })).toEqual({ ok: false, message: '제조금액은 숫자로 적어 주세요' });
		expect(parseLedgerAddInput({ amount: '1' })).toEqual({ ok: true, value: { amount: 1, note: '' } });
	});
});

describe('정정 본문(0147)', () => {
	it('차수 · 금액 · 메모', () => {
		expect(parseLedgerFixInput({ seq: 2, amount: '650,000', note: '재생산' })).toEqual({ ok: true, value: { seq: 2, amount: 650000, note: '재생산' } });
	});
	it('차수가 없거나 정수가 아니면 거절', () => {
		for (const seq of [undefined, 0, -1, 1.5, '2']) expect(parseLedgerFixInput({ seq, amount: '1000' })).toEqual({ ok: false, message: '정정할 차수를 골라 주세요' });
		expect(parseLedgerFixInput({ seq: 1, amount: '' })).toEqual({ ok: false, message: '제조금액을 적어 주세요' });
	});
});

describe('거절 문구 — 한도 · 모자란 금액은 서버 응답 값', () => {
	it('코드마다', () => {
		expect(ledgerMessage('BAD_AMOUNT', { min: 10000, max: 500000000 })).toBe('제조금액은 ₩10,000 이상 ₩500,000,000 이하로 적어 주세요');
		expect(ledgerMessage('BAD_AMOUNT')).toBe('제조금액을 확인해 주세요');
		expect(ledgerMessage('BAD_NOTE', { max: 40 })).toBe('메모는 40자까지예요');
		expect(ledgerMessage('USED', { shortfall: 30000 })).toBe('이미 상계한 금액보다 작게는 고칠 수 없어요 · ₩30,000 모자라요');
		expect(ledgerMessage('SAME')).toBe('바뀐 내용이 없어요');
		expect(ledgerMessage('REFUNDED')).toBe('보증금을 돌려준 차수는 정정할 수 없어요');
		expect(ledgerMessage('ALREADY_VOIDED')).toContain('무효');
		expect(ledgerMessage('WRONG_STATUS')).toContain('제조금액을 넣을 수 없는 상품');
		expect(ledgerMessage('NOT_FOUND')).toContain('찾을 수 없어요');
		expect(ledgerMessage('NO_SERVICE_KEY')).toContain('서버 설정');
		expect(ledgerMessage(undefined)).toBe('처리하지 못했어요 · 잠시 후 다시 시도해 주세요');
	});
});

describe('완료 문구 — 금액은 저장 응답 그대로', () => {
	it('제조금액 입력 · 차수 추가 · 보류 확정', () => {
		expect(ledgerAddDoneMessage({ seq: 1, amount: 400000, deposit: 100000, first: true, remaining: 400000, held: null })).toBe('1차 제조금액 ₩400,000을 더했어요 · 보증금 ₩100,000 보관 중');
		expect(ledgerAddDoneMessage({ seq: 1, amount: 10000, deposit: 2500, first: true, remaining: 0, held: { confirmed: 2, payout: 32000 } })).toBe(
			'1차 제조금액 ₩10,000을 더했어요 · 보증금 ₩2,500 보관 중 · 보류된 정산 2건을 확정했어요(제조금액 상계 뒤 다음 정산에서 ₩32,000 지급)'
		);
	});
	it('정정 — 메모만 · 금액 · 보증금 차액(더 받음 · 모자람 · 같음)', () => {
		expect(ledgerFixDoneMessage({ kind: 'note', seq: 1 })).toBe('1차 메모를 고쳤어요');
		const base = { kind: 'amount' as const, from_seq: 2, seq: 3, before: 200000, amount: 250000, deposit: 62500, remaining: 650000 };
		expect(ledgerFixDoneMessage({ ...base, deposit_diff: 0 })).toBe('2차를 무효로 남기고 3차 ₩250,000으로 정정했어요 · 보증금 ₩62,500');
		expect(ledgerFixDoneMessage({ ...base, deposit_diff: -12500 })).toContain('보증금이 ₩12,500 모자라요');
		expect(ledgerFixDoneMessage({ ...base, deposit_diff: 10000 })).toContain('보증금을 ₩10,000 더 받은 상태예요');
	});
});

describe('[정정] 창 — 바뀐 내용 한 줄 · 금액 칸', () => {
	const chosen = { amount: 600000, note: '초도' };
	it('고른 차수의 지금 값과 다른 것만', () => {
		expect(fixChanges(chosen, '650,000', '초도')).toEqual(['제조금액 ₩600,000 → ₩650,000']);
		expect(fixChanges(chosen, '600,000', '초도 2,000포')).toEqual(['메모 변경']);
		expect(fixChanges(chosen, '650,000', '')).toEqual(['제조금액 ₩600,000 → ₩650,000', '메모 변경']);
	});
	it('바뀐 게 없으면 빈 배열(버튼 잠금) · 공백만 다른 메모는 같은 메모', () => {
		expect(fixChanges(chosen, '600,000', ' 초도 ')).toEqual([]);
		expect(fixChanges(chosen, '', '초도')).toEqual([]);
		expect(fixChanges(null, '1', 'x')).toEqual([]);
	});
	it('금액 칸 — 적는 대로 천 단위 쉼표 · 숫자만', () => {
		expect(commaDigits('400000')).toBe('400,000');
		expect(commaDigits('4,00a0')).toBe('4,000');
		expect(commaDigits('')).toBe('');
	});
});
