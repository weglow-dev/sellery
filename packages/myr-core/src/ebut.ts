/**
 * 이벗(Ebut) 연동 — 순수(DB·네트워크 없음 · src/test/ebut.test.ts). docs/myr.md §6.8 E2 · E3.
 * 바인허브(`weglow-biz/vyneherb` backend/shop · Jobs/OrderStatusToPreparing · OrderStatusToDeliveringOrDelivered · Services/EbutOrderService)와 같은 규칙:
 *   - 평일 11시: 오늘 11시(KST) 전에 결제된 주문의 결제완료 줄 → `ordercreatem` → 응답 result 에서 success 'true' 인 줄만 배송준비중 · 주문 단위로 3회까지 재시도
 *   - 매일 18시: 배송준비중 · 배송중 줄 → `orderstatus`(codeType 2) → orderStatus '0'|'1' 이고 송장(invcExprNo) 있는 마지막 행 → 배송중 ·
 *     택배사 배송완료(exprStatus '91') 또는 (이미 배송중이고 발송 10일 지남) → 배송완료 · 끝난 뒤 남은 배송준비중 줄은 지연 표시
 *   - 줄 번호(orderNo · orderCodeNo) = 주문 줄 id
 *   - 교환 재발송(0144): 교환할 차례인 요청을 같은 11시 발주에 ordGbn '2' 로(결제 · 11시 마감과 관계없이 · 바인허브 origin_id 와 같음) · 줄 번호 = 요청 id · 18시 송장도 같은 조회
 *   - 교환 · 환불 회수(0142): `exprtakeback`(원 송장 · invcExprMc '73') → rpickCode · 매일 10시 `exprtbstatus`(원 송장) → data[0].invcExprNo = 회수 운송장
 * 키가 하나라도 비면 꺼져 있다(`ebutReady`) — 크론은 아무것도 하지 않고 "꺼짐" 을 돌려준다.
 */

export const EBUT_BASE_URL = 'https://zuzfzmjszb.apigw.ntruss.com/OrderSheet/v2';
/** 재고 조회(stockstatus) — 주문과 다른 경로(바인허브 EbutStockService 와 같은 주소) */
export const EBUT_STOCK_URL = 'https://zuzfzmjszb.apigw.ntruss.com/Stock/v2';

/** 이벗 설정 — 앱이 env(EBUT_*)에서 읽어 `configureMyrCore` 로 넣는다 */
export type EbutConfig = {
	id?: string;
	custCode?: string;
	apiKey?: string;
	/** 쇼핑몰 코드(ordShop) */
	ordShop?: string;
	senderName?: string;
	senderPhone?: string;
	senderZipcode?: string;
	senderAddress?: string;
	/** 이벗이 쓰는 택배사(화면 · 조회 링크용 · 선택) — '' 면 택배사 없이 송장만 */
	courier?: string;
};

const REQUIRED: (keyof EbutConfig)[] = ['id', 'custCode', 'apiKey', 'ordShop', 'senderName', 'senderPhone', 'senderZipcode', 'senderAddress'];
/** 필수 키가 다 있나 — 하나라도 비면 연동 꺼짐 */
export const ebutReady = (c: EbutConfig): boolean => REQUIRED.every((k) => typeof c[k] === 'string' && (c[k] as string).trim() !== '');
export const ebutMissing = (c: EbutConfig): string[] => REQUIRED.filter((k) => !(typeof c[k] === 'string' && (c[k] as string).trim() !== ''));
/** 계정 키 셋(id · custCode · apiKey)만 있으면 되는 호출 — 재고 조회 · 회수 신청 · 회수 상태(보내는 사람 정보는 발주에만 필요 · 운영 콘솔은 이것만 넣는다) */
const ACCOUNT_REQUIRED: (keyof EbutConfig)[] = ['id', 'custCode', 'apiKey'];
export const ebutAccountReady = (c: EbutConfig): boolean => ACCOUNT_REQUIRED.every((k) => typeof c[k] === 'string' && (c[k] as string).trim() !== '');
/** 재고 조회 — 계정 키 셋(ebutAccountReady) */
export const ebutStockReady = ebutAccountReady;

