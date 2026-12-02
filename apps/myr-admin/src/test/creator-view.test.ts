import { describe, expect, it } from 'vitest';
import { accountLine, creatorCountsFromJson, creatorDetailView, creatorListView, creatorLogText, creatorLogView, SETTLE_NOTE_MAX, settleCheckMessage, settleDoneText, settleNoteError, stopBannerText, stopDoneText, stopMessage, stopNoteError, type AdminCreatorConsole, type AdminCreatorDetail, type AdminCreatorRow, type AdminCreatorSettle } from '../lib/creator-view';

const con = (x: Partial<AdminCreatorConsole> = {}): AdminCreatorConsole => ({
	waiting: true, stopped: false, settle: 'pending', toss: 'none', toss_ask: null, toss_ready: false, reauth: false, live: 2, total: 3,
	can: { verify: true, reject: true, stop: true, restore: false }, ...x
});
const row = (x: Partial<AdminCreatorRow> = {}): AdminCreatorRow => ({
	id: 'c1', name: '민지', handle: '@minji.routine', platform: 'instagram', avatar_url: null, joined_at: '2026-09-02T03:00:00Z', has_account: true, console: con(), ...x
});
const settle = (x: Partial<AdminCreatorSettle> = {}): AdminCreatorSettle => ({
	company: '민지루틴', ceo: '김민지', biz_no_masked: '***-**-30215', has_biz_no: true, bank: 'KB국민은행', holder: '민지루틴', account_masked: '****5678', has_account: true,
	tax_email: 'tax@minji.kr', status: 'pending', note: null, submitted_at: '2026-11-20T05:10:00Z', checked_at: null, hold: { code: 'settle_info', label: '사업자 · 정산 정보 확인 전' }, ...x
});
const detail = (r: AdminCreatorRow, s: Partial<AdminCreatorSettle> = {}, x: Partial<AdminCreatorDetail> = {}): AdminCreatorDetail => ({ row: r, settle: settle(s), phone: '010-****-2048', products: [], log: [], stop: null, ...x });

describe('목록 — 칩 · 상품 · 가입일은 서버 값으로', () => {
	const list = (rows: AdminCreatorRow[]) => creatorListView({ tabs: { all: 6, wait: 4, stopped: 1 }, rows }, 'all');
	it('탭 이름 · 숫자는 서버 숫자', () => {
		expect(list([]).tabs).toEqual([
			{ id: 'all', name: '전체', count: 6 },
			{ id: 'wait', name: '대기', count: 4 },
			{ id: 'stopped', name: '정지', count: 1 }
		]);
		expect(creatorListView({ tabs: { all: 0, wait: 0, stopped: 0 }, rows: [] }, 'wait').empty).toBe('확인이나 인증을 기다리는 크리에이터가 없어요');
	});
	it('줄 — 상품 수 · 채널 · 가입일(한국 날짜) · 상세 링크', () => {
		const r = list([row()]).rows[0];
		expect([r.prod, r.channel, r.joined, r.href]).toEqual(['판매 중 2개 · 전체 3개', '인스타그램', '9월 2일', '/creators/c1']);
	});
	it('칩 — 확인 대기는 "사업자 정보 확인 대기" · 확인 완료면 칩 없음(정상)', () => {
		expect(list([row()]).rows[0].chips).toEqual([{ label: '사업자 정보 확인 대기', tone: 'orange' }]);
		expect(list([row({ console: con({ settle: 'verified', toss_ask: null }) })]).rows[0].chips).toEqual([]);
	});
	it('칩 — 토스 할 일 · 토스 인증 대기 · 정지', () => {
		expect(list([row({ console: con({ settle: 'toss', toss_ask: 'auth' }) })]).rows[0].chips).toEqual([{ label: '토스 본인인증 대기', tone: 'orange' }]);
		expect(list([row({ console: con({ settle: 'toss', toss_ask: null }) })]).rows[0].chips).toEqual([{ label: '토스 인증 대기', tone: 'red' }]);
		expect(list([row({ console: con({ settle: 'verified', toss_ask: 'kyc', stopped: true }) })]).rows[0].chips).toEqual([
			{ label: '토스 추가 인증 필요', tone: 'red' },
			{ label: '정지', tone: 'red' }
		]);
		expect(list([row({ console: con({ settle: 'none' }) })]).rows[0].chips).toEqual([{ label: '사업자 정보 미입력', tone: 'red' }]);
	});
	it('아바타 — 사진이 있으면 사진 · 없으면 이니셜', () => {
		expect(list([row({ avatar_url: 'https://x/a.png' })]).rows[0].avatar.img).toBe('https://x/a.png');
		expect(list([row()]).rows[0].avatar.initial).toBe('민');
	});
});

