/**
 * 교환·환불 요청(승인형 CS · 0078) — RPC 를 service role 로. 판정 · 상태 전이는 전부 DB(백엔드 원칙 1) · 돈은 refundItems 한 곳.
 *   고객(샵):     openClaims(orderId, actorId, body)          요청 남기기(줄마다 1건) → 셀러 메일
 *                claimsForOrder(orderId)                     주문 상세 · 신청 페이지(소유는 라우트가 이미 확인)
 *   크리에이터:   listSellerClaimsOfUser(userId) · sellerClaimsWaitingOfUser(userId) · getSellerClaimOfUser(userId, code)(사진 서명 URL 포함)
 *                decideClaim(userId, code, body)             승인/반려 → 고객 메일(환불은 하지 않는다 — 샵 크론)
 *                claimQuotes(claim) · claimQuote(claim, deduction)   예상 환불 금액 — 실제 환불과 같은 refundQuote(마지막 줄이면 배송비 포함)
 *   운영 콘솔:    decideClaimAsAdmin(adminId, code, body)     대행 승인/반려(0143 · 크리에이터와 같은 본문) → 고객 메일 → 회수 없는 환불이면 바로 환불 · 회수가 필요하면 바로 이벗 회수 신청
 *                collectClaim(code, adminId)                 회수 완료(운영 확인 · 회수 운송장 또는 직접 회수) → 환불 차례면 바로 환불(actor admin)
 *                retryClaimRefund(code, adminId)             [환불 다시] — 환불 실패(3번)여도 바로
 *                reshipClaim(code, courier, tracking, adminId)  [송장 직접 입력](0144 · 이벗 발주 전 · 직접 입력 송장 고치기) → 배송 중 · 새 송장이면 고객 메일
 *                (이벗 교환 발주 · 18시 재발송 운송장 · 배송 완료는 발주 · 송장 크론 — server/fulfillment.server.ts)
 *   크론:
 *                retryClaimRefunds()                         환불 차례인 요청(1분 지남 · 환불 실패 3번은 빼고) — 샵 크론 reconcile. 크리에이터 승인 뒤 바로 환불(파손)은 여기서 나간다
 * 환불 실패(0143): refundItems 가 실패하면 myr_app_claim_refund_fail 로 한 번 센다 — 연속 3번이면 "환불 실패"(크론 제외 · 운영 [환불 다시]) · 성공하면 풀린다.
 * 운영 콘솔(2026-12-04 결정 — 콘솔에도 TOSS_SECRET_KEY)은 refundItems 를 바로 부르고, 운영자(adminId)는 세션에서 — 운영 처리 기록(myr_admin_actions)에 남는다.
 * 환불은 `refundItems`(토스 부분 취소 · 줄 기록 · 환불 메일) 뒤 `myr_app_claim_refunded` 로 요청에 기록한다. 토스 키는 요청 코드(tag)로 멱등.
 * actor 와 그 id 는 세션에서만(원칙 6) — 이 모듈은 라우트가 넘긴 값을 그대로 쓴다.
 */
import { CLAIM_CODE_RE, claimApproveNextOf, claimFormRulesFromJson, claimFromJson, claimRefundFailReason, claimsFromJson, EMPTY_CLAIM_FORM_RULES, type Claim, type ClaimApproveNext, type ClaimDecideBody, type ClaimFormRules, type ClaimOpenBody, type ClaimQuotes } from '../claim-rules';
import type { RefundQuote } from '../refund-rules';
import { admin } from './admin.server';
import { notifyClaimDecided, notifyClaimOpened, notifyClaimReshipped } from './mail-events.server';
import { refundItems, refundQuote, type RefundActor } from './refund.server';
import { signRefundPhotos } from './refund-photos.server';
import { requestClaimPickup, type PickupNow } from './ebut-pickup.server';

const obj = (v: unknown): Record<string, unknown> | null => (v && typeof v === 'object' && !Array.isArray(v) ? (v as Record<string, unknown>) : null);
const fail = (code: string, extra: Record<string, unknown> = {}) => ({ ok: false as const, code, ...extra });

