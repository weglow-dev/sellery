// 이벗 재고 가져오기(ebut-stock-run.ts · 0139) — 이벗 stockstatus 를 가짜 응답으로 바꿔(바인허브 Http::fake 와 같은 방식)
// 읽기 · 크론(성공 · 실패면 저장 안 함 · 빈 목록) · 운영 콘솔 코드 확인(있음 · 없음 · 응답 없음 · 키 없음)을 덮는다.
import { describe, expect, it } from 'vitest';
import { ebutStockReady, parseEbutStock } from '../ebut';
import { STOCK_TIMEOUT_CHECK, STOCK_TIMEOUT_CRON, checkStockCode, runStockSync, type StockDeps } from '../ebut-stock-run';

type Call = { fn: string; args: Record<string, unknown> };
function fake(o: { ready?: boolean; data?: unknown[]; fail?: Error; save?: { ok: boolean; code?: string; codes?: number } }) {
	const calls: Call[] = [];
	const timeouts: number[] = [];
	const logs: string[] = [];
	const deps: StockDeps = {
		ready: o.ready ?? true,
		rpc: async (fn, args) => {
			calls.push({ fn, args });
			if (o.save) return { data: o.save, error: null };
			// 서버(0139)처럼 — 저장한 표에서 코드를 찾는다(가짜 DB · 실제 판정은 pgTAP 이 고정)
			const rows = args.p_rows as { code: string; qty: number }[];
			const want = typeof args.p_code === 'string' ? args.p_code.trim() : null;
			const hit = want ? rows.filter((r) => r.code === want).pop() : undefined;
			return { data: { ok: true, codes: rows.length, ...(want ? { check: { found: !!hit, qty: hit?.qty ?? null } } : {}) }, error: null };
		},
		fetchStock: async (t) => {
			timeouts.push(t);
			if (o.fail) throw o.fail;
			return o.data ?? [];
		},
		log: (m) => logs.push(m)
	};
	return { deps, calls, timeouts, logs };
}
const DATA = [
	{ prodCode: 'GRAPE-1', boptcodeQty: 120, boptcodeSumqty: 30 },
	{ prodCode: ' LEMON-2 ', boptcodeQty: '7' },
	{ prodCode: 'BAD-3', boptcodeQty: 'x' },
	{ prodCode: '', boptcodeQty: 9 }
];

describe('재고 읽기 — 바인허브 fetchStockData 와 같은 규칙', () => {
	it('상품코드 · 재고(숫자가 아니면 0 · 숫자 글자는 숫자) · 빈 코드는 버림', () => {
		expect(parseEbutStock(DATA)).toEqual([
			{ code: 'GRAPE-1', qty: 120 },
			{ code: 'LEMON-2', qty: 7 },
			{ code: 'BAD-3', qty: 0 }
		]);
		expect(parseEbutStock(null)).toEqual([]);
	});
	it('재고 조회 키는 계정 키 셋(id · custCode · apiKey)만', () => {
		expect(ebutStockReady({ id: 'a', custCode: 'b', apiKey: 'c' })).toBe(true);
		expect(ebutStockReady({ id: 'a', custCode: 'b', apiKey: ' ' })).toBe(false);
	});
});

describe('5분 크론', () => {
	it('키가 없으면 아무것도 하지 않는다', async () => {
		const f = fake({ ready: false });
		expect(await runStockSync(f.deps)).toEqual({ skipped: 'disabled', ok: true, codes: 0 });
		expect(f.timeouts).toEqual([]);
	});
	it('가져와서 통째로 저장(크론은 넉넉한 시간)', async () => {
		const f = fake({ data: DATA });
		expect(await runStockSync(f.deps)).toEqual({ ok: true, codes: 3 });
		expect(f.calls).toEqual([{ fn: 'myr_app_ebut_stock_save', args: { p_rows: parseEbutStock(DATA), p_code: null } }]);
		expect(f.timeouts).toEqual([STOCK_TIMEOUT_CRON]);
	});
	it('이벗이 응답하지 않으면 저장하지 않는다(마지막 성공 값이 남는다)', async () => {
		const f = fake({ fail: new Error('ebut stockstatus HTTP 503') });
		expect(await runStockSync(f.deps)).toEqual({ ok: false, code: 'FETCH_FAILED', codes: 0 });
		expect(f.calls).toEqual([]);
		expect(f.logs[0]).toContain('HTTP 503');
	});
	it('빈 목록 — 서버가 저장하지 않는다(EMPTY)', async () => {
		const f = fake({ data: [], save: { ok: false, code: 'EMPTY' } });
		expect(await runStockSync(f.deps)).toEqual({ ok: false, code: 'EMPTY', codes: 0 });
	});
});

describe('운영 콘솔 — 이벗 상품코드를 넣는 순간', () => {
	it('있는 코드 — 재고 N · 받은 목록 저장(창은 짧은 시간)', async () => {
		const f = fake({ data: DATA });
		expect(await checkStockCode(f.deps, ' LEMON-2 ')).toEqual({ state: 'found', qty: 7 });
		expect(f.calls).toEqual([{ fn: 'myr_app_ebut_stock_save', args: { p_rows: parseEbutStock(DATA), p_code: ' LEMON-2 ' } }]);
		expect(f.timeouts).toEqual([STOCK_TIMEOUT_CHECK]);
	});
	it('없는 코드 — missing(저장하지 않게 호출부가 거절)', async () => {
		const f = fake({ data: DATA });
		expect(await checkStockCode(f.deps, 'NOPE')).toEqual({ state: 'missing' });
	});
	it('저장이 안 됨(빈 목록 등) — 있나를 모르니 slow', async () => {
		const f = fake({ data: [], save: { ok: false, code: 'EMPTY' } });
		expect(await checkStockCode(f.deps, 'GRAPE-1')).toEqual({ state: 'slow' });
	});
	it('응답이 없음 — slow(저장 없음)', async () => {
		const f = fake({ fail: Object.assign(new Error('timeout'), { name: 'TimeoutError' }) });
		expect(await checkStockCode(f.deps, 'GRAPE-1')).toEqual({ state: 'slow' });
		expect(f.calls).toEqual([]);
	});
	it('키가 없음 — off(안내 없음)', async () => {
		const f = fake({ ready: false });
		expect(await checkStockCode(f.deps, 'GRAPE-1')).toEqual({ state: 'off' });
		expect(f.timeouts).toEqual([]);
	});
});
