/**
 * 교환 · 환불 이벗 회수 흐름(0142 · docs/myr-admin-plan.md §6 1 · 2 · 4) — 순수(DB · 이벗은 인자로 받는다 · src/test/ebut-pickup-run.test.ts).
 * 바인허브와 같은 순서:
 *   runPickupRequests()   샵 크론(5분) — 회수가 필요한 승인된 요청(신청할 차례)을 묶음 · 원 송장별로 `exprtakeback` 한 번 → 접수 코드 기록 · 실패 기록
 *                         (바인허브 OrderItemRequestController 회수신청 · 같은 송장 요청은 한 번에 · 실패하면 다시 시도하지 않고 운영이 다시 신청)
 *   requestPickupNow(code) 운영 대행 승인 직후 · [회수 다시 신청] — 그 요청의 묶음을 크론을 기다리지 않고 바로(7b 운영 콘솔에서 부른다)
 *   runPickupSync()       매일 오전 10시 — 접수된 요청의 원 송장으로 `exprtbstatus` → data[0].invcExprNo 가 있으면 회수 운송장 기록
 *                         (바인허브 Jobs/AssignPickupReturnNumber — 실패 · 아직 없음은 기록 없이 다음 날 다시)
 * 무엇이 신청할 차례인가 · 묶음 · 잠금 · 운송장 형식은 전부 DB(myr_claim_pickup_state · myr_claim_pickup_startable · 백엔드 원칙 1).
 */
import { parsePickupGroups, pickupCodeOf, pickupTrackingOf, type PickupGroup } from './ebut';
import { ebutFailReason } from './ebut-run';

export type PickupRpc = (fn: string, args: Record<string, unknown>) => Promise<{ data: unknown; error: { message: string } | null }>;
export type PickupDeps = {
	rpc: PickupRpc;
	/** 계정 키 셋이 있나(ebutAccountReady) */
	ready: boolean;
	/** exprtakeback — 응답 전체(rpickCode) · 실패면 throw */
	takeback: (trackingNo: string) => Promise<Record<string, unknown>>;
	/** exprtbstatus — data 배열 · 실패면 throw */
	status: (trackingNo: string) => Promise<unknown[]>;
	log?: (msg: string) => void;
};

type GroupResult = { ok: boolean; reason?: string };

/** 한 묶음 — 이벗에 한 번 신청하고 결과를 기록한다(실패 이유는 오류 종류만 · 응답 본문은 넣지 않는다) */
/** adminId = 운영 콘솔 세션 운영자(대행 승인 직후 · [회수 다시 신청]) — 있으면 결과 기록 RPC 가 운영 처리 기록을 남긴다(0143) · 크론은 없음 */
async function requestGroup(deps: PickupDeps, g: PickupGroup, adminId: string | null = null): Promise<GroupResult> {
	const admin = adminId ? { p_admin: adminId } : {};
	let res: Record<string, unknown>;
	try {
		res = await deps.takeback(g.trackingNo);
	} catch (e) {
		deps.log?.(`[ebut] pickup ${g.codes.join(',')} failed: ${e instanceof Error ? e.message : e}`);
		const reason = ebutFailReason('pickup', e);
		const { data, error } = await deps.rpc('myr_app_claim_pickup_record', { p_codes: g.codes, p_ok: false, p_pickup_code: null, p_reason: reason, ...admin });
		if (error || !(data as { ok?: boolean })?.ok) deps.log?.(`[ebut] pickup fail record ${g.codes.join(',')} failed: ${error?.message ?? JSON.stringify(data)}`);
		return { ok: false, reason };
	}
	const { data, error } = await deps.rpc('myr_app_claim_pickup_record', { p_codes: g.codes, p_ok: true, p_pickup_code: pickupCodeOf(res), p_reason: null, ...admin });
	if (error || !(data as { ok?: boolean })?.ok) {
		// 이벗은 받았는데 기록이 실패 — 10분 뒤 다시 잡혀 이벗이 "이미 접수"로 거절하면 회수 신청 실패로 보인다(운영이 이벗 관리자에서 확인)
		deps.log?.(`[ebut] CRITICAL pickup accepted but record failed ${g.codes.join(',')} rpickCode=${pickupCodeOf(res) ?? '-'}: ${error?.message ?? JSON.stringify(data)}`);
		return { ok: false, reason: ebutFailReason('pickup', new Error('myr_app_claim_pickup_record failed')) };
	}
	return { ok: true };
}

