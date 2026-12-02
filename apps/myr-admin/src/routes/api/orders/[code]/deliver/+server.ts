import { json } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import { hasAdmin } from '@sellery/myr-core/server/admin';
import { deliverMessage, parseDeliverInput } from '@sellery/myr-core/ship-rules';
import { apiOperator } from '$lib/server/operator';
import { deliverOrder } from '$lib/server/ship';

/**
 * POST /api/orders/[code]/deliver { date } — 주문 상세 [배송 완료로 기록](0134 `myr_app_admin_deliver` · 그 주문의 배송 중 줄 전부).
 *   - 운영자 세션만 · 처리한 운영자(p_admin)는 세션의 user id — 서버가 운영 처리 기록(deliver)을 남긴다.
 *   - date = 실제 배송일 YYYY-MM-DD(필수 · 한국 시간 그날 정오로). 발송일 이후 · 오늘 이전은 서버가 본다(myr_deliver_date_ok — 거절이면 BAD_DATE + 발송 시각).
 */
export const POST: RequestHandler = async (event) => {
	const op = await apiOperator(event);
	if (op instanceof Response) return op;
	if (!hasAdmin()) return json({ ok: false, code: 'NO_SERVICE_KEY', message: deliverMessage('NO_SERVICE_KEY') }, { status: 503 });
	const body = (await event.request.json().catch(() => null)) as Record<string, unknown> | null;
	if (!body?.date) return json({ ok: false, code: 'BAD_INPUT', field: 'date', message: '실제 배송일을 골라 주세요' }, { status: 400 });
	const parsed = parseDeliverInput({ ...body, orderCode: event.params.code });
	if (!parsed.ok) return json({ ok: false, code: 'BAD_INPUT', field: parsed.field, message: parsed.message }, { status: 400 });
	const r = await deliverOrder(parsed.input, op.userId);
	if (!r.ok) return json({ ok: false, code: r.code, shippedAt: r.shippedAt ?? null, message: deliverMessage(r.code) }, { status: r.code === 'NOT_FOUND' ? 404 : r.code === 'DB_ERROR' ? 500 : 409 });
	return json(r);
};
