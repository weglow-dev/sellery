/**
 * 이벗 재고 가져오기(0139 · docs/myr-admin-plan.md 열린 결정 16 "재고 연동 방식") — 순수(DB · 이벗은 인자로 받는다 · src/test/ebut-stock-run.test.ts).
 * 바인허브 `EbutStockService` 는 이벗 재고를 5분 캐시로 가져온다 — MYR 은 서버리스라 샵 크론(5분)이 가져와 DB(myr_ebut_stock)에 넣는다.
 *   runStockSync()      크론 — 가져와서 통째로 저장 · 실패하면 저장하지 않는다(마지막 성공 값이 남는다) · 빈 목록도 저장하지 않는다(서버 EMPTY)
 *   checkStockCode()    운영 콘솔이 이벗 상품코드를 넣는 순간 — 이벗에 한 번 물어 코드가 있나 · 재고 몇 개인가(가져온 목록은 그대로 저장)
 * 판매 가능 재고(이벗 재고 − 안 나간 수량)는 DB 가 정한다(myr_product_left · 백엔드 원칙 1).
 */
import { parseEbutStock, type EbutStockRow } from './ebut';

export type StockRpc = (fn: string, args: Record<string, unknown>) => Promise<{ data: unknown; error: { message: string } | null }>;
export type StockDeps = {
	rpc: StockRpc;
	/** 계정 키 셋이 있나(ebutStockReady) */
	ready: boolean;
	/** stockstatus 의 data — 실패면 throw */
	fetchStock: (timeoutMs: number) => Promise<unknown[]>;
	log?: (msg: string) => void;
};

/** 크론은 바인허브처럼 넉넉히 · 운영 콘솔 창은 짧게(창이 오래 멈추지 않게 — 못 받으면 "응답이 늦어지고 있어요") */
export const STOCK_TIMEOUT_CRON = 20_000;
export const STOCK_TIMEOUT_CHECK = 8_000;

type SaveResult = { ok: boolean; code?: string; codes?: number; check?: { found: boolean; qty: number | null } };
/** 저장 — code 를 주면 서버가 저장한 표에서 그 코드가 있나 · 재고를 돌려준다(0139 · 코드 정리 · 있나는 DB 한 곳) */
async function save(deps: StockDeps, rows: EbutStockRow[], code: string | null = null): Promise<SaveResult> {
	const { data, error } = await deps.rpc('myr_app_ebut_stock_save', { p_rows: rows, p_code: code });
	if (error) return { ok: false, code: 'DB_ERROR' };
	return (data ?? { ok: false, code: 'DB_ERROR' }) as SaveResult;
}

export type StockSyncRun = { skipped?: 'disabled'; ok: boolean; code?: string; codes: number };

export async function runStockSync(deps: StockDeps): Promise<StockSyncRun> {
	if (!deps.ready) return { skipped: 'disabled', ok: true, codes: 0 };
	let rows: EbutStockRow[];
	try {
		rows = parseEbutStock(await deps.fetchStock(STOCK_TIMEOUT_CRON));
	} catch (e) {
		deps.log?.(`[ebut] stock fetch failed: ${e instanceof Error ? e.message : e}`);
		return { ok: false, code: 'FETCH_FAILED', codes: 0 };
	}
	const r = await save(deps, rows);
	if (!r.ok) deps.log?.(`[ebut] stock save ${r.code}`);
	return r.ok ? { ok: true, codes: r.codes ?? rows.length } : { ok: false, code: r.code ?? 'DB_ERROR', codes: 0 };
}

/** 코드 확인 결과 — off(키 없음 · 안내 없음) · found(재고 N) · missing(이벗에 없는 코드 — 저장하지 않는다) · slow(응답 없음 — 저장하고 5분마다 다시) */
export type StockCodeCheck = { state: 'off' } | { state: 'found'; qty: number } | { state: 'missing' } | { state: 'slow' };

export async function checkStockCode(deps: StockDeps, code: string): Promise<StockCodeCheck> {
	if (!deps.ready) return { state: 'off' };
	let rows: EbutStockRow[];
	try {
		rows = parseEbutStock(await deps.fetchStock(STOCK_TIMEOUT_CHECK));
	} catch (e) {
		deps.log?.(`[ebut] stock check failed: ${e instanceof Error ? e.message : e}`);
		return { state: 'slow' };
	}
	// 받은 목록을 저장하고 그 표에서 코드를 찾는다(서버) — 승인 · 코드 저장 직후 샵 재고가 맞게 보인다.
	// 저장이 안 되면(빈 목록 · DB 오류) 있나를 확인할 수 없으니 "응답이 늦어지고 있어요"와 같게(저장은 막지 않는다)
	const r = await save(deps, rows, code);
	if (!r.ok || !r.check) {
		deps.log?.(`[ebut] stock save on check ${r.code ?? 'NO_CHECK'}`);
		return { state: 'slow' };
	}
	return r.check.found ? { state: 'found', qty: r.check.qty ?? 0 } : { state: 'missing' };
}
