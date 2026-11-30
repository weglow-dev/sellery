/** 지급 건 동작 창을 여는 곳 — 지급 목록 · 지급 건 상세 어디서든 같은 창(레이아웃의 PayoutModals 하나).
 *  [다시 보내기]는 토스 바로지급 접수 시간(영업일 08:00~15:00) 밖이면 창 없이 서버 문구만 보여 준다.
 *  [결과 조회]는 조회한 뒤 같은 자리에서 결과 창(queryDone)으로 바뀐다 */
import { server } from './mock/server.svelte';
import type { PayoutAction, PayoutQueryResult } from './mock/types';
import { app } from './state.svelte';

type Open = { action: Exclude<PayoutAction, 'openCreator'>; id: string } | { action: 'queryDone'; id: string; res: PayoutQueryResult };

class PayModal {
	open = $state<Open | null>(null);
	show(action: PayoutAction, id: string) {
		if (action === 'openCreator') return;
		if (action === 'resend' && server.resendClosed) return app.showToast(server.resendClosed, 'error');
		this.open = { action, id };
	}
	done(id: string, res: PayoutQueryResult) {
		this.open = { action: 'queryDone', id, res };
	}
	close() {
		this.open = null;
	}
}

export const payModal = new PayModal();