/* ---------------- 고객 ---------------- */
export type ClaimOpenResult = { ok: true; codes: string[] } | { ok: false; code: string; items?: { item_id: string; reason: string }[] };

export async function openClaims(orderId: string, actorId: string | null, body: ClaimOpenBody): Promise<ClaimOpenResult> {
	const { data, error } = await admin().rpc('myr_app_claim_open', { p_order_id: orderId, p_actor_id: actorId, p_kind: body.kind, p_reason: body.reason, p_lines: body.items });
	if (error) {
		console.error('[claims] open failed:', error.message);
		return fail('DB_ERROR');
	}
	const r = obj(data);
	if (!r || r.ok !== true) {
		const items = Array.isArray(r?.items) ? (r.items as Record<string, unknown>[]).map((x) => ({ item_id: String(x.item_id ?? ''), reason: String(x.reason ?? '') })) : undefined;
		return fail(typeof r?.code === 'string' ? r.code : 'DB_ERROR', items ? { items } : {});
	}
	const codes = (Array.isArray(r.requests) ? (r.requests as Record<string, unknown>[]) : []).map((x) => String(x.code ?? '')).filter(Boolean);
	// 셀러 메일 — 요청마다(줄의 셀러) · 절대 throw 하지 않는다
	const claims = await claimsForOrder(orderId).catch(() => [] as Claim[]);
	await Promise.all(claims.filter((c) => codes.includes(c.code)).map((c) => notifyClaimOpened(c)));
	return { ok: true, codes };
}

export async function claimsForOrder(orderId: string): Promise<Claim[]> {
	const { data, error } = await admin().rpc('myr_app_claims_for_order', { p_order_id: orderId });
	if (error) throw new Error(`myr_app_claims_for_order failed: ${error.message}`);
	return claimsFromJson(data);
}

/** 마이 "교환 · 환불 요청" — 회원 주문의 요청(최근순 50건) */
export async function claimsOfUser(userId: string): Promise<Claim[]> {
	const { data, error } = await admin().rpc('myr_app_claims_of_user', { p_user: userId, p_limit: 50 });
	if (error) throw new Error(`myr_app_claims_of_user failed: ${error.message}`);
	return claimsFromJson(data);
}

/* ---------------- 크리에이터 ---------------- */
export async function listSellerClaimsOfUser(userId: string): Promise<Claim[]> {
	const { data, error } = await admin().rpc('myr_app_seller_claims_of_user', { p_user: userId });
	if (error) throw new Error(`myr_app_seller_claims_of_user failed: ${error.message}`);
	return claimsFromJson(data);
}

export async function sellerClaimsWaitingOfUser(userId: string): Promise<number> {
	const { data, error } = await admin().rpc('myr_app_seller_claims_waiting_of_user', { p_user: userId });
	if (error) {
		console.error('[claims] waiting failed:', error.message);
		return 0;
	}
	return typeof data === 'number' ? data : 0;
}

/** 요청 1건 + 사진 서명 URL(7일 · 실패한 사진은 뺀다) — 남의 요청 · 없는 코드는 null */
export async function getSellerClaimOfUser(userId: string, code: string): Promise<{ claim: Claim; photoUrls: string[] } | null> {
	const c = code.trim().toLowerCase();
	if (!CLAIM_CODE_RE.test(c)) return null;
	const { data, error } = await admin().rpc('myr_app_seller_claim_of_user', { p_user: userId, p_code: c });
	if (error) throw new Error(`myr_app_seller_claim_of_user failed: ${error.message}`);
	const claim = claimFromJson(data);
	if (!claim) return null;
	const signed = await signRefundPhotos(claim.photos);
	return { claim, photoUrls: claim.photos.map((p) => signed.get(p)).filter((u): u is string => !!u) };
}

