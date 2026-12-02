import { json } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import { hasAdmin } from '@sellery/myr-core/server/admin';
import { apiOperator } from '$lib/server/operator';
import { revealCreator } from '$lib/server/creators';

/**
 * POST /api/creators/[id]/reveal { kind } — 크리에이터 상세 연락처 · 사업자등록번호 · 정산 계좌 [보기](0135 `myr_app_admin_creator_reveal`).
 *   - kind = phone · biz_no · account(한 칸씩) · 운영자 세션만 · 열람한 운영자(p_admin)는 세션의 user id — 서버가 운영 처리 기록(0132)에 view_* 를 남긴다.
 *   - 원문은 이 응답에만 싣고 화면이 몇 초 보여 준 뒤 가린다(목록 · 상세 응답에는 가린 값만).
 */
export const POST: RequestHandler = async (event) => {
	const op = await apiOperator(event);
	if (op instanceof Response) return op;
	if (!hasAdmin()) return json({ ok: false, code: 'NO_SERVICE_KEY' }, { status: 503 });
	const body = (await event.request.json().catch(() => null)) as { kind?: unknown } | null;
	const kind = body?.kind === 'phone' || body?.kind === 'biz_no' || body?.kind === 'account' ? body.kind : null;
	if (!kind) return json({ ok: false, code: 'BAD_KIND' }, { status: 400 });
	const r = await revealCreator(event.params.id, kind, op.userId);
	if (!r.ok) return json(r, { status: r.code === 'NOT_FOUND' ? 404 : r.code === 'DB_ERROR' ? 500 : 400 });
	return json(r, { headers: { 'cache-control': 'no-store' } });
};
