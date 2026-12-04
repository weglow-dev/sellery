/**
 * 이벗 OrderSheet API 호출 — 한 곳(바인허브 EbutOrderService 와 같은 규칙). 인증 헤더 `Bearer {api key}` · 응답 `status !== 'ok'` → EbutStatusNotOkError.
 *   ebutRegisterOrders(orderList)   ordercreatem — id · custCode 는 orderList 원소마다(호출부가 조립) · 반환은 응답 전체(result 배열로 부분 성공 판정)
 *   ebutOrderStatus(codeList)       orderstatus(codeType 2) — id · custCode 를 여기서 넣는다 · 반환은 data 배열
 *   ebutStockStatus(timeoutMs)      Stock/v2/stockstatus — 계정 키 셋만 있으면 된다(ebutStockReady) · 반환은 data 배열(바인허브처럼 status 칸은 보지 않는다)
 *   ebutTakeback(trackingNo)        exprtakeback — 교환 · 환불 회수 신청(원 송장 · invcExprMc '73') · 계정 키 셋 · 반환은 응답 전체(rpickCode)
 *   ebutTakebackStatus(trackingNo)  exprtbstatus — 회수 상태(원 송장) · 계정 키 셋 · 반환은 data 배열
 * 키는 `configureMyrCore`(EBUT_*) — 비면 `ebutConfig()` 가 ready:false 이고, 호출하면 EbutConfigError.
 */
import { EBUT_BASE_URL, EBUT_PICKUP_MC, EBUT_STOCK_URL, ebutAccountReady, ebutReady, ebutStockReady, type EbutConfig } from '../ebut';
import { myrConfig } from './config.server';

/** name 을 정해 둔다 — 실패 이유(ebut-run ebutFailReason)가 오류 종류를 이름으로 가른다(번들러가 클래스 이름을 줄여도 그대로) */
export class EbutConfigError extends Error {
	override name = 'EbutConfigError';
}
export class EbutStatusNotOkError extends Error {
	override name = 'EbutStatusNotOkError';
}

export function ebutConfig(): EbutConfig & { ready: boolean } {
	const c = myrConfig();
	const e: EbutConfig = {
		id: c.ebutId,
		custCode: c.ebutCustCode,
		apiKey: c.ebutApiKey,
		ordShop: c.ebutOrdShop,
		senderName: c.ebutSenderName,
		senderPhone: c.ebutSenderPhone,
		senderZipcode: c.ebutSenderZipcode,
		senderAddress: c.ebutSenderAddress,
		courier: c.ebutCourier
	};
	return { ...e, ready: ebutReady(e) };
}
/** 재고 조회를 할 수 있나(계정 키 셋) — 운영 콘솔 · 샵 크론 */
export const ebutStockConfigured = (): boolean => ebutStockReady(ebutConfig());
/** 회수 신청 · 상태 조회를 할 수 있나(계정 키 셋) — 운영 콘솔 · 샵 크론 */
export const ebutAccountConfigured = (): boolean => ebutAccountReady(ebutConfig());

/** need — 'order' 는 발주 · 송장 수집(보내는 사람까지 필수 키 전부) · 'account' 는 계정 키 셋만(회수) */
async function ebutRequest(endpoint: string, payload: unknown, timeoutMs = 20_000, need: 'order' | 'account' = 'order'): Promise<Record<string, unknown>> {
	const c = ebutConfig();
	if (need === 'order' ? !c.ready : !ebutAccountReady(c)) throw new EbutConfigError('ebut not configured');
	const base = (myrConfig().ebutApiUrl ?? EBUT_BASE_URL).replace(/\/+$/, '');
	const res = await fetch(`${base}/${endpoint}`, {
		method: 'POST',
		headers: { Authorization: `Bearer ${c.apiKey}`, 'Content-Type': 'application/json' },
		body: JSON.stringify(payload),
		signal: AbortSignal.timeout(timeoutMs)
	});
	if (!res.ok) throw new Error(`ebut ${endpoint} HTTP ${res.status}`);
	const json = (await res.json().catch(() => null)) as Record<string, unknown> | null;
	if (!json || json.status !== 'ok') throw new EbutStatusNotOkError(`ebut ${endpoint} status ${JSON.stringify(json)?.slice(0, 500)}`);
	return json;
}

export async function ebutRegisterOrders(orderList: Record<string, string | number>[]): Promise<Record<string, unknown>> {
	return ebutRequest('ordercreatem', { orderList });
}

export async function ebutOrderStatus(codeList: { orderCodeNo: string }[]): Promise<unknown[]> {
	const c = ebutConfig();
	const json = await ebutRequest('orderstatus', { id: c.id, custCode: c.custCode, codeType: '2', codeList });
	return Array.isArray(json.data) ? json.data : [];
}

/** 이벗 재고 — 바인허브 fetchStockData 와 같이 HTTP 오류만 실패로 본다 · data 가 배열이 아니면 실패(빈 값으로 전부 품절이 되지 않게) */
export async function ebutStockStatus(timeoutMs = 20_000): Promise<unknown[]> {
	const c = ebutConfig();
	if (!ebutStockReady(c)) throw new EbutConfigError('ebut stock not configured');
	const base = (myrConfig().ebutApiUrl ?? EBUT_STOCK_URL).replace(/\/+$/, '');
	const res = await fetch(`${base}/stockstatus`, {
		method: 'POST',
		headers: { Authorization: `Bearer ${c.apiKey}`, 'Content-Type': 'application/json' },
		body: JSON.stringify({ id: c.id, custCode: c.custCode }),
		signal: AbortSignal.timeout(timeoutMs)
	});
	if (!res.ok) throw new Error(`ebut stockstatus HTTP ${res.status}`);
	const json = (await res.json().catch(() => null)) as Record<string, unknown> | null;
	if (!json || !Array.isArray(json.data)) throw new EbutStatusNotOkError('ebut stockstatus no data');
	return json.data;
}

/** 교환 · 환불 회수 신청 — 바인허브 requestPickupReturn 과 같은 값(invcFormCode 는 보내지 않는다) */
export async function ebutTakeback(trackingNo: string): Promise<Record<string, unknown>> {
	const c = ebutConfig();
	return ebutRequest('exprtakeback', { id: c.id, custCode: c.custCode, invcExprNo: trackingNo, invcExprMc: EBUT_PICKUP_MC }, 20_000, 'account');
}

/** 회수 상태 — 바인허브 getPickupReturnStatus 와 같은 값 · data 배열 */
export async function ebutTakebackStatus(trackingNo: string): Promise<unknown[]> {
	const c = ebutConfig();
	const json = await ebutRequest('exprtbstatus', { id: c.id, custCode: c.custCode, invcExprNo: trackingNo, invcExprMc: EBUT_PICKUP_MC }, 20_000, 'account');
	return Array.isArray(json.data) ? json.data : [];
}
