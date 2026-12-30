// 이벗 발주 · 송장 수집 흐름(ebut-run.ts · 0138) — 이벗 호출을 가짜 응답으로 바꿔(바인허브 Http::fake 와 같은 방식)
// 성공 · 일부 줄 실패 · HTTP 오류 · status not ok · 시간 초과 · 대상 없음 · 다시 시도 성공 · 실패 기록을 덮는다.
// 교환 재발송(0144) — ordGbn 2 · 줄 번호 = 요청 id · 3번 실패 → 요청 실패 기록 · 재발송 운송장 → 메일 · 배송 완료 · 발송 10일 자동 완료.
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
	exchanges?: unknown[];
	/** 이벗은 받았지만 기록 RPC 가 건너뛰는 요청(그사이 직접 입력 등) */
	unmarkable?: string[];
	exchangeSync?: unknown[];
	reshipShip?: (args: Record<string, unknown>) => Record<string, unknown>;
}) {
	const calls: Call[] = [];
	let reg = 0;
	let st = 0;
	const logs: string[] = [];
	const reshipped: unknown[] = [];
	const lists: EbutOrderRow[][] = [];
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
			if (fn === 'myr_app_claim_reship_begin') return { data: o.exchanges ?? [], error: null };
			if (fn === 'myr_app_claim_reship_registered') {
				const ids = (args.p_ids as string[]).filter((id) => !(o.unmarkable ?? []).includes(id));
				return { data: { ok: true, count: ids.length, ids }, error: null };
			}
			if (fn === 'myr_app_claim_reship_fail') return { data: { ok: true, count: (args.p_ids as string[]).length }, error: null };
			if (fn === 'myr_app_claim_reship_sync_candidates') return { data: o.exchangeSync ?? [], error: null };
			if (fn === 'myr_app_claim_reship_ship') return { data: o.reshipShip ? o.reshipShip(args) : { ok: true, newly_shipped: true, delivered: false, request: { code: 'rq1' } }, error: null };
			if (fn === 'myr_app_claim_reship_auto_deliver') return { data: { ok: true, count: 0 }, error: null };
			return { data: null, error: { message: `unexpected ${fn}` } };
		},
		register: async (list) => {
			reg++;
			lists.push(list);
			if (!o.register) return { status: 'ok', result: list.map((r) => ({ orderNo: r.orderNo, success: 'true' })) };
			return o.register(list, reg);
		},
		status: async (codes) => {
			st++;
			return o.status ? o.status(codes, st) : [];
		},
		notifyShipped: async () => ({ ok: true }),
		notifyReshipped: async (request) => {
			reshipped.push(request);
			return { ok: true };
		},
		log: (m) => logs.push(m)
	};
	const records = () => calls.filter((c) => c.fn === 'myr_app_ebut_fail_record').map((c) => c.args);
	return { deps, calls, records, logs, reshipped, lists, regCount: () => reg, statusCount: () => st };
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
		expect(await runPrepare(f.deps)).toEqual({ skipped: 'disabled', candidates: 0, registered: 0, failedOrders: [], recorded: 0, exchanges: { candidates: 0, registered: 0, failed: [] } });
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

