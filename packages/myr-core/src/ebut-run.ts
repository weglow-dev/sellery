/**
 * 이벗 발주 · 송장 수집 흐름(0077 · 0138 · docs/myr.md §6.8 E2 · E3) — 순수(DB · 이벗 · 메일은 인자로 받는다 · src/test/ebut-run.test.ts).
 * 바인허브 OrderStatusToPreparing · OrderStatusToDeliveringOrDelivered 와 같은 순서 — 주문 단위로 3번까지 다시 시도.
 * 3번 다 실패한 주문은 실패 기록(0138 myr_app_ebut_fail_record)을 남긴다 — 운영 콘솔이 같은 판정(myr_order_ebut_fail)으로 보여 준다.
 * 교환 재발송(0144)도 같은 두 크론이 이어서 한다 — 11시 교환할 차례인 요청을 ordGbn 2 로 등록(줄 번호 = 요청 id · 3번 실패하면 요청에 실패 기록 → 다음 평일 11시에 다시) ·
 *   18시 재발송 운송장 → 새 송장이면 고객 메일 · 택배사 배송 완료(91) 또는 발송 10일이면 교환 완료(서버 myr_app_claim_reship_ship) → 발송 10일 지난 직접 입력 송장도 완료.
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
	/** 고객 교환 상품 출발 메일(0144) — 서버가 돌려준 요청 응답(myr_refund_request_json) 그대로 */
	notifyReshipped: (request: unknown) => Promise<{ ok?: boolean } | null | undefined>;
	log?: (msg: string) => void;
};

/* ---------------- 실패 이유(기록에 남기는 글자 · 개인정보 없음) ---------------- */

export type EbutFailKind = 'prepare' | 'sync';
/** 이벗이 일부 줄만 받지 않았을 때 */
export type EbutPartial = { rejected: number };

/** 오류 종류를 모를 때 — 일의 종류별(pickup = 교환 · 환불 회수 신청 · 0142) */
const FAIL_OTHER: Record<EbutFailKind | 'pickup', string> = { prepare: '발주 처리 중 오류가 났어요', sync: '송장 수집 중 오류가 났어요', pickup: '회수 신청 중 오류가 났어요' };
/* 교환 재발송 발주(0144)는 일반 발주와 같은 글자(prepare)를 쓴다 */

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

/** 교환 재발송 발주 결과(0144) — failed = 3번 다 실패한 요청번호 */
export type ExchangePrepare = { candidates: number; registered: number; failed: string[] };
export type PrepareRun = { skipped?: 'disabled'; candidates: number; registered: number; failedOrders: string[]; recorded: number; exchanges: ExchangePrepare };

const NO_EXCHANGE: ExchangePrepare = { candidates: 0, registered: 0, failed: [] };

/** 주문 단위로 이벗 등록 · 3번까지 — mark 는 이벗이 받은 줄 번호를 DB 에 적고 적은 수를 돌려준다(일반 줄 · 교환 요청이 다르다) */
async function registerGroups(deps: EbutRunDeps, lines: PrepareLine[], what: string, mark: (ids: string[]) => Promise<number>): Promise<{ registered: number; pending: Map<string, PrepareLine[]>; reasons: Map<string, string> }> {
	let pending = groupByOrder(lines);
	let registered = 0;
	const reasons = new Map<string, string>();
	for (let t = 1; t <= EBUT_TRIES && pending.size; t++) {
		const failed = new Map<string, PrepareLine[]>();
		for (const [orderId, orderLines] of pending) {
			try {
				const res = await deps.register(buildOrderList(orderLines, deps.cfg));
				const ok = registeredItemIds(res).filter((id) => orderLines.some((l) => l.itemId === id));
				if (ok.length) registered += await mark(ok);
				const left = orderLines.filter((l) => !ok.includes(l.itemId));
				if (left.length) {
					failed.set(orderId, left);
					reasons.set(orderId, ebutFailReason('prepare', { rejected: left.length }));
				}
			} catch (e) {
				deps.log?.(`[ebut] ${what} order ${orderId} try ${t} failed: ${e instanceof Error ? e.message : e}`);
				failed.set(orderId, orderLines);
				reasons.set(orderId, ebutFailReason('prepare', e));
			}
		}
		pending = failed;
	}
	return { registered, pending, reasons };
}

