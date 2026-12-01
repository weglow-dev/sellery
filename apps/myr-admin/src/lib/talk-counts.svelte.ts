/** 파트너팀 톡 숫자(홈 · 메뉴 배지 · 머리 아이콘) — 서버 값(0131 myr_app_admin_partner_counts)을 담아 둔다.
 *  콘솔 레이아웃(첫 진입)과 톡 화면(열 때 · 답장 뒤)이 넣는다. 못 읽으면 null → 0 으로 보인다(배지가 화면을 막지 않게). */
import type { AdminTalkCounts } from './talk-view';

class TalkCounts {
	real = $state<AdminTalkCounts | null>(null);
	get counts() {
		return { waiting: this.real?.waiting ?? 0 };
	}
}

export const talk = new TalkCounts();
