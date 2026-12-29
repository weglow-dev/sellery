/**
 * 교환 · 환불 이벗 회수(0142 · 서버 전용) — 순수 흐름(ebut-pickup-run.ts)에 DB(service role RPC) · 이벗(exprtakeback · exprtbstatus)을 연결한다.
 * 부르는 곳: myr-shop 크론 /api/cron/ebut-pickup(5분 · 크리에이터 승인 뒤 신청) · /api/cron/ebut-pickup-sync(매일 10시 · 회수 운송장) · 운영 콘솔 대행 승인 직후 · [회수 다시 신청](7b · 바로).
 * 이벗 계정 키(EBUT_ID · EBUT_CUST_CODE · EBUT_API_KEY)가 없으면 아무것도 하지 않는다.
 */
import { requestPickupNow, runPickupRequests, runPickupSync, type PickupDeps, type PickupNow, type PickupRun, type PickupSyncRun } from '../ebut-pickup-run';
import { admin } from './admin.server';
import { ebutAccountConfigured, ebutTakeback, ebutTakebackStatus } from './ebut.server';

export type { PickupNow, PickupRun, PickupSyncRun } from '../ebut-pickup-run';

function deps(): PickupDeps {
	return {
		rpc: async (fn, args) => {
			const { data, error } = await admin().rpc(fn, args);
			return { data, error: error ? { message: error.message } : null };
		},
		ready: ebutAccountConfigured(),
		takeback: ebutTakeback,
		status: ebutTakebackStatus,
		log: (m) => console.error(m)
	};
}

/** 5분 크론 — 승인된 요청의 회수 신청 */
export const runClaimPickups = (): Promise<PickupRun> => runPickupRequests(deps());
/** 운영 대행 승인 직후 · [회수 다시 신청] — 크론을 기다리지 않고 바로 */
export const requestClaimPickup = (code: string, adminId: string | null = null): Promise<PickupNow> => requestPickupNow(deps(), code.trim().toLowerCase(), adminId);
/** 매일 오전 10시 — 회수 운송장 */
export const runClaimPickupSync = (): Promise<PickupSyncRun> => runPickupSync(deps());