export async function runPrepare(deps: EbutRunDeps): Promise<PrepareRun> {
	if (!deps.cfg.ready) return { skipped: 'disabled', candidates: 0, registered: 0, failedOrders: [], recorded: 0, exchanges: NO_EXCHANGE };
	const { data, error } = await deps.rpc('myr_app_admin_prepare_candidates', { p_cutoff: null });
	if (error) throw new Error(`myr_app_admin_prepare_candidates failed: ${error.message}`);
	const lines = parsePrepareLines(data);
	const { registered, pending, reasons } = await registerGroups(deps, lines, 'prepare', async (ids) => {
		const { data: m, error: me } = await deps.rpc('myr_app_admin_mark_prepared', { p_item_ids: ids, p_ebut: true });
		if (me) throw new Error(`myr_app_admin_mark_prepared failed: ${me.message}`);
		return (m as { count?: number })?.count ?? 0;
	});
	const fails = new Map<string, Fail>([...pending].map(([id, ls]) => [id, { lines: ls.map((l) => l.itemId), reason: reasons.get(id) ?? ebutFailReason('prepare', null) }]));
	const failedOrders = [...pending.values()].map((ls) => ls[0]?.orderCode ?? '');
	if (failedOrders.length) deps.log?.(`[ebut] CRITICAL 결제완료 > 배송준비중 실패:\n${failedOrders.join('\n')}`);
	const recorded = await recordFails(deps, 'prepare', fails);
	const exchanges = await prepareExchanges(deps);
	return { candidates: lines.length, registered, failedOrders, recorded, exchanges };
}

/** 교환 재발송 발주(0144) — 교환할 차례인 요청(발주 예정 · 지난 실패)을 잠그며 받아(myr_app_claim_reship_begin · 10분 잠금 — 그동안 [송장 직접 입력]은 RESHIP_BUSY)
 *  → ordGbn 2 · 3번 다 실패하면 요청에 실패 기록(다음 평일 11시에 다시).
 *  이벗이 받은 요청을 우리가 기록하지 못하면(이미 발주 예정이 아님 — 잠금이 풀린 뒤 직접 입력 · 요청 상태가 바뀜) 새 제품이 두 번 나갈 수 있어 CRITICAL 로 남긴다 */
async function prepareExchanges(deps: EbutRunDeps): Promise<ExchangePrepare> {
	const { data, error } = await deps.rpc('myr_app_claim_reship_begin', {});
	if (error) throw new Error(`myr_app_claim_reship_begin failed: ${error.message}`);
	const lines = parsePrepareLines(data).filter((l) => l.exchange);
	if (!lines.length) return NO_EXCHANGE;
	const codeOf = new Map(lines.map((l) => [l.itemId, l.exchange?.code ?? l.itemId]));
	const { registered, pending, reasons } = await registerGroups(deps, lines, 'exchange', async (ids) => {
		const { data: m, error: me } = await deps.rpc('myr_app_claim_reship_registered', { p_ids: ids });
		if (me) throw new Error(`myr_app_claim_reship_registered failed: ${me.message}`);
		const done = new Set(((m as { ids?: unknown })?.ids as string[] | undefined) ?? []);
		const skipped = ids.filter((id) => !done.has(id));
		if (skipped.length) deps.log?.(`[ebut] CRITICAL 이벗은 교환 주문을 받았는데 기록하지 못했어요 — 새 제품이 두 번 나갈 수 있어요 · 이벗 관리자에서 확인:\n${skipped.map((id) => codeOf.get(id) ?? id).join('\n')}`);
		return done.size;
	});
	const failed: string[] = [];
	for (const [orderId, ls] of pending) {
		const { error: fe } = await deps.rpc('myr_app_claim_reship_fail', { p_ids: ls.map((l) => l.itemId), p_reason: reasons.get(orderId) ?? ebutFailReason('prepare', null) });
		if (fe) deps.log?.(`[ebut] exchange fail record ${orderId} failed: ${fe.message}`);
		failed.push(...ls.map((l) => l.exchange?.code ?? l.itemId));
	}
	if (failed.length) deps.log?.(`[ebut] CRITICAL 교환 발주 실패:\n${failed.join('\n')}`);
	return { candidates: lines.length, registered, failed };
}

/* ---------------- 18시 송장 수집 ---------------- */

