import { describe, expect, it } from 'vitest';
import { csFailMessage } from '@sellery/myr-core/cs-rules';
import { agoText, answerFailText, csCountsFromJson, inquiryDetailView, inquiryListView, type AdminClaimBrief, type AdminInquiryDetail, type AdminInquiryRow } from '../lib/inquiry-view';

const prod = { id: 'p1', name: '포도 젤리', tile: 'x', icon: 'grape', thumb_url: null };
const seller = { id: 's1', name: '민지', handle: '@minji' };
const inq = (x: Partial<AdminInquiryRow> = {}): AdminInquiryRow => ({
	kind: 'inquiry', code: 'cs3410', status: 'OPEN', type: '배송 문의', waiting: true, overdue: false, mins: 32, buyer: '김**트',
	first_body: '언제 오나요', last_message_at: '2026-12-04T01:00:00Z', created_at: '2026-12-04T01:00:00Z', product: prod, seller, ...x
});
const claim = (x: Partial<AdminClaimBrief> = {}): AdminClaimBrief => ({
	kind: 'claim', code: 'rq120', claim_kind: 'refund', status: 'pending', reason: '단순 변심', qty: 1, waiting: true, overdue: false, rejected: false,
	due: { at: '2026-12-06T01:00:00Z', days: 2, overdue: false, urgent: false }, buyer: '박*', order_code: 'myr2461', created_at: '2026-12-04T01:00:00Z',
	decided_at: null, product: prod, option: '30포', seller, ...x
});
const list = (rows: (AdminInquiryRow | AdminClaimBrief)[], tab: 'open' | 'claims' | 'late' | 'answered' = 'open', q = '') =>
	inquiryListView({ tabs: { open: 2, claims: 1, late: 3, answered: 9 }, late: 3, answer_hours: 48, rows }, tab, q);

describe('지난 시간 글자 — 서버 분 그대로', () => {
	it('분 · 시간 · 일', () => {
		expect([agoText(0), agoText(32), agoText(125), agoText(3000), agoText(null)]).toEqual(['방금', '32분 전', '2시간 전', '2일 전', '—']);
	});
});

describe('목록 — 탭 이름 · 요약은 서버 기한 시간 · 칩은 서버 판정', () => {
	it('탭 · 요약', () => {
		const v = list([]);
		expect(v.tabs.map((t) => [t.name, t.count])).toEqual([['문의', 2], ['교환 · 환불', 1], ['48시간 넘은 미답변', 3], ['답변 완료', 9]]);
		expect(v.summary).toBe('48시간 넘은 미답변 3건');
		expect(inquiryListView({ tabs: { open: 0, claims: 0, late: 1, answered: 0 }, late: 1, answer_hours: 72, rows: [] }, 'late', '').summary).toBe('72시간 넘은 미답변 1건');
	});
	it('문의 칩 — 답변 대기(민트) · 기한 넘음(빨강) · 답변 완료 · 처리 종료', () => {
		expect(list([inq()]).rows[0].chips).toEqual([{ label: '32분 전', tone: 'mint' }]);
		expect(list([inq({ overdue: true, mins: 3000 })]).rows[0].chips).toEqual([{ label: '2일 전 · 48시간 넘음', tone: 'red' }]);
		expect(list([inq({ waiting: false, status: 'ANSWERED' })], 'answered').rows[0].chips).toEqual([{ label: '답변 완료', tone: 'grey' }]);
		expect(list([inq({ waiting: false, status: 'CLOSED' })], 'answered').rows[0].chips[0].label).toBe('처리 종료');
	});
	it('문의 줄 — 가린 고객 · 첫 질문 · 상품 · 크리에이터 · 상세 주소', () => {
		const r = list([inq()]).rows[0];
		expect([r.meta, r.title, r.sub, r.href]).toEqual(['CS3410 · 김**트', '언제 오나요', '포도 젤리 · 민지', '/cs/inquiries/cs3410?tab=open']);
	});
	it('요청 줄 — 종류 · 기한(서버 due) · 반려', () => {
		expect(list([claim()], 'claims').rows[0].chips).toEqual([{ label: '환불 요청', tone: 'orange' }, { label: 'D-2', tone: 'grey' }]);
		expect(list([claim({ overdue: true, due: { at: '', days: 0, overdue: true, urgent: true } })], 'late').rows[0].chips[1]).toEqual({ label: '답변 기한 지남', tone: 'red' });
		// 오늘 안에 끝나는 기한(남은 날 1 · urgent) — 크리에이터 콘솔 "오늘 안에 답변해주세요"와 같은 값
		expect(list([claim({ due: { at: '', days: 1, overdue: false, urgent: true } })], 'claims').rows[0].chips[1]).toEqual({ label: '오늘까지', tone: 'orange' });
		expect(list([claim({ waiting: false, rejected: true, due: null })], 'answered').rows[0].chips[1]).toEqual({ label: '반려', tone: 'grey' });
		const r = list([claim({ claim_kind: 'exchange' })], 'claims').rows[0];
		expect([r.title, r.sub, r.href]).toEqual(['포도 젤리 · 30포', '민지 · 단순 변심 · 1개', '/cs/rq120?from=inq&tab=claims']);
	});
	it('빈 목록 · 검색 결과 없음', () => {
		expect(list([], 'late').empty).toBe('오래 기다린 문의 · 요청이 없어요');
		expect(list([], 'open', '없는말').empty).toBe('검색 결과가 없어요');
	});
});

