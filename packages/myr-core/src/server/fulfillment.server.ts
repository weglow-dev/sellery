/**
 * 발주 · 송장 수집(0077 · 0138 · docs/myr.md §6.8 E2 · E3) — 순수 흐름(ebut-run.ts)에 DB(service role RPC) · 이벗 · 메일을 연결한다.
 *   runEbutPrepare()        평일 11시 크론 — 오늘 11시(KST) 전 결제 주문의 결제완료 줄(마감 시각은 서버 0118 myr_prepare_cutoff) → 이벗 등록 → 성공한 줄만 배송준비중 · 주문 단위 3회 재시도
 *   runEbutShipSync()       매일 18시 크론 — 이벗에 등록된 배송준비중 · 배송중 줄 → 송장 · 배송완료 · 새 송장이면 고객 배송 시작 메일 → 남은 배송준비중 지연 표시
 *   두 크론 모두 3번 다 실패한 주문은 실패 기록(0138)을 남긴다 → 운영 콘솔 "이벗 발주 실패"(홈 · 메뉴 배지 · 목록 · 상세)
 *   교환 재발송(0144)도 두 크론이 이어서 한다 — 11시 ordGbn 2 발주 · 18시 재발송 운송장 · 교환 상품 출발 메일 · 배송 완료(91 · 10일)면 교환 완료
 *   (운영 수동 배송준비중 전환 prepareManually · 스크립트 `myr-ops.mjs prepare` 는 0144 에서 지웠다 — 이벗 발주 크론이 대신한다)
 * 이벗 키가 없으면 두 크론은 아무것도 하지 않고 { skipped: 'disabled' } — 판정 · 상태 전이는 전부 DB RPC(백엔드 원칙 1).
 */
import { claimFromJson } from '../claim-rules';
import { runPrepare, runShipSync, type EbutRunDeps, type PrepareRun, type ShipSyncRun } from '../ebut-run';
import { admin } from './admin.server';
import { ebutConfig, ebutOrderStatus, ebutRegisterOrders } from './ebut.server';
import { notifyClaimReshipped, notifyOrderShipped } from './mail-events.server';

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
		notifyReshipped: async (request) => {
			const claim = claimFromJson(request);
			return claim ? notifyClaimReshipped(claim) : null;
		},
		log: (m) => console.error(m)
	};
}

export const runEbutPrepare = (): Promise<PrepareRun> => runPrepare(deps());
export const runEbutShipSync = (): Promise<ShipSyncRun> => runShipSync(deps());