/** 교환 재발송 송장 수집 결과(0144) — autoDelivered = 발송 10일 지나 완료한 교환(직접 입력 송장 포함) · failed = 3번 다 조회에 실패한 요청번호 */
export type ExchangeSync = { checked: number; shipped: number; delivered: number; mailed: number; autoDelivered: number; failed: string[] };
export type ShipSyncRun = { skipped?: 'disabled'; checked: number; shipped: number; delivered: number; mailed: number; delayed: number; failedOrders: string[]; recorded: number; exchanges: ExchangeSync };

const NO_EXCHANGE_SYNC: ExchangeSync = { checked: 0, shipped: 0, delivered: 0, mailed: 0, autoDelivered: 0, failed: [] };

export async function runShipSync(deps: EbutRunDeps): Promise<ShipSyncRun> {
	if (!deps.cfg.ready) return { skipped: 'disabled', checked: 0, shipped: 0, delivered: 0, mailed: 0, delayed: 0, failedOrders: [], recorded: 0, exchanges: NO_EXCHANGE_SYNC };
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
	const exchanges = await syncExchanges(deps, courier);
	return { checked: all.length, shipped, delivered, mailed, delayed: typeof d === 'number' ? d : 0, failedOrders, recorded, exchanges };
}

/** 교환 재발송 송장 수집(0144) — 이벗이 보내는 중인 교환 → 재발송 운송장 · 배송 완료(서버가 91 · 10일로 판정 · 완료하면 교환 완료) · 새 송장이면 교환 상품 출발 메일
 *  조회 실패는 기록하지 않는다(다음 날 18시에 다시 · 화면에는 "이벗 발주됨 · 송장 대기"로 남는다) → 끝으로 발송 10일 지난 교환(직접 입력 송장 포함)을 완료 */
async function syncExchanges(deps: EbutRunDeps, courier: string | null): Promise<ExchangeSync> {
	const { data, error } = await deps.rpc('myr_app_claim_reship_sync_candidates', {});
	if (error) throw new Error(`myr_app_claim_reship_sync_candidates failed: ${error.message}`);
	const all = parseSyncLines(data);
	let pending = groupByOrder(all);
	let shipped = 0;
	let delivered = 0;
	let mailed = 0;
	for (let t = 1; t <= EBUT_TRIES && pending.size; t++) {
		const failed = new Map<string, SyncLine[]>();
		for (const [orderId, lines] of pending) {
			// 한 요청이 기록된 뒤 실패해도 다시 시도할 때 그 요청은 새 송장이 아니다(서버 newly_shipped) — 메일은 한 번
			try {
				const status = await deps.status(lines.map((l) => ({ orderCodeNo: l.itemId })));
				for (const u of lineUpdatesFromStatus(status, lines)) {
					const { data: r, error: e } = await deps.rpc('myr_app_claim_reship_ship', { p_id: u.itemId, p_courier: courier, p_tracking_no: u.trackingNo, p_delivered: u.delivered });
					if (e || !(r as { ok?: boolean })?.ok) throw new Error(`claim_reship_ship ${u.itemId}: ${e?.message ?? JSON.stringify(r)}`);
					const res = r as { newly_shipped?: boolean; delivered?: boolean; request?: unknown };
					if (res.delivered) delivered++;
					if (res.newly_shipped) {
						shipped++;
						if ((await deps.notifyReshipped(res.request))?.ok) mailed++;
					}
				}
			} catch (e) {
				deps.log?.(`[ebut] exchange sync order ${orderId} try ${t} failed: ${e instanceof Error ? e.message : e}`);
				failed.set(orderId, lines);
			}
		}
		pending = failed;
	}
	const failedCodes = [...pending.values()].flat().map((l) => l.code ?? l.itemId);
	if (failedCodes.length) deps.log?.(`[ebut] CRITICAL 교환 재발송 송장 수집 실패:\n${failedCodes.join('\n')}`);
	const { data: a, error: ae } = await deps.rpc('myr_app_claim_reship_auto_deliver', {});
	if (ae) deps.log?.(`[ebut] claim_reship_auto_deliver failed: ${ae.message}`);
	return { checked: all.length, shipped, delivered, mailed, autoDelivered: (a as { count?: number })?.count ?? 0, failed: failedCodes };
}
