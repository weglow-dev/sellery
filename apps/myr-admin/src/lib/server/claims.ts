/**
 * 운영 콘솔 교환 · 환불(0143 · 0144) — 목록 · 상세 · 대행 승인/반려 · 회수 완료 · 회수 다시 신청 · 환불 다시 · 교환 송장 직접 입력. service role 로 부른다 —
 * **부르기 전에 호출자가 requireOperator · apiOperator 로 운영자를 확인한다**(RPC 는 service_role 만 · 운영자 id 는 세션에서만).
 * 응답 판정 값은 그대로 넘기고, 화면 모양은 `$lib/claim-view`(순수)가 만든다.
 * 처리는 공용 함수(`@sellery/myr-core/server/claims` · `ebut-pickup`) — 크리에이터 승인 · 샵 크론과 같은 RPC · 같은 고객 메일 · 같은 refundItems.
 */
import './env';
import { admin } from '@sellery/myr-core/server/admin';
import { CLAIM_CODE_RE, claimFromJson, claimOptionNextFromJson } from '@sellery/myr-core/claim-rules';
import { claimQuotes, collectClaim, decideClaimAsAdmin, reshipClaim, retryClaimRefund } from '@sellery/myr-core/server/claims';
import { requestClaimPickup } from '@sellery/myr-core/server/ebut-pickup';
import { signRefundPhotos } from '@sellery/myr-core/server/refund-photos';
import { collectModeOf, type AdminClaimDetail, type AdminClaimList, type AdminClaimLog, type AdminClaimRow, type ClaimTab } from '$lib/claim-view';

export { collectClaim, decideClaimAsAdmin, requestClaimPickup, reshipClaim, retryClaimRefund };

export async function listClaims(tab: ClaimTab, q: string): Promise<AdminClaimList> {
	const { data, error } = await admin().rpc('myr_app_admin_claim_list', { p_tab: tab, p_q: q || null });
	if (error) throw new Error(`admin claim list failed: ${error.message}`);
	const r = data as { ok: boolean; code?: string } & Partial<AdminClaimList>;
	if (!r?.ok) throw new Error(`admin claim list rejected: ${r?.code}`);
	return { tabs: r.tabs as AdminClaimList['tabs'], collect: r.collect ?? 0, collect_refund: r.collect_refund ?? 0, collect_reship: r.collect_reship ?? 0, rows: r.rows ?? [] };
}

/** 상세 — 없으면 null · 사진 서명 URL(실패한 사진은 뺀다) · 예상 환불 금액(실제 환불과 같은 refundQuote) · 처리 방법마다 승인 뒤 일(option_next) · [회수 완료] 방법(collect_mode) · [송장 직접 입력](reship_typable) */
export async function getClaim(code: string): Promise<AdminClaimDetail | null> {
	const c = code.trim().toLowerCase();
	if (!CLAIM_CODE_RE.test(c)) return null;
	const { data, error } = await admin().rpc('myr_app_admin_claim', { p_code: c });
	if (error) throw new Error(`admin claim failed: ${error.message}`);
	const r = data as { ok: boolean; row?: AdminClaimRow; request?: unknown; message_max?: number; collect_mode?: unknown; reship_typable?: unknown; option_next?: unknown; log?: AdminClaimLog[] };
	const claim = r?.ok ? claimFromJson(r.request) : null;
	if (!r?.ok || !r.row || !claim) return null;
	const [signed, quotes] = await Promise.all([signRefundPhotos(claim.photos), claimQuotes(claim)]);
	return {
		row: r.row,
		claim,
		messageMax: r.message_max ?? 0,
		collectMode: collectModeOf(r.collect_mode),
		optionNext: claimOptionNextFromJson(r.option_next),
		reshipTypable: r.reship_typable === true,
		log: r.log ?? [],
		photoUrls: claim.photos.map((p) => signed.get(p)).filter((u): u is string => !!u),
		quotes
	};
}
