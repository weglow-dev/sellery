// 교환 · 환불 이벗 회수 흐름(ebut-pickup-run.ts · 0142) — 이벗 호출을 가짜 응답으로 바꿔(바인허브 Http::fake 와 같은 방식)
// 신청 성공 · 접수 코드 없음 · HTTP 오류 · status not ok · 시간 초과 · 기록 실패 · 꺼짐 · 다시 신청 거부 · 회수 운송장(있음 · 아직 · 실패)을 덮는다.
import { describe, expect, it } from 'vitest';
import { parsePickupGroups, pickupCodeOf, pickupTrackingOf, ebutAccountReady, ebutStockReady } from '../ebut';
import { requestPickupNow, runPickupRequests, runPickupSync, type PickupDeps } from '../ebut-pickup-run';

const named = (name: string, message = name) => Object.assign(new Error(message), { name });
type Call = { fn: string; args: Record<string, unknown> };

function fake(o: {
	ready?: boolean;
	groups?: unknown;
	begin?: unknown;
	sync?: unknown;
	takeback?: (tracking: string) => Record<string, unknown>;
	status?: (tracking: string) => unknown[];
	recordFails?: boolean;
	/** 회수 운송장 기록을 서버가 거절할 요청 */
	trackingFails?: (codes: string[]) => boolean;
}) {
	const calls: Call[] = [];
	const ebut: string[] = [];
	const logs: string[] = [];
	const deps: PickupDeps = {
		ready: o.ready ?? true,
		rpc: async (fn, args) => {
			calls.push({ fn, args });
			if (fn === 'myr_app_claim_pickup_begin') return { data: o.begin ?? { ok: true, groups: o.groups ?? [] }, error: null };
			if (fn === 'myr_app_claim_pickup_record') return o.recordFails ? { data: null, error: { message: 'db down' } } : { data: { ok: true, count: (args.p_codes as string[]).length }, error: null };
			if (fn === 'myr_app_claim_pickup_sync_candidates') return { data: o.sync ?? [], error: null };
			if (fn === 'myr_app_claim_pickup_tracking') return o.trackingFails?.(args.p_codes as string[]) ? { data: { ok: false, code: 'BAD_TRACKING' }, error: null } : { data: { ok: true, count: (args.p_codes as string[]).length }, error: null };
			return { data: null, error: { message: `unexpected ${fn}` } };
		},
		takeback: async (t) => {
			ebut.push(`takeback:${t}`);
			return o.takeback ? o.takeback(t) : { status: 'ok', rpickCode: `RP-${t}` };
		},
		status: async (t) => {
			ebut.push(`status:${t}`);
			return o.status ? o.status(t) : [];
		},
		log: (m) => logs.push(m)
	};
	const records = () => calls.filter((c) => c.fn === 'myr_app_claim_pickup_record').map((c) => c.args);
	return { deps, calls, ebut, logs, records };
}

const G1 = { tracking_no: '111100001111', codes: ['rq2001', 'rq2002'] };
const G2 = { tracking_no: '222200002222', codes: ['rq2003'] };

describe('순수 — 묶음 · 접수 코드 · 회수 운송장', () => {
	it('묶음 — 원 송장 · 코드가 없는 것은 버린다', () => {
		expect(parsePickupGroups([G1, { tracking_no: '', codes: ['x'] }, { tracking_no: '9', codes: [] }, null, { tracking_no: '8', codes: [1, 'rq9'] }])).toEqual([
			{ trackingNo: '111100001111', codes: ['rq2001', 'rq2002'] },
			{ trackingNo: '8', codes: ['rq9'] }
		]);
		expect(parsePickupGroups(null)).toEqual([]);
	});
	it('접수 코드 — rpickCode 없으면 null(바인허브 ?? null)', () => {
		expect(pickupCodeOf({ status: 'ok', rpickCode: 'RP1' })).toBe('RP1');
		expect(pickupCodeOf({ status: 'ok', rpickCode: 77 })).toBe('77');
		expect(pickupCodeOf({ status: 'ok' })).toBeNull();
		expect(pickupCodeOf({ status: 'ok', rpickCode: ' ' })).toBeNull();
	});
	it('회수 운송장 — data[0].invcExprNo · 형식 정리는 DB', () => {
		expect(pickupTrackingOf([{ invcExprNo: '5612-3377-0941' }, { invcExprNo: '999' }])).toBe('5612-3377-0941');
		expect(pickupTrackingOf([{ invcExprNo: '' }])).toBeNull();
		expect(pickupTrackingOf([])).toBeNull();
		expect(pickupTrackingOf(null)).toBeNull();
	});
	it('계정 키 셋 — 회수 · 재고는 id · custCode · apiKey 만', () => {
		expect(ebutAccountReady({ id: 'a', custCode: 'b', apiKey: 'c' })).toBe(true);
		expect(ebutAccountReady({ id: 'a', custCode: 'b', apiKey: ' ' })).toBe(false);
		expect(ebutStockReady).toBe(ebutAccountReady);
	});
});

