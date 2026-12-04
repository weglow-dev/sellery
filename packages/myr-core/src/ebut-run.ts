/**
 * 이벗 발주 · 송장 수집 흐름(0077 · 0138 · docs/myr.md §6.8 E2 · E3) — 순수(DB · 이벗 · 메일은 인자로 받는다 · src/test/ebut-run.test.ts).
 * 바인허브 OrderStatusToPreparing · OrderStatusToDeliveringOrDelivered 와 같은 순서 — 주문 단위로 3번까지 다시 시도.
 * 3번 다 실패한 주문은 실패 기록(0138 myr_app_ebut_fail_record)을 남긴다 — 운영 콘솔이 같은 판정(myr_order_ebut_fail)으로 보여 준다.
 * 판정 · 상태 전이는 전부 DB(백엔드 원칙 1). 서버 연결은 server/fulfillment.server.ts.
 * 테스트는 바인허브처럼 이벗 호출을 가짜 응답으로 바꿔 성공 · 일부 줄 실패 · HTTP 오류 · status not ok · 대상 없음을 덮는다(Http::fake 와 같은 방식).
 */
import { buildOrderList, groupByOrder, lineUpdatesFromStatus, parsePrepareLines, parseSyncLines, registeredItemIds, type EbutConfig, type EbutOrderRow, type PrepareLine, type SyncLine } from './ebut';
import { isCourier } from './ship-rules';

export const EBUT_TRIES = 3;

export type EbutRpc = (fn: string, args: Record<string, unknown>) => Promise<{ data: unknown; error: { message: string } | null }>;
export type EbutRunDeps = {
	rpc: EbutRpc;
	cfg: EbutConfig & { ready: boolean };
	/** ordercreatem — 응답 전체(result 배열로 부분 성공 판정) · 실패면 throw */
	register: (orderList: EbutOrderRow[]) => Promise<Record<string, unknown>>;
	/** orderstatus(codeType 2) — data 배열 · 실패면 throw */
	status: (codeList: { orderCodeNo: string }[]) => Promise<unknown[]>;
	/** 고객 배송 시작 메일 — 같은 주문 · 같은 송장은 한 통 */
	notifyShipped: (orderId: string, ship: { courier: string; trackingNo: string }) => Promise<{ ok?: boolean } | null | undefined>;
	log?: (msg: string) => void;
};

/* ---------------- 실패 이유(기록에 남기는 글자 · 개인정보 없음) ---------------- */

export type EbutFailKind = 'prepare' | 'sync';
/** 이벗이 일부 줄만 받지 않았을 때 */
export type EbutPartial = { rejected: number };

/** 오류 종류를 모를 때 — 일의 종류별(pickup = 교환 · 환불 회수 신청 · 0142) */
const FAIL_OTHER: Record<EbutFailKind | 'pickup', string> = { prepare: '발주 처리 중 오류가 났어요', sync: '송장 수집 중 오류가 났어요', pickup: '회수 신청 중 오류가 났어요' };

/** 실패 이유 한 줄 — 오류 종류만(이벗 응답 본문 · 받는 사람 정보는 넣지 않는다) */
export function ebutFailReason(kind: EbutFailKind | 'pickup', e: unknown): string {
	if (e && typeof e === 'object' && 'rejected' in e && typeof (e as EbutPartial).rejected === 'number') return `이벗이 ${(e as EbutPartial).rejected}줄을 받지 않았어요(응답 success 아님)`;
	const err = e instanceof Error ? e : null;
	const name = err?.name ?? '';
	const msg = err?.message ?? '';
	if (name === 'TimeoutError' || name === 'AbortError') return '이벗 응답이 늦어 끊겼어요(20초)';
	if (name === 'EbutStatusNotOkError') return '이벗이 실패로 응답했어요(status 가 ok 아님)';
	if (name === 'EbutConfigError') return '이벗 설정(EBUT_*)이 비어 있어요';
	const http = /HTTP (\d{3})/.exec(msg);
	if (http) return `이벗 서버 오류(HTTP ${http[1]})`;
	if (/^(ship_line|myr_app_)/.test(msg)) return '이벗 응답은 받았지만 DB 기록에 실패했어요';
	return FAIL_OTHER[kind];
}

