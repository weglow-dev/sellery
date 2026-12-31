/**
 * 운영 콘솔 제조금액 원장 쓰기 — 입력 해석 · 거절 문구 · 완료 문구(0147 `myr_app_admin_ledger_add` · `myr_app_admin_ledger_fix`).
 * `$env` · `$app` 을 import 하지 않는 순수 모듈 — `src/test/ledger-actions.test.ts`.
 * 금액 범위 · 정정할 수 있는 차수 · 상계 검사 · 보증금 · 보류 확정은 서버가 정한다. 여기서는 입력 형식(비었나 · 숫자인가)과 글자만.
 */
import { won } from './format';
import { amountRangeMessage, digitsOf } from './product-actions';

type Parsed<T> = { ok: true; value: T } | { ok: false; message: string };
const body = (v: unknown) => (v && typeof v === 'object' ? (v as Record<string, unknown>) : {});
const noteOf = (v: unknown) => (typeof v === 'string' ? v : '');

function amountOf(v: unknown): Parsed<number> {
	const n = digitsOf(v);
	if (n === null) return { ok: false, message: '제조금액을 적어 주세요' };
	if (Number.isNaN(n) || !Number.isSafeInteger(n)) return { ok: false, message: '제조금액은 숫자로 적어 주세요' };
	return { ok: true, value: n };
}

/** POST /api/ledgers/[id]/add 본문 — { amount, note? } */
export function parseLedgerAddInput(b: unknown): Parsed<{ amount: number; note: string }> {
	const x = body(b);
	const a = amountOf(x.amount);
	if (!a.ok) return a;
	return { ok: true, value: { amount: a.value, note: noteOf(x.note) } };
}

/** POST /api/ledgers/[id]/fix 본문 — { seq, amount, note? } */
export function parseLedgerFixInput(b: unknown): Parsed<{ seq: number; amount: number; note: string }> {
	const x = body(b);
	if (typeof x.seq !== 'number' || !Number.isInteger(x.seq) || x.seq < 1) return { ok: false, message: '정정할 차수를 골라 주세요' };
	const a = amountOf(x.amount);
	if (!a.ok) return a;
	return { ok: true, value: { seq: x.seq, amount: a.value, note: noteOf(x.note) } };
}

/** 서버 거절 코드 → 운영자에게 보일 문구(min · max · shortfall 은 거절 응답 값) */
export function ledgerMessage(code: string | undefined, x: { min?: number; max?: number; shortfall?: number } = {}): string {
	switch (code) {
		case 'NOT_FOUND':
			return '상품 또는 차수를 찾을 수 없어요 · 화면을 새로 고쳐 주세요';
		case 'WRONG_STATUS':
			return '제조금액을 넣을 수 없는 상품이에요 · 화면을 새로 고쳐 주세요';
		case 'BAD_AMOUNT':
			return amountRangeMessage(x.min, x.max);
		case 'BAD_NOTE':
			return x.max != null ? `메모는 ${x.max}자까지예요` : '메모를 확인해 주세요';
		case 'ALREADY_VOIDED':
			return '무효가 된 차수예요 · 화면을 새로 고쳐 주세요';
		case 'REFUNDED':
			return '보증금을 돌려준 차수는 정정할 수 없어요';
		case 'SAME':
			return '바뀐 내용이 없어요';
		case 'USED':
			return x.shortfall != null ? `이미 상계한 금액보다 작게는 고칠 수 없어요 · ${won(x.shortfall)} 모자라요` : '이미 상계한 금액보다 작게는 고칠 수 없어요';
		case 'NO_SERVICE_KEY':
			return '콘솔 서버 설정이 아직 끝나지 않았어요 · 잠시 후 다시 시도해 주세요';
		default:
			return '처리하지 못했어요 · 잠시 후 다시 시도해 주세요';
	}
}

/** 0147 myr_app_admin_ledger_add 응답 — held: 같이 확정한 보류 정산(없으면 null) */
export type LedgerAddDone = { seq: number; amount: number; deposit: number; first: boolean; remaining: number; held: { confirmed: number; payout: number } | null };
export function ledgerAddDoneMessage(r: LedgerAddDone): string {
	const base = `${r.seq}차 제조금액 ${won(r.amount)}을 더했어요 · 보증금 ${won(r.deposit)} 보관 중`;
	// 지급액은 서버 값 — 보류된 정산금에서 제조금액을 먼저 상계한 뒤 금액(0원일 수 있다)
	return r.held ? `${base} · 보류된 정산 ${r.held.confirmed}건을 확정했어요(제조금액 상계 뒤 다음 정산에서 ${won(r.held.payout)} 지급)` : base;
}

/** 0147 myr_app_admin_ledger_fix 응답 — kind note: 메모만 · amount: 잘못된 차수(from_seq)를 무효로 남기고 새 차수(seq) */
export type LedgerFixDone =
	| { kind: 'note'; seq: number }
	| { kind: 'amount'; from_seq: number; seq: number; before: number; amount: number; deposit: number; deposit_diff: number; remaining: number };
export function ledgerFixDoneMessage(r: LedgerFixDone): string {
	if (r.kind === 'note') return `${r.seq}차 메모를 고쳤어요`;
	const base = `${r.from_seq}차를 무효로 남기고 ${r.seq}차 ${won(r.amount)}으로 정정했어요 · 보증금 ${won(r.deposit)}`;
	// 보증금 차액은 서버 값(deposit_diff) — 더 받았으면 돌려주고 · 모자라면 더 받는다(운영이 따로)
	if (r.deposit_diff > 0) return `${base} · 보증금을 ${won(r.deposit_diff)} 더 받은 상태예요 — 크리에이터에게 따로 돌려주세요`;
	if (r.deposit_diff < 0) return `${base} · 보증금이 ${won(-r.deposit_diff)} 모자라요 — 추가로 받아 주세요`;
	return base;
}

/** [정정] 창 "한 번 더 확인" 한 줄 — 고른 차수의 지금 값과 입력이 다른 것만("제조금액 ₩600,000 → ₩650,000" · "메모 변경") · 비면 바뀐 게 없다(버튼 잠금) */
export function fixChanges(chosen: { amount: number; note: string } | null, amountIn: string, noteIn: string): string[] {
	if (!chosen) return [];
	const n = digitsOf(amountIn);
	const out: string[] = [];
	if (n !== null && !Number.isNaN(n) && n !== chosen.amount) out.push(`제조금액 ${won(chosen.amount)} → ${won(n)}`);
	if (noteIn.trim() !== chosen.note.trim()) out.push('메모 변경');
	return out;
}

/** 금액 칸 — 적는 대로 천 단위 쉼표 */
export const commaDigits = (s: string) => {
	const n = s.replace(/\D/g, '');
	return n ? Number(n).toLocaleString('ko-KR') : '';
};