/** 환불 결과 — 실패면 code · reason(요청에 남긴 이유) · failed(연속 실패가 한도 이상 = 환불 실패 · 크론이 더 시도하지 않는다) */
export type ClaimRefundOutcome = { tried: boolean; ok: boolean; code?: string; amount?: number; reason?: string; failed?: boolean };
export type ClaimDecideResult = { ok: true; claim: Claim } | { ok: false; code: string };

export async function decideClaim(userId: string, code: string, body: ClaimDecideBody): Promise<ClaimDecideResult> {
	const c = code.trim().toLowerCase();
	if (!CLAIM_CODE_RE.test(c)) return fail('NOT_FOUND');
	const { data, error } = await admin().rpc('myr_app_claim_decide', { p_code: c, p_user: userId, p_decision: body.decision, p_resolution: body.resolution, p_message: body.message });
	if (error) {
		console.error('[claims] decide failed:', error.message);
		return fail('DB_ERROR');
	}
	const r = obj(data);
	const claim = claimFromJson(r?.request);
	if (!r || r.ok !== true || !claim) return fail(typeof r?.code === 'string' ? r.code : 'DB_ERROR');
	// 메일의 환불 예정 금액 — 실제 환불과 같은 계산(refundQuote · 마지막 줄이면 배송비 포함 · 왕복 배송비 차감)
	const quote = claim.needsRefund ? await claimQuote(claim, claim.deduction) : null;
	await notifyClaimDecided(claim, quote);
	// 회수 없이 바로 환불(파손 · 누액)이어도 여기서는 돈을 움직이지 않는다 — 요청은 "환불할 차례"(step refund)로 남고
	// 샵 크론(reconcile · 10분마다 · retryClaimRefunds)이 환불한다. 토스 시크릿 키를 샵 한 곳에만 두기 위해서(2026-11-06 대표 결정)
	return { ok: true, claim };
}

/* ---------------- 예상 금액 — 실제 환불(refundClaim → refundItems)과 같은 refundQuote ---------------- */
/** 이 요청을 지금 환불하면 나갈 금액(차감 반영). 금액은 환불 순간의 주문 상태로 정해진다 — 다른 줄이 먼저 환불되면(마지막 줄이 되면) 배송비가 붙는다.
 *  권한은 호출한 쪽(콘솔 = 내 요청 · 운영)이 이미 확인했다 — precheck 는 actor system(줄 · 수량 가드만) */
export async function claimQuote(c: Pick<Claim, 'qty' | 'order'>, deduction: number): Promise<RefundQuote | null> {
	try {
		const r = await refundQuote({ actor: 'system', actorId: null, orderId: c.order.id, items: [{ item_id: c.order.item.id, qty: c.qty }], deduction });
		return r.ok ? r.quote : null;
	} catch (e) {
		console.error('[claims] quote failed:', e instanceof Error ? e.message : e);
		return null;
	}
}

/** 콘솔 요청 상세 — 처리 대기면 환불이 나가는 처리 방법별(차감액은 서버 optionDeductions · 0105 — 승인과 같은 함수 · 고를 수 없으면 null) ·
 *  환불 전 진행 중이면 승인된 처리(current · 저장된 deduction) */
export async function claimQuotes(c: Claim): Promise<ClaimQuotes> {
	const out: ClaimQuotes = {};
	if (c.waiting) {
		const options: NonNullable<ClaimQuotes['options']> = {};
		for (const r of c.options) {
			if (!(r in c.optionDeductions)) continue;
			const deduction = c.optionDeductions[r];
			options[r] = deduction == null ? null : await claimQuote(c, deduction);
		}
		out.options = options;
	} else if (c.status === 'progress' && c.needsRefund && !c.refundedAt) {
		out.current = await claimQuote(c, c.deduction);
	}
	return out;
}

