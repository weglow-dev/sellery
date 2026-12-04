// 이벗 발주 · 송장 수집 흐름(ebut-run.ts · 0138) — 이벗 호출을 가짜 응답으로 바꿔(바인허브 Http::fake 와 같은 방식)
// 성공 · 일부 줄 실패 · HTTP 오류 · status not ok · 시간 초과 · 대상 없음 · 다시 시도 성공 · 실패 기록을 덮는다.
import { describe, expect, it } from 'vitest';
import { EBUT_TRIES, ebutFailReason, runPrepare, runShipSync, type EbutRunDeps } from '../ebut-run';
import type { EbutOrderRow } from '../ebut';

const CFG = { ready: true, id: 'id', custCode: 'cc', apiKey: 'k', ordShop: 'shop', senderName: 'MYR', senderPhone: '0212345678', senderZipcode: '04524', senderAddress: '서울', courier: 'CJ대한통운' };
const cand = (item: string, order: string, code = order) => ({
	item_id: item, order_id: order, order_code: code, ordered_at: '2026-12-01T00:00:00Z', paid_at: '2026-12-01T00:00:00Z',
	goods_code: 'jelly', goods_name: '젤리', goods_option: '', qty: 1, shipping: { recipient: '강수아', phone: '01012345678', postcode: '04524', address1: '서울', address2: '1층', memo: '' }
});
const named = (name: string, message = name) => Object.assign(new Error(message), { name });

type Call = { fn: string; args: Record<string, unknown> };
function fake(o: {
	ready?: boolean;
	candidates?: unknown[];
	sync?: unknown[];
	register?: (list: EbutOrderRow[], n: number) => Record<string, unknown>;
	status?: (codes: { orderCodeNo: string }[], n: number) => unknown[];
	recordFails?: boolean;
}) {
	const calls: Call[] = [];
	let reg = 0;
	let st = 0;
	const logs: string[] = [];
	const deps: EbutRunDeps = {
		cfg: { ...CFG, ready: o.ready ?? true },
		rpc: async (fn, args) => {
			calls.push({ fn, args });
			if (fn === 'myr_app_admin_prepare_candidates') return { data: o.candidates ?? [], error: null };
			if (fn === 'myr_app_admin_ship_sync_candidates') return { data: o.sync ?? [], error: null };
			if (fn === 'myr_app_admin_mark_prepared') return { data: { ok: true, count: (args.p_item_ids as string[]).length }, error: null };
			if (fn === 'myr_app_admin_ship_line') return { data: { ok: true, newly_shipped: true, delivered: false, order_id: 'o1', tracking_no: '111122223333' }, error: null };
			if (fn === 'myr_app_admin_mark_delayed') return { data: 0, error: null };
			if (fn === 'myr_app_admin_ebut_checked') return { data: (args.p_item_ids as string[]).length, error: null };
			if (fn === 'myr_app_ebut_fail_record') return o.recordFails ? { data: null, error: { message: 'db down' } } : { data: { ok: true }, error: null };
			return { data: null, error: { message: `unexpected ${fn}` } };
		},
		register: async (list) => {
			reg++;
			if (!o.register) return { status: 'ok', result: list.map((r) => ({ orderNo: r.orderNo, success: 'true' })) };
			return o.register(list, reg);
		},
		status: async (codes) => {
			st++;
			return o.status ? o.status(codes, st) : [];
		},
		notifyShipped: async () => ({ ok: true }),
		log: (m) => logs.push(m)
	};
	const records = () => calls.filter((c) => c.fn === 'myr_app_ebut_fail_record').map((c) => c.args);
	return { deps, calls, records, logs, regCount: () => reg, statusCount: () => st };
}