/* ---------------- 재고(stockstatus) ---------------- */

/** 이벗 재고 한 줄 — 상품코드(prodCode) · 재고(boptcodeQty) */
export type EbutStockRow = { code: string; qty: number };
/** stockstatus 의 data → 재고 줄. 바인허브와 같다: 재고가 숫자가 아니면 0 · 코드가 비면 버린다(같은 코드 · 길이는 DB 가 정리 — 0139 myr_ebut_stock_rows) */
export function parseEbutStock(data: unknown): EbutStockRow[] {
	if (!Array.isArray(data)) return [];
	const out: EbutStockRow[] = [];
	for (const r of data as Record<string, unknown>[]) {
		if (!r || typeof r !== 'object') continue;
		const code = String(r.prodCode ?? '').trim();
		if (!code) continue;
		const n = typeof r.boptcodeQty === 'number' ? r.boptcodeQty : typeof r.boptcodeQty === 'string' && r.boptcodeQty.trim() !== '' ? Number(r.boptcodeQty) : NaN;
		out.push({ code, qty: Number.isFinite(n) ? Math.trunc(n) : 0 });
	}
	return out;
}

/* ---------------- 시각 ---------------- */

const KST = 9 * 3_600_000;
const pad = (n: number) => String(n).padStart(2, '0');
/** ISO → 'YYYY-MM-DD HH:mm:ss'(KST) — ordDate · payDate */
export function kstDateTime(iso: string | null | undefined): string {
	const t = iso ? new Date(iso).getTime() : NaN;
	if (!Number.isFinite(t)) return '';
	const k = new Date(t + KST);
	return `${k.getUTCFullYear()}-${pad(k.getUTCMonth() + 1)}-${pad(k.getUTCDate())} ${pad(k.getUTCHours())}:${pad(k.getUTCMinutes())}:${pad(k.getUTCSeconds())}`;
}

/* ---------------- 발주(ordercreatem) ---------------- */

/** 0077 `myr_app_admin_prepare_candidates` · 0144 `myr_app_claim_reship_begin`(교환 재발송) 의 한 줄 */
export type PrepareLine = {
	itemId: string;
	orderId: string;
	orderCode: string;
	orderedAt: string;
	paidAt: string | null;
	goodsCode: string;
	goodsName: string;
	goodsOption: string;
	qty: number;
	recipient: string;
	phone: string;
	postcode: string;
	address1: string;
	address2: string;
	memo: string;
	/** 교환 재발송(0144 myr_app_claim_reship_begin) — itemId 는 요청 id · code 는 요청번호 · ordGbn '2' */
	exchange?: { code: string };
};

const s = (v: unknown): string => (typeof v === 'string' ? v : '');
export function parsePrepareLines(v: unknown): PrepareLine[] {
	if (!Array.isArray(v)) return [];
	const out: PrepareLine[] = [];
	for (const r of v as Record<string, unknown>[]) {
		if (!r || typeof r.item_id !== 'string' || typeof r.order_id !== 'string') continue;
		const sh = (r.shipping && typeof r.shipping === 'object' ? r.shipping : {}) as Record<string, unknown>;
		out.push({
			itemId: r.item_id,
			orderId: r.order_id,
			orderCode: s(r.order_code),
			orderedAt: s(r.ordered_at),
			paidAt: typeof r.paid_at === 'string' ? r.paid_at : null,
			goodsCode: s(r.goods_code),
			goodsName: s(r.goods_name),
			goodsOption: s(r.goods_option),
			qty: typeof r.qty === 'number' ? r.qty : 0,
			recipient: s(sh.recipient),
			phone: s(sh.phone),
			postcode: s(sh.postcode),
			address1: s(sh.address1),
			address2: s(sh.address2),
			memo: s(sh.memo),
			...(typeof r.code === 'string' && r.code ? { exchange: { code: r.code } } : {})
		});
	}
	return out;
}