/* ---------------- 환불 실행 — 요청에서 나가는 돈은 여기 한 곳 ---------------- */
/** adminId = 운영 콘솔에서 부를 때 세션 운영자(운영 처리 기록) · 크론이면 null */
async function refundClaim(
	c: Pick<Claim, 'code' | 'reason' | 'qty' | 'note' | 'photos' | 'deduction' | 'order'>,
	actor: RefundActor,
	actorId: string | null,
	adminId: string | null = null
): Promise<ClaimRefundOutcome> {
	try {
		const r = await refundItems({
			actor,
			actorId,
			orderId: c.order.id,
			items: [{ item_id: c.order.item.id, qty: c.qty, ...(c.note ? { note: c.note } : {}), ...(c.photos.length ? { photos: c.photos } : {}) }],
			reason: `교환·환불 요청 ${c.code.toUpperCase()} · ${c.reason}`,
			deduction: c.deduction,
			tag: c.code
		});
		if (!r.ok) {
			const message = (r as { message?: string }).message;
			console.error(`[claims] refund ${c.code} failed:`, r.code, message ?? '');
			return await recordRefundFail(c.code, r.code, message, adminId);
		}
		const { data, error } = await admin().rpc('myr_app_claim_refunded', { p_code: c.code, p_amount: r.refunded, p_admin: adminId });
		if (error || obj(data)?.ok !== true) {
			// 돈은 나갔는데 요청 기록이 실패 — 다음 재시도에서 refundItems 가 already(같은 키) → 기록만 다시
			console.error(`[claims] refunded record ${c.code} failed:`, error?.message ?? JSON.stringify(data));
			return await recordRefundFail(c.code, 'RECORD_FAILED', null, adminId);
		}
		return { tried: true, ok: true, amount: r.refunded };
	} catch (e) {
		console.error(`[claims] refund ${c.code} threw:`, e instanceof Error ? e.message : e);
		return await recordRefundFail(c.code, 'DB_ERROR', null, adminId);
	}
}

/** 환불 실패 한 번(0143 myr_app_claim_refund_fail) — 기록이 실패해도 결과는 실패로 돌려준다(다음 시도에 다시 센다) */
async function recordRefundFail(code: string, failCode: string, message: string | null | undefined, adminId: string | null): Promise<ClaimRefundOutcome> {
	const reason = claimRefundFailReason(failCode, message);
	let failed = false;
	try {
		const { data, error } = await admin().rpc('myr_app_claim_refund_fail', { p_code: code, p_reason: reason, p_admin: adminId });
		if (error || obj(data)?.ok !== true) console.error(`[claims] refund fail record ${code} failed:`, error?.message ?? JSON.stringify(data));
		failed = obj(data)?.failed === true;
	} catch (e) {
		console.error(`[claims] refund fail record ${code} threw:`, e instanceof Error ? e.message : e);
	}
	return { tried: true, ok: false, code: failCode, reason, failed };
}

/* ---------------- 운영 · 크론 ---------------- */
export type ClaimOpsResult = { ok: true; already: boolean; claim: Claim; refund?: ClaimRefundOutcome; mailed?: boolean } | { ok: false; code: string };

/** 회수 완료(운영 확인) → 환불할 차례면 바로 환불(actor admin). 회수 운송장 전 NO_TRACKING · 회수 신청 실패 PICKUP_FAILED(0143 · 버튼과 같은 서버 판정) */
/** noTracking = [운송장 없이 회수 완료](회수 신청 실패 · 운송장 대기에서 운영이 실물을 확인하고 넘긴다는 확인 · 0143 p_no_tracking) */
export async function collectClaim(code: string, adminId: string | null = null, noTracking = false): Promise<ClaimOpsResult> {
	const { data, error } = await admin().rpc('myr_app_admin_claim_collected', { p_code: code.trim().toLowerCase(), p_admin: adminId, p_no_tracking: noTracking });
	if (error) {
		console.error('[claims] collected failed:', error.message);
		return fail('DB_ERROR');
	}
	const r = obj(data);
	const claim = claimFromJson(r?.request);
	if (!r || r.ok !== true || !claim) return fail(typeof r?.code === 'string' ? r.code : 'DB_ERROR');
	if (r.refund_now !== true) return { ok: true, already: r.already === true, claim };
	const refund = await refundClaim(claim, 'admin', null, adminId);
	const after = (await adminClaimByCode(claim.code)) ?? claim;
	return { ok: true, already: r.already === true, claim: after, refund };
}

