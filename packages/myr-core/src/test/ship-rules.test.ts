// 발송 처리 순수 규칙 — apps/myr-shop/src/lib/ship-rules.ts (0069 · S8)
import { describe, expect, it } from 'vitest';
import {
	deliverMessage,
	normalizeCourier,
	normalizeTracking,
	parseDeliverInput,
	parseShipInput,
	parseShipResult,
	shipMessage,
	trackingUrl
} from '../ship-rules';

describe('parseShipInput', () => {
	it('코드 소문자(# 무시) · 택배사 별칭 · 운송장 숫자만', () => {
		expect(parseShipInput({ orderCode: ' #MYR1001 ', courier: 'cj', trackingNo: '1234-5678-90' })).toEqual({ ok: true, input: { orderCode: 'myr1001', courier: 'CJ대한통운', trackingNo: '1234567890' } });
		expect(normalizeCourier(' 한진 ')).toBe('한진택배');
		expect(normalizeCourier('우체국택배')).toBe('우체국택배');
		expect(normalizeCourier('모르는택배')).toBe('모르는택배');
		expect(normalizeTracking(' 12 34-56 ')).toBe('123456');
	});
	it('형식 오류는 field 별 문구', () => {
		expect(parseShipInput({ orderCode: 'bad code', courier: 'cj', trackingNo: '123456789' })).toMatchObject({ ok: false, field: 'orderCode' });
		expect(parseShipInput({ orderCode: 'myr1001', courier: '모르는택배', trackingNo: '123456789' })).toMatchObject({ ok: false, field: 'courier' });
		expect(parseShipInput({ orderCode: 'myr1001', courier: 'cj', trackingNo: '1234567' })).toMatchObject({ ok: false, field: 'trackingNo' });
		expect(parseShipInput({ orderCode: 'myr1001', courier: 'cj', trackingNo: '1'.repeat(31) })).toMatchObject({ ok: false, field: 'trackingNo' });
		expect(parseShipInput(null)).toMatchObject({ ok: false, field: 'orderCode' });
	});
});

describe('trackingUrl · 문구', () => {
	it('택배사별 조회 URL · 모르면 null', () => {
		expect(trackingUrl('CJ대한통운', '1234567890')).toContain('cjlogistics.com');
		expect(trackingUrl('로젠택배', '1234567890')).toBe('https://www.ilogen.com/web/personal/trace/1234567890');
		expect(trackingUrl('없음', '1')).toBeNull();
	});
	it('shipMessage — 코드 밖은 기본 문구', () => {
		expect(shipMessage('WRONG_STATUS')).toContain('안 보낸 상품');
		expect(shipMessage('BAD_MODE')).toBe('송장 입력인지 정정인지 알 수 없어요');
		expect(shipMessage('STALE_BOX')).toBe('그사이 이 송장이 바뀌었어요 · 새로고침해 주세요');
		expect(shipMessage('BOX_DELIVERED')).toContain('배송 완료된 상자');
		expect(shipMessage('nope')).toBe('잠시 후 다시 시도해주세요');
	});
});

describe('RPC 파서', () => {
	it('parseShipResult', () => {
		expect(parseShipResult({ ok: true, already: false, order_id: 'o', order_code: 'myr1001', status: 'PAID', courier: 'CJ대한통운', tracking_no: '1234567890', shipped_at: '2026-11-03T00:00:00Z' })).toEqual({
			ok: true,
			already: false,
			orderId: 'o',
			orderCode: 'myr1001',
			status: 'PAID',
			courier: 'CJ대한통운',
			trackingNo: '1234567890',
			shippedAt: '2026-11-03T00:00:00Z'
		});
		expect(parseShipResult({ ok: false, code: 'WRONG_STATUS', status: 'REFUNDED' })).toEqual({ ok: false, code: 'WRONG_STATUS', status: 'REFUNDED' });
		expect(parseShipResult({ ok: true })).toEqual({ ok: false, code: 'BAD_RESULT' });
		expect(parseShipResult('x')).toEqual({ ok: false, code: 'BAD_RESULT' });
	});
});

describe('배송 완료 수동 기록(0088)', () => {
	it('parseDeliverInput — 주문번호 소문자 · 날짜는 한국 시간 그날 정오 · 없으면 지금(null)', () => {
		expect(parseDeliverInput({ orderCode: ' #MYR1490 ' })).toEqual({ ok: true, input: { orderCode: 'myr1490', deliveredAt: null } });
		expect(parseDeliverInput({ orderCode: 'myr1490', date: '2026-11-09' })).toEqual({ ok: true, input: { orderCode: 'myr1490', deliveredAt: '2026-11-09T03:00:00.000Z' } });
		expect(parseDeliverInput({ orderCode: 'myr1490', date: '2026-02-30' })).toMatchObject({ ok: false, field: 'date' });
		expect(parseDeliverInput({ orderCode: 'myr1490', date: '11/09' })).toMatchObject({ ok: false, field: 'date' });
		expect(parseDeliverInput({ orderCode: '주문' })).toMatchObject({ ok: false, field: 'orderCode' });
	});
	it('deliverMessage — 거절 문구', () => {
		expect(deliverMessage('NOT_SHIPPED')).toContain('송장');
		expect(deliverMessage('BAD_DATE')).toBe('배송일은 발송일 이후 · 오늘 이전이어야 해요');
	});
});