export type PickupRun = { skipped?: 'disabled'; groups: number; requested: number; failed: string[] };

/** 크론 — 신청할 차례인 요청(오래 기다린 묶음부터 20묶음) */
export async function runPickupRequests(deps: PickupDeps, limit = 20): Promise<PickupRun> {
	if (!deps.ready) return { skipped: 'disabled', groups: 0, requested: 0, failed: [] };
	const { data, error } = await deps.rpc('myr_app_claim_pickup_begin', { p_code: null, p_limit: limit });
	if (error) throw new Error(`myr_app_claim_pickup_begin failed: ${error.message}`);
	const groups = parsePickupGroups((data as { groups?: unknown } | null)?.groups);
	let requested = 0;
	const failed: string[] = [];
	for (const g of groups) {
		const r = await requestGroup(deps, g);
		if (r.ok) requested += g.codes.length;
		else failed.push(...g.codes);
	}
	return { groups: groups.length, requested, failed };
}

export type PickupNow = { ok: true; requested: boolean; codes: string[]; reason?: string } | { ok: false; code: string };

/** 운영 대행 승인 직후 · [회수 다시 신청] — 그 요청이 아직 접수 전(신청할 차례 · 실패)일 때만(거부 코드는 서버: NOT_FOUND · NOT_PENDING · BUSY) · adminId = 세션 운영자(운영 처리 기록) */
export async function requestPickupNow(deps: PickupDeps, code: string, adminId: string | null = null): Promise<PickupNow> {
	if (!deps.ready) return { ok: false, code: 'EBUT_DISABLED' };
	const { data, error } = await deps.rpc('myr_app_claim_pickup_begin', { p_code: code, p_limit: 1 });
	if (error) return { ok: false, code: 'DB_ERROR' };
	const r = (data ?? {}) as { ok?: boolean; code?: string; groups?: unknown };
	if (r.ok !== true) return { ok: false, code: typeof r.code === 'string' ? r.code : 'DB_ERROR' };
	const groups = parsePickupGroups(r.groups);
	const codes = groups.flatMap((g) => g.codes);
	let reason: string | undefined;
	let requested = groups.length > 0;
	for (const g of groups) {
		const out = await requestGroup(deps, g, adminId);
		if (!out.ok) {
			requested = false;
			reason = out.reason;
		}
	}
	return { ok: true, requested, codes, ...(reason ? { reason } : {}) };
}

export type PickupSyncRun = { skipped?: 'disabled'; checked: number; assigned: number; waiting: number; failed: number };

/** 매일 오전 10시 — 접수된 요청의 회수 운송장 */
export async function runPickupSync(deps: PickupDeps): Promise<PickupSyncRun> {
	if (!deps.ready) return { skipped: 'disabled', checked: 0, assigned: 0, waiting: 0, failed: 0 };
	const { data, error } = await deps.rpc('myr_app_claim_pickup_sync_candidates', {});
	if (error) throw new Error(`myr_app_claim_pickup_sync_candidates failed: ${error.message}`);
	const groups = parsePickupGroups(data);
	let assigned = 0;
	let waiting = 0;
	let failed = 0;
	for (const g of groups) {
		try {
			const tracking = pickupTrackingOf(await deps.status(g.trackingNo));
			if (!tracking) {
				waiting++;
				continue;
			}
			const { data: r, error: e } = await deps.rpc('myr_app_claim_pickup_tracking', { p_codes: g.codes, p_tracking_no: tracking });
			if (e || !(r as { ok?: boolean })?.ok) throw new Error(`myr_app_claim_pickup_tracking ${g.codes.join(',')}: ${e?.message ?? JSON.stringify(r)}`);
			assigned++;
		} catch (err) {
			// 바인허브와 같다 — 기록 없이 다음 날 다시
			deps.log?.(`[ebut] pickup sync ${g.codes.join(',')} failed: ${err instanceof Error ? err.message : err}`);
			failed++;
		}
	}
	return { checked: groups.length, assigned, waiting, failed };
}