describe('크론 — 회수 신청', () => {
	it('꺼져 있으면 아무것도 하지 않는다', async () => {
		const f = fake({ ready: false, groups: [G1] });
		expect(await runPickupRequests(f.deps)).toEqual({ skipped: 'disabled', groups: 0, requested: 0, failed: [] });
		expect(f.calls).toEqual([]);
	});
	it('대상 없음', async () => {
		const f = fake({});
		expect(await runPickupRequests(f.deps)).toEqual({ groups: 0, requested: 0, failed: [] });
		expect(f.calls.map((c) => c.args)).toEqual([{ p_code: null, p_limit: 20 }]);
	});
	it('성공 — 묶음마다 이벗 한 번 · 접수 코드 기록', async () => {
		const f = fake({ groups: [G1, G2] });
		expect(await runPickupRequests(f.deps)).toEqual({ groups: 2, requested: 3, failed: [] });
		expect(f.ebut).toEqual(['takeback:111100001111', 'takeback:222200002222']);
		expect(f.records()).toEqual([
			{ p_codes: ['rq2001', 'rq2002'], p_ok: true, p_pickup_code: 'RP-111100001111', p_reason: null },
			{ p_codes: ['rq2003'], p_ok: true, p_pickup_code: 'RP-222200002222', p_reason: null }
		]);
	});
	it('접수 코드 없는 성공도 접수됨', async () => {
		const f = fake({ groups: [G2], takeback: () => ({ status: 'ok' }) });
		expect((await runPickupRequests(f.deps)).requested).toBe(1);
		expect(f.records()[0]).toMatchObject({ p_ok: true, p_pickup_code: null });
	});
	it('실패 — HTTP · status not ok · 시간 초과는 이유를 남기고 다시 시도하지 않는다(다른 묶음은 계속)', async () => {
		const f = fake({
			groups: [G1, G2],
			takeback: (t) => {
				if (t === G1.tracking_no) throw new Error('ebut exprtakeback HTTP 500');
				throw named('EbutStatusNotOkError', 'ebut exprtakeback status {"status":"fail","msg":"이미 접수된 송장"}');
			}
		});
		expect(await runPickupRequests(f.deps)).toEqual({ groups: 2, requested: 0, failed: ['rq2001', 'rq2002', 'rq2003'] });
		expect(f.ebut).toHaveLength(2);
		expect(f.records()).toEqual([
			{ p_codes: ['rq2001', 'rq2002'], p_ok: false, p_pickup_code: null, p_reason: '이벗 서버 오류(HTTP 500)' },
			{ p_codes: ['rq2003'], p_ok: false, p_pickup_code: null, p_reason: '이벗이 실패로 응답했어요(status 가 ok 아님)' }
		]);
		// 이유에는 이벗 응답 본문이 들어가지 않는다
		expect(JSON.stringify(f.records())).not.toContain('이미 접수된 송장');
	});
	it('시간 초과 · 모르는 오류', async () => {
		const f = fake({ groups: [G1, G2], takeback: (t) => { throw t === G1.tracking_no ? named('TimeoutError') : new Error('boom'); } });
		await runPickupRequests(f.deps);
		expect(f.records().map((r) => r.p_reason)).toEqual(['이벗 응답이 늦어 끊겼어요(20초)', '회수 신청 중 오류가 났어요']);
	});
	it('이벗은 받았는데 기록 실패 — 실패로 세고 CRITICAL 로그(접수 코드 남김)', async () => {
		const f = fake({ groups: [G2], recordFails: true });
		expect(await runPickupRequests(f.deps)).toEqual({ groups: 1, requested: 0, failed: ['rq2003'] });
		expect(f.logs.some((l) => l.includes('CRITICAL') && l.includes('RP-222200002222'))).toBe(true);
	});
	it('시작 RPC 오류는 던진다', async () => {
		const f = fake({});
		f.deps.rpc = async () => ({ data: null, error: { message: 'db down' } });
		await expect(runPickupRequests(f.deps)).rejects.toThrow('myr_app_claim_pickup_begin failed');
	});
});

