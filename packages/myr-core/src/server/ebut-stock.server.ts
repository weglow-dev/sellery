/**
 * 이벗 재고(0139 · 서버 전용) — 순수 흐름(ebut-stock-run.ts)에 DB(service role RPC) · 이벗(stockstatus)을 연결한다.
 * 부르는 곳: myr-shop 크론 /api/cron/ebut-stock(5분) · 운영 콘솔 상품 [이벗 상품코드] 저장 · 승인(코드 확인).
 * 이벗 호출은 이 패키지 함수 한 곳(결정 12 — 콘솔은 같은 함수를 서버에서 부른다). 계정 키(EBUT_ID · EBUT_CUST_CODE · EBUT_API_KEY)가 없으면 아무것도 하지 않는다.
 */
import { checkStockCode, runStockSync, type StockCodeCheck, type StockDeps, type StockSyncRun } from '../ebut-stock-run';
import { admin } from './admin.server';
import { ebutStockConfigured, ebutStockStatus } from './ebut.server';

export type { StockCodeCheck, StockSyncRun } from '../ebut-stock-run';

function deps(): StockDeps {
	return {
		rpc: async (fn, args) => {
			const { data, error } = await admin().rpc(fn, args);
			return { data, error: error ? { message: error.message } : null };
		},
		ready: ebutStockConfigured(),
		fetchStock: ebutStockStatus,
		log: (m) => console.error(m)
	};
}

/** 5분 크론 */
export const runEbutStockSync = (): Promise<StockSyncRun> => runStockSync(deps());
/** 운영 콘솔 — 이벗 상품코드를 넣는 순간 */
export const checkEbutStockCode = (code: string): Promise<StockCodeCheck> => checkStockCode(deps(), code);