/** 주문별로 묶기(입력 순서 유지) — 이벗 호출 · 재시도 단위 */
export function groupByOrder<T extends { orderId: string }>(lines: T[]): Map<string, T[]> {
	const m = new Map<string, T[]>();
	for (const l of lines) m.set(l.orderId, [...(m.get(l.orderId) ?? []), l]);
	return m;
}

/** ordercreatem 의 orderList 한 원소 — 바인허브 OrderStatusToPreparing 과 같은 키 · 같은 값 규칙 */
export type EbutOrderRow = Record<string, string | number>;
export function buildOrderList(lines: PrepareLine[], c: EbutConfig): EbutOrderRow[] {
	return lines.map((l) => ({
		id: c.id ?? '',
		custCode: c.custCode ?? '',
		ordShop: c.ordShop ?? '',
		// 교환 재발송은 '2'(바인허브 `$item->origin_id ? '2' : '1'`)
		ordGbn: l.exchange ? '2' : '1',
		ordDate: kstDateTime(l.orderedAt),
		payDate: kstDateTime(l.paidAt),
		orderNo: l.itemId,
		receiverName: l.recipient,
		receiverPhone: l.phone,
		receiverCellPhone: l.phone,
		receiverZipcode: l.postcode,
		// 바인허브와 같게 주소를 이어 붙이고 공백을 지운다
		receiverAddress: `${l.address1}${l.address2}`.replace(/ /g, ''),
		receiverMemo: l.memo,
		goodsCode: l.goodsCode,
		goodsName: l.goodsName + (l.goodsOption ? ` - ${l.goodsOption}` : ''),
		goodsOpt: '',
		goodsQty: l.qty,
		orderDside: '1',
		senderName: c.senderName ?? '',
		senderPhone: c.senderPhone ?? '',
		senderCellPhone: c.senderPhone ?? '',
		senderZipcode: c.senderZipcode ?? '',
		senderAddress: c.senderAddress ?? ''
	}));
}

/** ordercreatem 응답 → 등록에 성공한 줄 id(result[].success === 'true' 의 orderNo) */
export function registeredItemIds(res: unknown): string[] {
	const r = (res && typeof res === 'object' ? (res as Record<string, unknown>).result : null) as unknown;
	if (!Array.isArray(r)) return [];
	return r
		.filter((x): x is Record<string, unknown> => !!x && typeof x === 'object' && (x as Record<string, unknown>).success === 'true')
		.map((x) => String(x.orderNo ?? ''))
		.filter(Boolean);
}

/* ---------------- 송장 수집(orderstatus) ---------------- */

/** 0077 `myr_app_admin_ship_sync_candidates` · 0144 `myr_app_claim_reship_sync_candidates` 의 한 줄 */
/** code = 교환 재발송(0144 `myr_app_claim_reship_sync_candidates`)의 요청번호 — 그때 itemId 는 요청 id */
export type SyncLine = { itemId: string; orderId: string; shipStatus: string; trackingNo: string | null; shippedAt: string | null; code?: string };
export function parseSyncLines(v: unknown): SyncLine[] {
	if (!Array.isArray(v)) return [];
	return (v as Record<string, unknown>[])
		.filter((r) => r && typeof r.item_id === 'string' && typeof r.order_id === 'string')
		.map((r) => ({
			itemId: r.item_id as string,
			orderId: r.order_id as string,
			shipStatus: s(r.ship_status),
			trackingNo: typeof r.tracking_no === 'string' ? r.tracking_no : null,
			shippedAt: typeof r.shipped_at === 'string' ? r.shipped_at : null,
			...(typeof r.code === 'string' && r.code ? { code: r.code } : {})
		}));
}