export type ClaimAdminDecideResult =
	| { ok: true; claim: Claim; next: ClaimApproveNext | null; refund?: ClaimRefundOutcome; pickup?: PickupNow }
	| { ok: false; code: string; max?: number };

/** 운영 대행 승인 · 반려(0143 myr_app_admin_claim_decide — 크리에이터 승인과 같은 본문 · 처리한 쪽 admin · 운영 기록).
 *  고객 메일은 크리에이터 처리와 같다. 그 뒤 서버 값으로: 회수 없는 환불(refund_now)이면 바로 환불(2026-12-29 결정 — 실패하면 1번으로 세고 크론이 이어서) ·
 *  이벗 줄의 회수(pickup_now)면 크론을 기다리지 않고 바로 이벗 회수 신청(0142 requestClaimPickup) · 이벗 아닌 줄은 next manual(운영이 직접 회수 — 이벗을 부르지 않는다).
 *  next = 승인 뒤 일(0143 myr_claim_approve_next — 승인 창 option_next 와 같은 함수) · 결과 문구는 이 값으로 고른다 */
export async function decideClaimAsAdmin(adminId: string, code: string, body: ClaimDecideBody): Promise<ClaimAdminDecideResult> {
	const c = code.trim().toLowerCase();
	if (!CLAIM_CODE_RE.test(c)) return fail('NOT_FOUND');
	const { data, error } = await admin().rpc('myr_app_admin_claim_decide', { p_code: c, p_admin: adminId, p_decision: body.decision, p_resolution: body.resolution, p_message: body.message });
	if (error) {
		console.error('[claims] admin decide failed:', error.message);
		return fail('DB_ERROR');
	}
	const r = obj(data);
	const claim = claimFromJson(r?.request);
	if (!r || r.ok !== true || !claim) return fail(typeof r?.code === 'string' ? r.code : 'DB_ERROR', typeof r?.max === 'number' ? { max: r.max } : {});
	const quote = claim.needsRefund ? await claimQuote(claim, claim.deduction) : null;
	await notifyClaimDecided(claim, quote);
	const refund = r.refund_now === true ? await refundClaim(claim, 'admin', null, adminId) : undefined;
	const pickup = r.pickup_now === true ? await requestClaimPickup(claim.code, adminId) : undefined;
	const after = refund || pickup ? ((await adminClaimByCode(claim.code)) ?? claim) : claim;
	return { ok: true, claim: after, next: claimApproveNextOf(r.next), ...(refund ? { refund } : {}), ...(pickup ? { pickup } : {}) };
}

/** [송장 직접 입력](0144) — 이벗이 아닌 곳에서 보낸 교환 송장 → 배송 중(완료는 발송 10일 · 18시 크론) · 고객 메일(새 기록일 때만) · adminId = 운영 콘솔 세션 운영자.
 *  허용은 서버 myr_claim_reship_typable(상세 버튼 reship_typable 과 같은 함수) — 이벗 발주 뒤 EBUT_REGISTERED · 11시 발주 중 RESHIP_BUSY · 재발송할 차례가 아니면 NOT_READY */
export async function reshipClaim(code: string, courier: string, trackingNo: string, adminId: string | null = null): Promise<ClaimOpsResult> {
	const { data, error } = await admin().rpc('myr_app_admin_claim_reship', { p_code: code.trim().toLowerCase(), p_courier: courier, p_tracking_no: trackingNo, p_admin: adminId });
	if (error) {
		console.error('[claims] reship failed:', error.message);
		return fail('DB_ERROR');
	}
	const r = obj(data);
	const claim = claimFromJson(r?.request);
	if (!r || r.ok !== true || !claim) return fail(typeof r?.code === 'string' ? r.code : 'DB_ERROR');
	const already = r.already === true;
	const mailed = already ? false : (await notifyClaimReshipped(claim))?.ok === true;
	return { ok: true, already, claim, mailed };
}

