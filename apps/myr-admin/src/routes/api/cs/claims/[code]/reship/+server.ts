import { json } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import { hasAdmin } from '@sellery/myr-core/server/admin';
import { parseClaimReshipInput } from '@sellery/myr-core/claim-rules';
import { claimFailText, reshipToast } from '$lib/claim-view';
import { apiOperator } from '$lib/server/operator';
import { reshipClaim } from '$lib/server/claims';

/**
 * POST /api/cs/claims/[code]/reship { courier, trackingNo } — 교환 [송장 직접 입력] · [송장 정정](0144 myr_app_admin_claim_reship · 운영 처리 기록 reship).
 *   - 이벗이 아닌 곳에서 새 제품을 보냈을 때 — 이벗 교환 발주 전(발주 예정 · 발주 실패)이거나 직접 입력한 송장을 고칠 때만(버튼과 같은 서버 판정 myr_claim_reship_typable).
 *     이벗 발주 뒤면 EBUT_REGISTERED · 11시 크론이 발주하는 중(10분 잠금)이면 RESHIP_BUSY · 재발송할 차례가 아니면 NOT_READY.
 *   - 저장하면 배송 중 — 교환 완료는 발송 10일 뒤 18시 크론(바로 완료하지 않는다) · 새 송장이면 고객 메일(같은 송장이면 already).
 *   - 입력 형식(택배사 목록 · 운송장 숫자 8~30)은 여기서 먼저 보고 서버가 최종 · 운영자(p_admin)는 세션에서만.
 */
export const POST: RequestHandler = async (event) => {
	const op = await apiOperator(event);
	if (op instanceof Response) return op;
	if (!hasAdmin()) return json({ ok: false, code: 'NO_SERVICE_KEY', message: claimFailText('NO_SERVICE_KEY') }, { status: 503 });
	const body = (await event.request.json().catch(() => null)) as Record<string, unknown> | null;
	const parsed = parseClaimReshipInput(body);
	if (!parsed.ok) return json({ ok: false, code: 'BAD_INPUT', field: parsed.field, message: parsed.message }, { status: 400 });
	const r = await reshipClaim(event.params.code, parsed.input.courier, parsed.input.trackingNo, op.userId);
	if (!r.ok) return json({ ok: false, code: r.code, message: claimFailText(r.code) }, { status: r.code === 'NOT_FOUND' ? 404 : r.code === 'DB_ERROR' ? 500 : 409 });
	return json({ ok: true, toast: reshipToast({ already: r.already, mailed: r.mailed === true }) });
};