type Fail = { lines: string[]; reason: string };

async function recordFails(deps: EbutRunDeps, kind: EbutFailKind, fails: Map<string, Fail>): Promise<number> {
	let n = 0;
	for (const [orderId, f] of fails) {
		const { data, error } = await deps.rpc('myr_app_ebut_fail_record', { p_order: orderId, p_kind: kind, p_items: f.lines, p_reason: f.reason, p_tries: EBUT_TRIES });
		if (error || !(data as { ok?: boolean })?.ok) deps.log?.(`[ebut] fail record ${orderId} failed: ${error?.message ?? JSON.stringify(data)}`);
		else n++;
	}
	return n;
}

/* ---------------- 11시 발주 ---------------- */

export type PrepareRun = { skipped?: 'disabled'; candidates: number; registered: number; failedOrders: string[]; recorded: number };

export async function runPrepare(deps: EbutRunDeps): Promise<PrepareRun> {
	if (!deps.cfg.ready) return { skipped: 'disabled', candidates: 0, registered: 0, failedOrders: [], recorded: 0 };
	const { data, error } = await deps.rpc('myr_app_admin_prepare_candidates', { p_cutoff: null });
	if (error) throw new Error(`myr_app_admin_prepare_candidates failed: ${error.message}`);
	const lines = parsePrepareLines(data);
	let pending = groupByOrder(lines);
	let registered = 0;
	const reasons = new Map<string, string>();
	for (let t = 1; t <= EBUT_TRIES && pending.size; t++) {
		const failed = new Map<string, PrepareLine[]>();
		for (const [orderId, orderLines] of pending) {
			try {
				const res = await deps.register(buildOrderList(orderLines, deps.cfg));
				const ok = registeredItemIds(res).filter((id) => orderLines.some((l) => l.itemId === id));
				if (ok.length) {
					const { data: m, error: me } = await deps.rpc('myr_app_admin_mark_prepared', { p_item_ids: ok, p_ebut: true });
					if (me) throw new Error(`myr_app_admin_mark_prepared failed: ${me.message}`);
					registered += (m as { count?: number })?.count ?? 0;
				}
				const left = orderLines.filter((l) => !ok.includes(l.itemId));
				if (left.length) {
					failed.set(orderId, left);
					reasons.set(orderId, ebutFailReason('prepare', { rejected: left.length }));
				}
			} catch (e) {
				deps.log?.(`[ebut] prepare order ${orderId} try ${t} failed: ${e instanceof Error ? e.message : e}`);
				failed.set(orderId, orderLines);
				reasons.set(orderId, ebutFailReason('prepare', e));
			}
		}
		pending = failed;
	}
	const fails = new Map<string, Fail>([...pending].map(([id, ls]) => [id, { lines: ls.map((l) => l.itemId), reason: reasons.get(id) ?? ebutFailReason('prepare', null) }]));
	const failedOrders = [...pending.values()].map((ls) => ls[0]?.orderCode ?? '');
	if (failedOrders.length) deps.log?.(`[ebut] CRITICAL 결제완료 > 배송준비중 실패:\n${failedOrders.join('\n')}`);
	const recorded = await recordFails(deps, 'prepare', fails);
	return { candidates: lines.length, registered, failedOrders, recorded };
}

/* ---------------- 18시 송장 수집 ---------------- */

export type ShipSyncRun = { skipped?: 'disabled'; checked: number; shipped: number; delivered: number; mailed: number; delayed: number; failedOrders: string[]; recorded: number };