describe('상세 — 가린 값 · 안내 · 토스 · 버튼', () => {
	it('사업자 정보 — 가린 값만 · 계좌는 은행 · 가린 계좌 · 예금주', () => {
		const v = creatorDetailView(detail(row()));
		expect(v.biz.info).toMatchObject({ firm: '민지루틴', bizNo: '***-**-30215', owner: '김민지', account: { masked: 'KB국민은행 · ****5678 · 민지루틴', bank: 'KB국민은행', holder: '민지루틴' } });
		// [보기] 원문도 같은 모양 — 가려진 숫자만 바뀐다
		expect(accountLine('KB국민은행', '123456785678', '민지루틴')).toBe('KB국민은행 · 123456785678 · 민지루틴');
		expect(v.basic.phone).toBe('010-****-2048');
		expect(v.biz.hold).toBe('사업자 · 정산 정보 확인 전');
	});
	it('안내 — 확인 대기 · 재인증 · 다시 입력 요청 · 미입력 · 토스 인증 대기', () => {
		expect(creatorDetailView(detail(row())).biz.note).toBe('새로 제출한 정보예요 · 확인해 주세요');
		expect(creatorDetailView(detail(row({ console: con({ reauth: true }) }))).biz.note).toContain('토스에 다시 등록');
		expect(creatorDetailView(detail(row({ console: con({ settle: 'rejected' }) }), { status: 'rejected', note: '예금주가 달라요' })).biz.note).toBe('다시 입력 요청 사유 | 예금주가 달라요');
		const none = creatorDetailView(detail(row({ console: con({ settle: 'none' }) }), { status: 'none', has_biz_no: false, has_account: false }));
		expect([none.biz.info, none.biz.noteGrey, none.toss]).toEqual([null, true, null]);
		expect(creatorDetailView(detail(row(), { status: 'toss' })).biz.note).toBe('크리에이터가 토스 본인인증을 하면 자동으로 확인 완료로 바뀌어요');
	});
	it('토스 지급대행 — 카드 상태별 글자', () => {
		expect(creatorDetailView(detail(row({ console: con({ toss: 'wait' }) }))).toss).toMatchObject({ chip: { label: '토스 본인인증 대기' }, state: { text: '본인인증 대기', tone: 'orange' } });
		expect(creatorDetailView(detail(row({ console: con({ toss: 'approved' }) }))).toss).toMatchObject({ limit: '한도 없음', note: null });
		expect(creatorDetailView(detail(row({ console: con({ toss: 'corporate' }) }))).toss?.state.text).toBe('지급 가능 · 법인');
		// 셀러 등록 전(사업자번호는 있음) — 크리에이터가 토스에서 할 일(toss_ask)로 안내를 나눈다
		expect(creatorDetailView(detail(row({ console: con({ toss: 'none', toss_ask: 'waiting' }) }))).toss?.note).toBe('토스 응답을 기다리고 있어요 · 보통 몇 분 안에 결과가 와요');
		expect(creatorDetailView(detail(row({ console: con({ toss: 'none', toss_ask: 'register' }) }))).toss?.note).toContain('[다시 등록하기]');
		expect(creatorDetailView(detail(row({ console: con({ toss: 'none', toss_ask: null }) }))).toss?.note).toBe('토스 등록을 기다리고 있어요 · 등록되면 대표자 휴대폰으로 본인인증 문자가 가요');
		// 한도 문구는 크리에이터 콘솔과 같은 공용 문구(토스 문서 "주간 1천만원 미만")
		expect(creatorDetailView(detail(row({ console: con({ toss: 'partial' }) }))).toss?.limit).toBe('한 주에 1,000만 원 미만');
		expect(creatorDetailView(detail(row({ console: con({ toss: 'kyc' }) }))).toss?.note).toContain('한 주에 1,000만 원 이상 받게 되어 추가 인증이 필요해요');
	});
	it('머리 칩 — 활성/정지 + 상태', () => {
		expect(creatorDetailView(detail(row())).headChips.map((c) => c.label)).toEqual(['활성', '확인 대기']);
		expect(creatorDetailView(detail(row({ console: con({ stopped: true, settle: 'verified', can: { verify: false, reject: false, stop: false, restore: true } }) }))).headChips.map((c) => c.label)).toEqual(['정지']);
	});
	it('버튼 · 안내는 서버 can 그대로', () => {
		const v = creatorDetailView(detail(row()));
		expect([v.can.verify, v.can.stop, v.sideNote]).toEqual([true, true, '사업자 정보가 확인돼야 지급 보류가 풀려요']);
		expect(creatorDetailView(detail(row({ console: con({ settle: 'verified', can: { verify: false, reject: false, stop: true, restore: false } }) }), { status: 'verified' })).sideNote).toBeNull();
	});
	it('상품 표 — 상태 칩 · 가격 · 재고는 상품 행 값', () => {
		const p = { id: 'p1', name: '포도 젤리', status: 'listed', price: 32000, stock_left: 12 } as unknown as AdminCreatorDetail['products'][number];
		expect(creatorDetailView(detail(row(), {}, { products: [p] })).products).toEqual([{ id: 'p1', href: '/products/p1', name: '포도 젤리', chip: { label: '판매 중', tone: 'mint' }, priceText: '₩32,000', stockText: '12개' }]);
	});
});