describe('상세 — 대화 · 문의 정보 · 대행 답변(서버 can_answer · body_max)', () => {
	const d = (x: Partial<AdminInquiryDetail> = {}): AdminInquiryDetail => ({
		row: inq(), can_answer: true, body_max: 2000, order_code: 'myr2461',
		messages: [
			{ id: 'm1', sender: 'customer', actor_role: 'customer', body: '언제 오나요', created_at: '2026-12-04T01:00:00Z' },
			{ id: 'm2', sender: 'seller', actor_role: 'admin', body: '내일 출발해요', created_at: '2026-12-04T02:00:00Z' }
		],
		...x
	});
	it('말풍선 이름 — 고객 · 크리에이터(운영 대행 표시)', () => {
		const v = inquiryDetailView(d(), 48);
		expect(v.msgs.map((m) => [m.who, m.name])).toEqual([['c', '고객'], ['s', '민지 · 운영 대행']]);
		expect(v.title).toBe('언제 오나요');
	});
	it('문의 정보 — 주문이 있으면 주문 줄', () => {
		expect(inquiryDetailView(d(), 48).info.map((i) => i.k)).toEqual(['문의번호', '문의 종류', '고객', '상품', '크리에이터', '주문']);
		expect(inquiryDetailView(d({ order_code: null }), 48).info.map((i) => i.k)).not.toContain('주문');
	});
	it('답변 칸 — 서버 값 그대로(답변 완료면 없음 · 한도 2000)', () => {
		expect(inquiryDetailView(d(), 48).reply.max).toBe(2000);
		expect(inquiryDetailView(d({ can_answer: false, row: inq({ waiting: false, status: 'ANSWERED' }) }), 48).canReply).toBe(false);
		// 돌아갈 탭은 화면 주소(?tab)로 — 글자 모듈은 탭을 다시 고르지 않는다
		expect('tab' in inquiryDetailView(d({ row: inq({ overdue: true }) }), 48)).toBe(false);
	});
});

describe('숫자 · 거절 문구', () => {
	it('숫자', () => {
		expect(csCountsFromJson({ answer_hours: 48, inquiry_waiting: 2, claim_waiting: 1, late: 3 })).toEqual({ answerHours: 48, inquiryWaiting: 2, claimWaiting: 1, late: 3, claimCollect: 0, claimCollectRefund: 0, claimCollectReship: 0, pickupFailed: 0, refundFailed: 0, reshipFailed: 0, claimsTodo: 0, inquiriesTodo: 0, todo: 0, urgent: false });
		expect(csCountsFromJson(null)).toBeNull();
	});
	it('답변은 한 번 — ANSWERED(운영 · 크리에이터 콘솔 같은 뜻)', () => {
		expect(answerFailText('ANSWERED')).toContain('이미 답변한 문의예요');
		expect(csFailMessage('ANSWERED')).toContain('이미 답변한 문의예요');
		expect(answerFailText('WHAT')).toBe('잠시 후 다시 시도해주세요');
	});
});