/** 환불만 다시(운영 [환불 다시] · 크론) — 환불할 차례인 요청만(환불 실패 3번이어도 운영은 바로) · adminId = 운영 콘솔 세션 운영자 */
export async function retryClaimRefund(code: string, adminId: string | null = null): Promise<ClaimOpsResult> {
	const claim = await adminClaimByCode(code.trim().toLowerCase());
	if (!claim) return fail('NOT_FOUND');
	if (claim.step !== 'refund') return fail('NOT_READY');
	const refund = await refundClaim(claim, 'admin', null, adminId);
	return { ok: true, already: false, claim: (await adminClaimByCode(claim.code)) ?? claim, refund };
}

/** 크론 — 환불할 차례인 요청(오래된 순 · 20건 · 환불 실패 3번은 빼고 — 0143). 크리에이터 승인(파손 즉시 환불)은 여기서 처음 환불되고, 실패한 환불은 3번까지 다시.
 *  1분 = 운영 회수 확인(collectClaim)이 바로 부르는 환불과 겹치지 않을 여유(겹쳐도 토스 키 · claim_refunded 가 멱등) */
export async function retryClaimRefunds(): Promise<{ found: number; refunded: number; failed: string[] }> {
	const { data, error } = await admin().rpc('myr_app_claims_refund_due', { p_age: '1 minute', p_limit: 20 });
	if (error) {
		console.error('[claims] refund_due failed:', error.message);
		return { found: 0, refunded: 0, failed: [] };
	}
	const due = Array.isArray(data) ? (data as Record<string, unknown>[]) : [];
	let refunded = 0;
	const failed: string[] = [];
	for (const d of due) {
		const r = await retryClaimRefund(String(d.code ?? ''));
		if (r.ok && r.refund?.ok) refunded++;
		else failed.push(String(d.code ?? ''));
	}
	return { found: due.length, refunded, failed };
}

async function adminClaimByCode(code: string): Promise<Claim | null> {
	const { data, error } = await admin().from('myr_refund_requests').select('order_id').eq('code', code).maybeSingle();
	if (error || !data) return null;
	return (await claimsForOrder((data as { order_id: string }).order_id)).find((c) => c.code === code) ?? null;
}

/** 새 요청의 예상 차감(0099 myr_claim_open_deduction) — 단순 변심 환불이면 왕복 배송비 · 그 밖은 0. 처리 방법 기본 · 차감 규칙은 DB 한 곳(승인 myr_app_claim_decide 와 같은 함수).
 *  읽지 못하면 null(화면이 숫자를 짐작하지 않는다) */
export async function claimOpenDeduction(kind: string, reason: string): Promise<number | null> {
	const { data, error } = await admin().rpc('myr_claim_open_deduction', { p_kind: kind, p_reason: reason });
	if (error) {
		console.error('[claims] open deduction failed:', error.message);
		return null;
	}
	return typeof data === 'number' ? data : null;
}

/** 신청 화면의 사유 규칙 한 벌(0099 myr_app_claim_form_rules) — 사유 목록 · 사유별 요청 종류 · 사진 필수 · 단순 변심 기한 적용 · 왕복 배송비.
 *  요청 접수(myr_app_claim_open)와 같은 DB 함수가 정한다. 읽지 못하면 빈 규칙(화면은 사유를 고를 수 없고 안내만 — 규칙을 짐작하지 않는다) */
export async function claimFormRules(): Promise<ClaimFormRules> {
	const { data, error } = await admin().rpc('myr_app_claim_form_rules');
	if (error) {
		console.error('[claims] form rules failed:', error.message);
		return EMPTY_CLAIM_FORM_RULES;
	}
	return claimFormRulesFromJson(data);
}
