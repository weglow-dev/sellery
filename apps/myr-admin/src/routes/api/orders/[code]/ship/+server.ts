import { json } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import { hasAdmin } from '@sellery/myr-core/server/admin';
import { normalizeTracking, parseShipInput, shipMessage } from '@sellery/myr-core/ship-rules';
import { apiOperator } from '$lib/server/operator';
import { shipOrder } from '$lib/server/ship';

/**
 * POST /api/orders/[code]/ship { mode, courier, trackingNo, from? } — 주문 상세 [송장 입력](mode ship · 안 보낸 줄만 — 이미 나간 다른 상자는 그대로)
 *   · [송장 정정](mode fix · from = 창에서 고른 상자의 송장 — 그 송장을 단 줄만 · 그사이 바뀌었으면 STALE_BOX)(0134 `myr_app_admin_ship`).
 *   - 운영자 세션만 · 처리한 운영자(p_admin)는 세션의 user id — 서버가 운영 처리 기록(ship · fix_ship)을 남긴다.
 *   - 허용은 버튼과 같은 서버 판정(myr_admin_order_can) — 아니면 WRONG_STATUS. 입력 형식(택배사 목록 · 운송장 숫자 8~30)은 여기서 먼저 보고 서버가 최종.
 *   - 새 기록 · 정정이면 고객 배송 시작 메일(공용 shipOrder) · 같은 송장이면 already(메일 없음).
 */
export const POST: RequestHandler = async (event) => {
	const op = await apiOperator(event);
	if (op instanceof Response) return op;
	if (!hasAdmin()) return json({ ok: false, code: 'NO_SERVICE_KEY', message: shipMessage('NO_SERVICE_KEY') }, { status: 503 });
	const body = (await event.request.json().catch(() => null)) as Record<string, unknown> | null;
	const mode = body?.mode === 'ship' || body?.mode === 'fix' ? body.mode : null;
	if (!mode) return json({ ok: false, code: 'BAD_MODE', message: shipMessage('BAD_MODE') }, { status: 400 });
	const from = mode === 'fix' && typeof body?.from === 'string' ? normalizeTracking(body.from) : '';
	if (mode === 'fix' && !from) return json({ ok: false, code: 'BAD_INPUT', field: 'from', message: '고칠 송장을 골라 주세요' }, { status: 400 });
	const parsed = parseShipInput({ ...(body ?? {}), orderCode: event.params.code });
	if (!parsed.ok) return json({ ok: false, code: 'BAD_INPUT', field: parsed.field, message: parsed.message }, { status: 400 });
	const r = await shipOrder(parsed.input, op.userId, mode, from || null);
	if (!r.ok) return json({ ok: false, code: r.code, message: shipMessage(r.code) }, { status: r.code === 'NOT_FOUND' ? 404 : r.code === 'DB_ERROR' ? 500 : 409 });
	return json({ ok: true, already: r.already, courier: r.courier, trackingNo: r.trackingNo });
};