export async function runShipSync(deps: EbutRunDeps): Promise<ShipSyncRun> {
	if (!deps.cfg.ready) return { skipped: 'disabled', checked: 0, shipped: 0, delivered: 0, mailed: 0, delayed: 0, failedOrders: [], recorded: 0 };
	const { data, error } = await deps.rpc('myr_app_admin_ship_sync_candidates', {});
	if (error) throw new Error(`myr_app_admin_ship_sync_candidates failed: ${error.message}`);
	const all = parseSyncLines(data);
	const courier = deps.cfg.courier && isCourier(deps.cfg.courier) ? deps.cfg.courier : null;
	let pending = groupByOrder(all);
	let shipped = 0;
	let delivered = 0;
	let mailed = 0;
	const mailedKeys = new Set<string>();
	const reasons = new Map<string, string>();
	for (let t = 1; t <= EBUT_TRIES && pending.size; t++) {
		const failed = new Map<string, SyncLine[]>();
		for (const [orderId, lines] of pending) {
			try {
				const status = await deps.status(lines.map((l) => ({ orderCodeNo: l.itemId })));
				for (const u of lineUpdatesFromStatus(status, lines)) {
					const { data: r, error: e } = await deps.rpc('myr_app_admin_ship_line', { p_item_id: u.itemId, p_courier: courier, p_tracking_no: u.trackingNo, p_delivered: u.delivered });
					if (e || !(r as { ok?: boolean })?.ok) throw new Error(`ship_line ${u.itemId}: ${e?.message ?? JSON.stringify(r)}`);
					// 배송 완료는 서버가 정한다 — 택배사 완료(u.delivered) 또는 발송 10일 지남(0118 myr_line_auto_delivered) · 응답 delivered
					const res = r as { newly_shipped?: boolean; delivered?: boolean; order_id: string; tracking_no: string };
					if (res.delivered) delivered++;
					if (res.newly_shipped) {
						shipped++;
						// 같은 주문 · 같은 송장(한 박스)은 메일 한 통
						const key = `${res.order_id}:${res.tracking_no}`;
						if (!mailedKeys.has(key)) {
							mailedKeys.add(key);
							if ((await deps.notifyShipped(res.order_id, { courier: courier ?? '택배', trackingNo: res.tracking_no }))?.ok) mailed++;
						}
					}
				}
				// 조회에 성공했다(송장이 아직 없어도) — 지난 송장 수집 실패가 풀린다(0138 myr_line_ebut_checked_since)
				const { error: ce } = await deps.rpc('myr_app_admin_ebut_checked', { p_item_ids: lines.map((l) => l.itemId) });
				if (ce) throw new Error(`myr_app_admin_ebut_checked failed: ${ce.message}`);
			} catch (e) {
				deps.log?.(`[ebut] ship sync order ${orderId} try ${t} failed: ${e instanceof Error ? e.message : e}`);
				failed.set(orderId, lines);
				reasons.set(orderId, ebutFailReason('sync', e));
			}
		}
		pending = failed;
	}
	const failedOrders = [...pending.keys()];
	if (failedOrders.length) deps.log?.(`[ebut] CRITICAL 배송준비중/배송중 > 배송중/배송완료 실패:\n${failedOrders.join('\n')}`);
	// 실패 기록 — 화면에는 송장 전(배송준비중) 줄만 실패로 보인다(서버 판정 myr_ebut_fail_line_open)
	const fails = new Map<string, Fail>([...pending].map(([id, ls]) => [id, { lines: ls.map((l) => l.itemId), reason: reasons.get(id) ?? ebutFailReason('sync', null) }]));
	const recorded = await recordFails(deps, 'sync', fails);
	// 바인허브와 같다 — 송장 수집이 끝난 뒤에도 배송준비중인 줄은 지연
	const { data: d, error: de } = await deps.rpc('myr_app_admin_mark_delayed', {});
	if (de) deps.log?.(`[ebut] mark_delayed failed: ${de.message}`);
	return { checked: all.length, shipped, delivered, mailed, delayed: typeof d === 'number' ? d : 0, failedOrders, recorded };
}
