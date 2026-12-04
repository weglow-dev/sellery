/**
 * 발주 · 송장 수집(0077 · 0138 · docs/myr.md §6.8 E2 · E3) — 순수 흐름(ebut-run.ts)에 DB(service role RPC) · 이벗 · 메일을 연결한다.
 *   runEbutPrepare()        평일 11시 크론 — 오늘 11시(KST) 전 결제 주문의 결제완료 줄(마감 시각은 서버 0118 myr_prepare_cutoff) → 이벗 등록 → 성공한 줄만 배송준비중 · 주문 단위 3회 재시도
 *   runEbutShipSync()       매일 18시 크론 — 이벗에 등록된 배송준비중 · 배송중 줄 → 송장 · 배송완료 · 새 송장이면 고객 배송 시작 메일 → 남은 배송준비중 지연 표시
 *   두 크론 모두 3번 다 실패한 주문은 실패 기록(0138)을 남긴다 → 운영 콘솔 "이벗 발주 실패"(홈 · 메뉴 배지 · 목록 · 상세)
 *   prepareManually(cutoff, dryRun)   이벗 연동 전 운영 수동 전환(운영 스크립트 `myr-ops.mjs prepare`) — 같은 대상 함수 · 이벗 등록 시각 없이
 * 이벗 키가 없으면 두 크론은 아무것도 하지 않고 { skipped: 'disabled' } — 판정 · 상태 전이는 전부 DB RPC(백엔드 원칙 1).
 */
import { parsePrepareLines, type PrepareLine } from '../ebut';
import { runPrepare, runShipSync, type EbutRunDeps, type PrepareRun, type ShipSyncRun } from '../ebut-run';
import { admin } from './admin.server';
import { ebutConfig, ebutOrderStatus, ebutRegisterOrders } from './ebut.server';
import { notifyOrderShipped } from './mail-events.server';

export type { PrepareRun, ShipSyncRun } from '../ebut-run';

function deps(): EbutRunDeps {
	return {
		rpc: async (fn, args) => {
			const { data, error } = await admin().rpc(fn, args);
			return { data, error: error ? { message: error.message } : null };
		},
		cfg: ebutConfig(),
		register: ebutRegisterOrders,
		status: ebutOrderStatus,
		notifyShipped: notifyOrderShipped,
		log: (m) => console.error(m)
	};
}

export const runEbutPrepare = (): Promise<PrepareRun> => runPrepare(deps());
export const runEbutShipSync = (): Promise<ShipSyncRun> => runShipSync(deps());

/** cutoff = 운영이 고른 시각(수동 발주) */
async function prepareCandidates(cutoff: Date): Promise<PrepareLine[]> {
	const { data, error } = await admin().rpc('myr_app_admin_prepare_candidates', { p_cutoff: cutoff.toISOString() });
	if (error) throw new Error(`myr_app_admin_prepare_candidates failed: ${error.message}`);
	return parsePrepareLines(data);
}

async function markPrepared(itemIds: string[], ebut: boolean): Promise<{ count: number; orders: string[] }> {
	if (!itemIds.length) return { count: 0, orders: [] };
	const { data, error } = await admin().rpc('myr_app_admin_mark_prepared', { p_item_ids: itemIds, p_ebut: ebut });
	if (error) throw new Error(`myr_app_admin_mark_prepared failed: ${error.message}`);
	const r = (data ?? {}) as { count?: number; orders?: string[] };
	return { count: r.count ?? 0, orders: Array.isArray(r.orders) ? r.orders : [] };
}

export type ManualPrepare = { dryRun: boolean; lines: PrepareLine[]; count: number; orders: string[] };

/** 이벗 연동 전 — 운영팀이 물류센터에 주문을 넘길 때 "지금 결제완료인 줄 → 배송준비중". dryRun 이면 대상만 돌려준다(CSV) */
export async function prepareManually(cutoff: Date, dryRun: boolean): Promise<ManualPrepare> {
	const lines = await prepareCandidates(cutoff);
	if (dryRun) return { dryRun, lines, count: 0, orders: [...new Set(lines.map((l) => l.orderCode))] };
	const r = await markPrepared(
		lines.map((l) => l.itemId),
		false
	);
	return { dryRun, lines, count: r.count, orders: r.orders };
}