describe('처리 이력 · 숫자', () => {
	it('이력 글자', () => {
		expect(creatorLogText({ action: 'joined_invite', detail: {} })).toBe('초대 링크로 가입했어요');
		expect(creatorLogText({ action: 'settle_checked', detail: { status: 'rejected' } })).toBe('사업자 정보 다시 입력 요청');
		expect(creatorLogText({ action: 'settle_checked', detail: { status: 'toss' } })).toBe('사업자 정보 확인 완료 · 토스 인증 대기');
		expect(creatorLogText({ action: 'view_account', detail: {} })).toBe('정산 계좌 열람');
		expect(creatorLogText({ action: 'something_new', detail: {} })).toBe('something_new');
	});
	it('순서 그대로 · 누가', () => {
		expect(creatorLogView([{ at: '2026-11-20T05:10:00Z', by: 'auto', action: 'settle_submit', detail: {} }, { at: '2026-11-21T01:00:00Z', by: 'operator', action: 'view_biz_no', detail: {} }])).toEqual([
			{ at: '11월 20일 오후 2:10', text: '사업자 · 정산 정보를 제출했어요', who: '자동' },
			{ at: '11월 21일 오전 10:00', text: '사업자등록번호 열람', who: '운영' }
		]);
	});
	it('홈 숫자', () => {
		expect(creatorCountsFromJson({ settle_wait: 2, toss_wait: 1, invite_ask: 3 })).toEqual({ settleWait: 2, tossWait: 1, inviteAsk: 3 });
		expect(creatorCountsFromJson(null)).toBeNull();
	});
});