describe('운영 대행 승인 직후 · [회수 다시 신청] — 바로 신청', () => {
	it('거부 코드는 서버 값 그대로(NOT_PENDING · BUSY · NOT_FOUND)', async () => {
		for (const code of ['NOT_PENDING', 'BUSY', 'NOT_FOUND']) {
			const f = fake({ begin: { ok: false, code } });
			expect(await requestPickupNow(f.deps, 'rq2001')).toEqual({ ok: false, code });
			expect(f.ebut).toEqual([]);
		}
	});
	it('꺼져 있으면 EBUT_DISABLED', async () => {
		expect(await requestPickupNow(fake({ ready: false }).deps, 'rq2001')).toEqual({ ok: false, code: 'EBUT_DISABLED' });
	});
	it('성공 — 그 묶음 전부', async () => {
		const f = fake({ begin: { ok: true, groups: [G1] } });
		expect(await requestPickupNow(f.deps, 'rq2002')).toEqual({ ok: true, requested: true, codes: ['rq2001', 'rq2002'] });
		expect(f.calls[0].args).toEqual({ p_code: 'rq2002', p_limit: 1 });
	});
	it('다시 실패 — 이유를 돌려준다', async () => {
		const f = fake({ begin: { ok: true, groups: [G1] }, takeback: () => { throw new Error('ebut exprtakeback HTTP 502'); } });
		expect(await requestPickupNow(f.deps, 'rq2001')).toEqual({ ok: true, requested: false, codes: ['rq2001', 'rq2002'], reason: '이벗 서버 오류(HTTP 502)' });
	});
	it('운영 콘솔이 부르면 결과 기록에 운영자(운영 처리 기록 · 0143) — 성공 · 실패 둘 다 · 크론과 운영자 없는 호출은 넘기지 않는다', async () => {
		const ok = fake({ begin: { ok: true, groups: [G1] } });
		await requestPickupNow(ok.deps, 'rq2001', 'admin-1');
		expect(ok.records()).toEqual([{ p_codes: ['rq2001', 'rq2002'], p_ok: true, p_pickup_code: 'RP-111100001111', p_reason: null, p_admin: 'admin-1' }]);
		const bad = fake({ begin: { ok: true, groups: [G1] }, takeback: () => { throw new Error('ebut exprtakeback HTTP 502'); } });
		await requestPickupNow(bad.deps, 'rq2001', 'admin-1');
		expect(bad.records()[0]).toMatchObject({ p_ok: false, p_admin: 'admin-1' });
		const plain = fake({ begin: { ok: true, groups: [G1] } });
		await requestPickupNow(plain.deps, 'rq2001');
		expect(plain.records()[0]).not.toHaveProperty('p_admin');
		const cron = fake({ groups: [G1] });
		await runPickupRequests(cron.deps);
		expect(cron.records()[0]).not.toHaveProperty('p_admin');
	});
});

describe('매일 10시 — 회수 운송장', () => {
	it('꺼져 있으면 아무것도 하지 않는다', async () => {
		const f = fake({ ready: false, sync: [G1] });
		expect(await runPickupSync(f.deps)).toEqual({ skipped: 'disabled', checked: 0, assigned: 0, waiting: 0, failed: 0 });
		expect(f.calls).toEqual([]);
	});
	it('운송장 있음 · 아직 없음 · 이벗 실패 · 기록 거절 — 실패는 기록 없이 다음 날', async () => {
		const G3 = { tracking_no: '333300003333', codes: ['rq2004'] };
		const G4 = { tracking_no: '444400004444', codes: ['rq2005'] };
		const f = fake({
			sync: [G1, G2, G3, G4],
			trackingFails: (codes) => codes[0] === 'rq2005',
			status: (t) => {
				if (t === G1.tracking_no) return [{ invcExprNo: '5612-3377-0941' }];
				if (t === G2.tracking_no) return [];
				if (t === G3.tracking_no) throw new Error('ebut exprtbstatus HTTP 500');
				return [{ invcExprNo: 'abc' }];
			}
		});
		expect(await runPickupSync(f.deps)).toEqual({ checked: 4, assigned: 1, waiting: 1, failed: 2 });
		expect(f.calls.filter((c) => c.fn === 'myr_app_claim_pickup_tracking').map((c) => c.args)).toEqual([
			{ p_codes: ['rq2001', 'rq2002'], p_tracking_no: '5612-3377-0941' },
			{ p_codes: ['rq2005'], p_tracking_no: 'abc' }
		]);
		expect(f.calls.some((c) => c.fn === 'myr_app_claim_pickup_record')).toBe(false);
	});
});