describe('11시 교환 재발송 발주(0144)', () => {
	const ex = (id: string, order: string, code: string) => ({ ...cand(id, order), code, paid_at: null });
	it('교환할 차례인 요청 → ordGbn 2 · 줄 번호 = 요청 id · 결제일 없음 · 성공한 요청만 기록', async () => {
		const f = fake({ candidates: [cand('i1', 'o1')], exchanges: [ex('c1', 'o9', 'rq1'), ex('c2', 'o9', 'rq2')] });
		const r = await runPrepare(f.deps);
		expect(r.exchanges).toEqual({ candidates: 2, registered: 2, failed: [] });
		expect(f.lists.map((l) => l.map((x) => [x.orderNo, x.ordGbn, x.payDate]))).toEqual([[['i1', '1', '2026-12-01 09:00:00']], [['c1', '2', ''], ['c2', '2', '']]]);
		expect(f.calls.filter((c) => c.fn === 'myr_app_claim_reship_registered').map((c) => c.args.p_ids)).toEqual([['c1', 'c2']]);
		expect(f.calls.some((c) => c.fn === 'myr_app_admin_mark_prepared' && (c.args.p_item_ids as string[]).includes('c1'))).toBe(false);
	});
	it('3번 다 실패 — 요청에 실패 기록(이유) · 주문 실패 기록(0138)은 남기지 않는다', async () => {
		const f = fake({ exchanges: [ex('c1', 'o9', 'rq1')], register: () => { throw new Error('ebut ordercreatem HTTP 500'); } });
		const r = await runPrepare(f.deps);
		expect(r.exchanges).toEqual({ candidates: 1, registered: 0, failed: ['rq1'] });
		expect(f.regCount()).toBe(EBUT_TRIES);
		expect(f.calls.filter((c) => c.fn === 'myr_app_claim_reship_fail').map((c) => c.args)).toEqual([{ p_ids: ['c1'], p_reason: '이벗 서버 오류(HTTP 500)' }]);
		expect(f.records()).toEqual([]);
		expect(f.logs.some((m) => m.includes('교환 발주 실패'))).toBe(true);
	});
	it('일부 요청만 거절 — 받은 요청은 기록 · 나머지만 실패', async () => {
		const f = fake({ exchanges: [ex('c1', 'o9', 'rq1'), ex('c2', 'o9', 'rq2')], register: (list) => ({ status: 'ok', result: list.map((x) => ({ orderNo: x.orderNo, success: x.orderNo === 'c1' ? 'true' : 'false' })) }) });
		expect((await runPrepare(f.deps)).exchanges).toEqual({ candidates: 2, registered: 1, failed: ['rq2'] });
	});
	it('이벗은 받았는데 기록이 건너뛰면(그사이 직접 입력 등) — 기록한 수만 세고 요청번호를 CRITICAL 로', async () => {
		const f = fake({ exchanges: [ex('c1', 'o9', 'rq1'), ex('c2', 'o9', 'rq2')], unmarkable: ['c2'] });
		const r = await runPrepare(f.deps);
		expect(r.exchanges).toEqual({ candidates: 2, registered: 1, failed: [] });
		expect(f.logs.find((m) => m.includes('기록하지 못했어요'))).toContain('CRITICAL');
		expect(f.logs.find((m) => m.includes('기록하지 못했어요'))?.endsWith('\nrq2')).toBe(true);
		// 이벗이 받은 요청을 실패로 돌리거나 다시 보내지 않는다
		expect(f.regCount()).toBe(1);
		expect(f.calls.some((c) => c.fn === 'myr_app_claim_reship_fail')).toBe(false);
	});
	it('모두 기록되면 CRITICAL 없음', async () => {
		const f = fake({ exchanges: [ex('c1', 'o9', 'rq1')] });
		await runPrepare(f.deps);
		expect(f.logs.some((m) => m.includes('CRITICAL'))).toBe(false);
	});
	it('교환이 없으면 이벗을 부르지 않는다', async () => {
		const f = fake({ candidates: [] });
		expect((await runPrepare(f.deps)).exchanges).toEqual({ candidates: 0, registered: 0, failed: [] });
		expect(f.regCount()).toBe(0);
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
	const exs = (id: string, order: string, code: string) => ({ item_id: id, order_id: order, code, tracking_no: null, shipped_at: null });
	it('교환 재발송(0144) — 요청 id 로 조회 · 새 송장이면 교환 상품 출발 메일(서버 응답 그대로) · 배송 완료는 서버 값 · 끝에 발송 10일 자동 완료', async () => {
		const f = fake({
			exchangeSync: [exs('c1', 'o9', 'rq1'), exs('c2', 'o9', 'rq2')],
			status: (codes) => codes.map((c) => ({ orderCodeNo: c.orderCodeNo, orderStatus: '1', invcExprNo: '7777-0000-1111', exprStatus: c.orderCodeNo === 'c2' ? '91' : '' })),
			reshipShip: (a) => ({ ok: true, newly_shipped: a.p_id === 'c1', delivered: a.p_delivered === true, request: { code: a.p_id === 'c1' ? 'rq1' : 'rq2' } })
		});
		const r = await runShipSync(f.deps);
		expect(r.exchanges).toEqual({ checked: 2, shipped: 1, delivered: 1, mailed: 1, autoDelivered: 0, failed: [] });
		expect(f.calls.filter((c) => c.fn === 'myr_app_claim_reship_ship').map((c) => c.args)).toEqual([
			{ p_id: 'c1', p_courier: 'CJ대한통운', p_tracking_no: '777700001111', p_delivered: false },
			{ p_id: 'c2', p_courier: 'CJ대한통운', p_tracking_no: '777700001111', p_delivered: true }
		]);
		expect(f.reshipped).toEqual([{ code: 'rq1' }]);
		expect(f.calls.map((c) => c.fn).at(-1)).toBe('myr_app_claim_reship_auto_deliver');
		// 일반 줄 조회 성공 기록(0138)에 요청 id 를 넣지 않는다
		expect(f.calls.some((c) => c.fn === 'myr_app_admin_ebut_checked')).toBe(false);
	});
	it('교환 조회가 계속 실패 — 로그만(다음 날 다시) · 자동 완료는 그대로', async () => {
		const f = fake({ exchangeSync: [exs('c1', 'o9', 'rq1')], status: () => { throw new Error('ebut orderstatus HTTP 500'); } });
		const r = await runShipSync(f.deps);
		expect(r.exchanges).toMatchObject({ checked: 1, shipped: 0, failed: ['rq1'] });
		expect(f.records()).toEqual([]);
		expect(f.calls.map((c) => c.fn)).toContain('myr_app_claim_reship_auto_deliver');
	});
});
