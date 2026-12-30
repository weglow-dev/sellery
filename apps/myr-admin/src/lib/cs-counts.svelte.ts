/** CS 숫자(메뉴 배지 · 하위 화면 배지 · 요약 · 홈 칩) — 서버 값(0140 · 0143 myr_app_admin_cs_counts)을 담아 둔다.
 *  콘솔 레이아웃(첫 진입)과 고객 문의 · 교환 · 환불 목록(열 때)이 넣는다. 못 읽으면 null → 0. */
import type { AdminCsCounts } from './inquiry-view';

const ZERO: AdminCsCounts = { answerHours: 0, inquiryWaiting: 0, claimWaiting: 0, late: 0, claimCollect: 0, claimCollectRefund: 0, claimCollectReship: 0, pickupFailed: 0, refundFailed: 0, reshipFailed: 0, claimsTodo: 0, inquiriesTodo: 0, todo: 0, urgent: false };

class CsCounts {
	real = $state<AdminCsCounts | null>(null);
	get counts(): AdminCsCounts {
		return this.real ?? ZERO;
	}
	/** 메뉴 안 화면 고르기(시안 csSubs) — 배지는 서버 합계 그대로(claims_todo · inquiries_todo · 0143 — 메뉴 CS 배지 todo 와 같은 응답) */
	get subs(): { key: string; label: string; href: string; n?: number }[] {
		const c = this.counts;
		return [
			{ key: 'claims', label: '교환 · 환불', href: '/cs', n: c.claimsTodo },
			{ key: 'inquiries', label: '고객 문의', href: '/cs/inquiries', n: c.inquiriesTodo }
		];
	}
}

export const csCounts = new CsCounts();
