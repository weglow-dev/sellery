/** 크리에이터 숫자(홈 처리할 일 · 메뉴 배지) — 서버 값(0135 myr_app_admin_creator_counts)을 담아 둔다.
 *  콘솔 레이아웃(첫 진입)과 크리에이터 목록(열 때)이 넣는다. 못 읽으면 null → 0 으로 보인다(배지가 화면을 막지 않게). */
import type { AdminCreatorCounts } from './creator-view';

class CreatorCounts {
	real = $state<AdminCreatorCounts | null>(null);
	get counts() {
		return { settleWait: this.real?.settleWait ?? 0, tossWait: this.real?.tossWait ?? 0, inviteAsk: this.real?.inviteAsk ?? 0 };
	}
}

export const creatorCounts = new CreatorCounts();