describe('실패 이유 — 오류 종류만(응답 본문 · 받는 사람 정보 없음)', () => {
	it('일부 줄 거절 · 시간 초과 · status not ok · 설정 없음 · HTTP · DB 기록 · 그 밖', () => {
		expect(ebutFailReason('prepare', { rejected: 2 })).toBe('이벗이 2줄을 받지 않았어요(응답 success 아님)');
		expect(ebutFailReason('prepare', named('TimeoutError'))).toBe('이벗 응답이 늦어 끊겼어요(20초)');
		expect(ebutFailReason('prepare', named('EbutStatusNotOkError', 'ebut ordercreatem status {"status":"fail","receiverName":"강수아"}'))).toBe('이벗이 실패로 응답했어요(status 가 ok 아님)');
		expect(ebutFailReason('sync', named('EbutConfigError'))).toBe('이벗 설정(EBUT_*)이 비어 있어요');
		expect(ebutFailReason('sync', new Error('ebut orderstatus HTTP 502'))).toBe('이벗 서버 오류(HTTP 502)');
		expect(ebutFailReason('sync', new Error('ship_line x: {"ok":false}'))).toBe('이벗 응답은 받았지만 DB 기록에 실패했어요');
		expect(ebutFailReason('prepare', new Error('???'))).toBe('발주 처리 중 오류가 났어요');
		expect(ebutFailReason('sync', 'x')).toBe('송장 수집 중 오류가 났어요');
	});
});

describe('11시 발주', () => {
	it('이벗 키가 없으면 아무것도 하지 않는다', async () => {
		const f = fake({ ready: false, candidates: [cand('i1', 'o1')] });
		expect(await runPrepare(f.deps)).toEqual({ skipped: 'disabled', candidates: 0, registered: 0, failedOrders: [], recorded: 0 });
		expect(f.calls).toEqual([]);
	});
	it('대상 없음 — 이벗 호출 · 기록 없음', async () => {
		const f = fake({ candidates: [] });
		expect(await runPrepare(f.deps)).toMatchObject({ candidates: 0, registered: 0, failedOrders: [], recorded: 0 });
		expect(f.regCount()).toBe(0);
		expect(f.records()).toEqual([]);
	});
	it('모두 성공 — 배송준비중 · 실패 기록 없음', async () => {
		const f = fake({ candidates: [cand('i1', 'o1'), cand('i2', 'o1'), cand('i3', 'o2')] });
		expect(await runPrepare(f.deps)).toMatchObject({ candidates: 3, registered: 3, failedOrders: [], recorded: 0 });
		expect(f.calls.filter((c) => c.fn === 'myr_app_admin_mark_prepared').map((c) => c.args.p_item_ids)).toEqual([['i1', 'i2'], ['i3']]);
		expect(f.records()).toEqual([]);
	});
	it('일부 줄 거절 — 남은 줄만 3번 시도 · 기록은 그 줄 · 이유', async () => {
		const f = fake({ candidates: [cand('i1', 'o1'), cand('i2', 'o1')], register: (list) => ({ status: 'ok', result: list.map((r) => ({ orderNo: r.orderNo, success: r.orderNo === 'i1' ? 'true' : 'false' })) }) });
		const r = await runPrepare(f.deps);
		expect(r).toMatchObject({ registered: 1, failedOrders: ['o1'], recorded: 1 });
		expect(f.regCount()).toBe(EBUT_TRIES);
		expect(f.records()).toEqual([{ p_order: 'o1', p_kind: 'prepare', p_items: ['i2'], p_reason: '이벗이 1줄을 받지 않았어요(응답 success 아님)', p_tries: 3 }]);
	});
	it('HTTP 오류가 계속 — 주문 전체 줄 기록 · 다른 주문은 성공', async () => {
		const f = fake({
			candidates: [cand('i1', 'o1'), cand('i2', 'o1'), cand('i3', 'o2')],
			register: (list) => {
				if (list.some((r) => r.orderNo === 'i1')) throw new Error('ebut ordercreatem HTTP 500');
				return { status: 'ok', result: list.map((r) => ({ orderNo: r.orderNo, success: 'true' })) };
			}
		});
		const r = await runPrepare(f.deps);
		expect(r).toMatchObject({ registered: 1, failedOrders: ['o1'], recorded: 1 });
		expect(f.records()).toEqual([{ p_order: 'o1', p_kind: 'prepare', p_items: ['i1', 'i2'], p_reason: '이벗 서버 오류(HTTP 500)', p_tries: 3 }]);
		expect(f.logs.some((m) => m.includes('CRITICAL'))).toBe(true);
	});
	it('status not ok · 시간 초과 — 이유가 오류 종류', async () => {
		const a = fake({ candidates: [cand('i1', 'o1')], register: () => { throw named('EbutStatusNotOkError', 'ebut status {"x":1}'); } });
		await runPrepare(a.deps);
		expect(a.records()[0]?.p_reason).toBe('이벗이 실패로 응답했어요(status 가 ok 아님)');
		const b = fake({ candidates: [cand('i1', 'o1')], register: () => { throw named('TimeoutError'); } });
		await runPrepare(b.deps);
		expect(b.records()[0]?.p_reason).toBe('이벗 응답이 늦어 끊겼어요(20초)');
	});
	it('두 번째 시도에 성공 — 기록 없음', async () => {
		const f = fake({
			candidates: [cand('i1', 'o1')],
			register: (list, n) => {
				if (n === 1) throw new Error('ebut ordercreatem HTTP 503');
				return { status: 'ok', result: list.map((r) => ({ orderNo: r.orderNo, success: 'true' })) };
			}
		});
		expect(await runPrepare(f.deps)).toMatchObject({ registered: 1, failedOrders: [], recorded: 0 });
		expect(f.regCount()).toBe(2);
	});
	it('실패 기록이 안 돼도 크론은 끝난다(로그만)', async () => {
		const f = fake({ candidates: [cand('i1', 'o1')], register: () => { throw new Error('ebut ordercreatem HTTP 500'); }, recordFails: true });
		expect(await runPrepare(f.deps)).toMatchObject({ failedOrders: ['o1'], recorded: 0 });
		expect(f.logs.some((m) => m.includes('fail record o1 failed'))).toBe(true);
	});
});