/** delivered = 택배사가 배송 완료를 알려 줌(exprStatus '91'). 발송 10일 뒤 자동 배송 완료는 서버가 정한다(0118 myr_line_auto_delivered · ship_line) */
export type LineShipUpdate = { itemId: string; trackingNo: string; delivered: boolean };

/** orderstatus 의 data → 줄 갱신. 바인허브와 같다: orderCodeNo 로 묶고 orderStatus '0'(대기)|'1'(택배사 전달) · 송장 있는 행 중 마지막 →
 *  택배사 배송 완료 = exprStatus '91' — "발송 10일 지남"은 서버(0118)가 같은 호출에서 함께 판정한다 */
export function lineUpdatesFromStatus(data: unknown, lines: SyncLine[]): LineShipUpdate[] {
	if (!Array.isArray(data)) return [];
	const last = new Map<string, Record<string, unknown>>();
	for (const row of data as Record<string, unknown>[]) {
		if (!row || typeof row !== 'object') continue;
		const no = String(row.orderCodeNo ?? '');
		const st = String(row.orderStatus ?? '');
		const inv = String(row.invcExprNo ?? '');
		if (!no || !['0', '1'].includes(st) || inv === '') continue;
		last.set(no, row);
	}
	const byId = new Map(lines.map((l) => [l.itemId, l]));
	const out: LineShipUpdate[] = [];
	for (const [no, row] of last) {
		const line = byId.get(no);
		if (!line) continue;
		out.push({ itemId: no, trackingNo: String(row.invcExprNo).replace(/[\s-]/g, ''), delivered: String(row.exprStatus ?? '') === '91' });
	}
	return out;
}

/* ---------------- 교환 · 환불 회수(exprtakeback · exprtbstatus · 0142) ---------------- */

/** 바인허브 EbutOrderService requestPickupReturn · getPickupReturnStatus 의 invcExprMc 값 그대로 */
export const EBUT_PICKUP_MC = '73';

/** 0142 `myr_app_claim_pickup_begin` · `myr_app_claim_pickup_sync_candidates` 의 한 묶음 — 원 송장 하나에 요청 여럿(같은 박스) */
export type PickupGroup = { trackingNo: string; codes: string[] };
export function parsePickupGroups(v: unknown): PickupGroup[] {
	if (!Array.isArray(v)) return [];
	const out: PickupGroup[] = [];
	for (const g of v as Record<string, unknown>[]) {
		if (!g || typeof g.tracking_no !== 'string' || !g.tracking_no || !Array.isArray(g.codes)) continue;
		const codes = (g.codes as unknown[]).filter((c): c is string => typeof c === 'string' && c !== '');
		if (codes.length) out.push({ trackingNo: g.tracking_no, codes });
	}
	return out;
}

/** exprtakeback 응답 → 회수 접수 코드(rpickCode · 없으면 null — 바인허브 `$ebutResponse['rpickCode'] ?? null` 과 같다) */
export function pickupCodeOf(res: unknown): string | null {
	const v = res && typeof res === 'object' ? (res as Record<string, unknown>).rpickCode : null;
	return typeof v === 'string' && v.trim() !== '' ? v : typeof v === 'number' ? String(v) : null;
}

/** exprtbstatus 의 data → 회수 운송장(data[0].invcExprNo · 없으면 null — 바인허브 AssignPickupReturnNumber 와 같다). 형식 정리 · 검사는 DB(myr_app_claim_pickup_tracking) */
export function pickupTrackingOf(data: unknown): string | null {
	if (!Array.isArray(data) || !data.length) return null;
	const first = data[0];
	const v = first && typeof first === 'object' ? (first as Record<string, unknown>).invcExprNo : null;
	return typeof v === 'string' && v.trim() !== '' ? v : typeof v === 'number' ? String(v) : null;
}