describe('확인 완료 · 다시 입력 요청 창(0136)', () => {
	it('보낼 제출 시각 = 화면에 띄운 서버 값', () => {
		expect(creatorDetailView(detail(row())).settle.at).toBe('2026-11-20T05:10:00Z');
	});
	it('확인 창 안내 — 기본 · 재인증 · 토스 인증 대기(시범운영)', () => {
		expect(creatorDetailView(detail(row())).settle.verifyInfo).toBe('확인하면 사업자 정보 때문에 걸린 지급 보류가 풀려요');
		expect(creatorDetailView(detail(row({ console: con({ reauth: true }) }))).settle.verifyInfo).toContain('토스에 다시 등록되고');
		expect(creatorDetailView(detail(row({ console: con({ settle: 'toss' }) }), { status: 'toss' })).settle.verifyInfo).toContain('시범운영(테스트 키)');
		expect(creatorDetailView(detail(row())).settle.rejectInfo).toContain('사유가 보이고');
	});
	it('사유 — 입력 형식만(있음 · 300자)', () => {
		expect(settleNoteError('  ')).toBe('사유를 적어 주세요');
		expect(settleNoteError('예금주를 바꿔 주세요')).toBeNull();
		expect(settleNoteError('가'.repeat(SETTLE_NOTE_MAX))).toBeNull();
		expect(settleNoteError('가'.repeat(SETTLE_NOTE_MAX + 1))).toBe('사유는 300자까지 쓸 수 있어요');
	});
	it('거절 코드 → 창 안 문구 · 모르는 코드는 다시 시도', () => {
		expect(settleCheckMessage('STALE')).toContain('다시 냈어요');
		expect(settleCheckMessage('TOSS_REJECTED')).toContain('[다시 입력 요청]');
		expect(settleCheckMessage('TOSS_FAILED')).toContain('확인하지 않았어요');
		expect(settleCheckMessage('NOT_PENDING')).toContain('새로고침');
		expect(settleCheckMessage('WHAT')).toBe('잠시 후 다시 시도해주세요');
		expect(settleCheckMessage(undefined)).toBe('잠시 후 다시 시도해주세요');
	});
	it('처리 뒤 토스트 — 결과 상태 · 토스 반영', () => {
		expect(settleDoneText({ status: 'verified', toss: 'none' })).toBe('사업자 정보를 확인 완료했어요');
		expect(settleDoneText({ status: 'verified', toss: 'synced' })).toBe('사업자 정보를 확인 완료했어요 · 토스에 바뀐 정보를 반영했어요');
		expect(settleDoneText({ status: 'toss', toss: 'none' })).toContain('토스 본인인증을 마치면');
		expect(settleDoneText({ status: 'rejected', toss: 'none' })).toBe('다시 입력 요청을 보냈어요');
	});
	it('처리 이력 — 운영 기록 줄(확인 결과 · 사유)', () => {
		expect(creatorLogText({ action: 'settle_verify', detail: { status: 'verified' } })).toBe('사업자 정보 확인 완료');
		expect(creatorLogText({ action: 'settle_verify', detail: { status: 'toss' } })).toBe('사업자 정보 확인 완료 · 토스 인증 대기');
		expect(creatorLogText({ action: 'settle_reject', detail: { note: '예금주가 달라요' } })).toBe('사업자 정보 다시 입력 요청 | 예금주가 달라요');
		expect(creatorLogText({ action: 'settle_reject', detail: {} })).toBe('사업자 정보 다시 입력 요청');
	});
});

describe('정지 · 복구(0137)', () => {
	it('정지 안내 — 언제(한국 시각) · 운영 · 사유 · 기록 없는 예전 정지', () => {
		expect(stopBannerText({ at: '2026-12-02T06:10:00Z', note: '허위 광고 신고 확인 중' })).toBe('정지 · 12월 2일 오후 3:10 · 운영 | 허위 광고 신고 확인 중');
		expect(stopBannerText({ at: null, note: null })).toBe('정지 · 처리 기록이 없어요(예전 스크립트로 정지)');
	});
	it('상세 — 정지 안내는 서버 값이 있을 때만', () => {
		expect(creatorDetailView(detail(row())).stopBanner).toBeNull();
		expect(creatorDetailView(detail(row({ console: con({ stopped: true }) }), {}, { stop: { at: '2026-12-02T06:10:00Z', note: '사유' } })).stopBanner).toContain('운영 | 사유');
	});
	it('사유 형식 · 거절 문구 · 처리 뒤 토스트', () => {
		expect(stopNoteError(' ')).toBe('사유를 적어 주세요');
		expect(stopMessage('WRONG_STATUS')).toContain('새로고침');
		expect(stopMessage('WHAT')).toBe('잠시 후 다시 시도해주세요');
		expect(stopDoneText(true)).toContain('내려갔어요');
		expect(stopDoneText(false)).toContain('다시 보여요');
	});
	it('처리 이력 — 정지(사유) · 복구', () => {
		expect(creatorLogText({ action: 'stop', detail: { note: '허위 광고' } })).toBe('정지 | 허위 광고');
		expect(creatorLogText({ action: 'restore', detail: {} })).toBe('복구');
	});
});