describe('18시 송장 수집', () => {
	const sync = (item: string, order: string, ship = 'PREPARING') => ({ item_id: item, order_id: order, ship_status: ship, tracking_no: null, shipped_at: null });
	it('송장이 오면 배송 중 · 메일 한 통 · 지연 표시', async () => {
		const f = fake({ sync: [sync('i1', 'o1')], status: (codes) => codes.map((c) => ({ orderCodeNo: c.orderCodeNo, orderStatus: '1', invcExprNo: '1111-2222-3333', exprStatus: '' })) });
		expect(await runShipSync(f.deps)).toMatchObject({ checked: 1, shipped: 1, mailed: 1, failedOrders: [], recorded: 0 });
		expect(f.calls.map((c) => c.fn)).toContain('myr_app_admin_mark_delayed');
	});
	it('조회는 됐지만 송장이 아직 없음(출고 전) — 조회 성공 시각만 적는다(지난 실패가 풀린다) · 기록 없음', async () => {
		const f = fake({ sync: [sync('i1', 'o1'), sync('i2', 'o2')], status: () => [] });
		expect(await runShipSync(f.deps)).toMatchObject({ checked: 2, shipped: 0, failedOrders: [], recorded: 0 });
		expect(f.calls.filter((c) => c.fn === 'myr_app_admin_ebut_checked').map((c) => c.args.p_item_ids)).toEqual([['i1'], ['i2']]);
		expect(f.calls.some((c) => c.fn === 'myr_app_admin_ship_line')).toBe(false);
	});
	it('조회가 계속 실패 — 송장 수집 실패 기록 · 그래도 지연 표시', async () => {
		const f = fake({ sync: [sync('i1', 'o1'), sync('i2', 'o1', 'SHIPPING')], status: () => { throw new Error('ebut orderstatus HTTP 500'); } });
		expect(await runShipSync(f.deps)).toMatchObject({ failedOrders: ['o1'], recorded: 1 });
		expect(f.statusCount()).toBe(EBUT_TRIES);
		expect(f.records()).toEqual([{ p_order: 'o1', p_kind: 'sync', p_items: ['i1', 'i2'], p_reason: '이벗 서버 오류(HTTP 500)', p_tries: 3 }]);
		expect(f.calls.some((c) => c.fn === 'myr_app_admin_ebut_checked')).toBe(false);
		expect(f.calls.map((c) => c.fn)).toContain('myr_app_admin_mark_delayed');
	});
	it('이벗 키가 없으면 아무것도 하지 않는다', async () => {
		const f = fake({ ready: false, sync: [sync('i1', 'o1')] });
		expect((await runShipSync(f.deps)).skipped).toBe('disabled');
		expect(f.calls).toEqual([]);
	});
});
