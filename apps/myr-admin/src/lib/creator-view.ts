/**
 * 운영 콘솔 크리에이터 화면 — 서버 응답(0135 `myr_app_admin_creators` · `myr_app_admin_creator`)을 화면 모양으로(목록 · 상세 · 처리 이력)
 * · 사업자 정보 확인 완료 · 다시 입력 요청 창 글자(0136 `/api/creators/[id]/settle`) · 정지 · 복구 창 · 정지 안내(0137 `/api/creators/[id]/stop`).
 * `$env` · `$app` 을 import 하지 않는 순수 모듈 — `src/test/creator-view.test.ts`.
 * 판정(대기 · 정지 · 사업자 정보 상태 · 토스 카드 상태 · 크리에이터가 할 일 · 상품 수 · 버튼 · 가림)은 서버 `console` · `settle` 값을 그대로 쓰고,
 * 여기서는 글자 · 칩만 고른다(백엔드 원칙 1). 사업자 · 정산 정보는 크리에이터 콘솔과 같은 응답(myr_settle_info_json).
 */
import { creatorStyle } from '@sellery/myr-core/creator';
import { TOSS_KYC_REASON, TOSS_PARTIAL_LIMIT } from '@sellery/myr-core/toss-payout-rules';
import { won } from './format';
import { kstDay } from './order-view';
import { kstStamp, platformName, productStatusChip, productStockText, type AdminProductRow } from './product-view';
import type { Chip, LogEntry, Tone } from './mock/types';

export type CreatorTab = 'all' | 'wait' | 'stopped';
export const CREATOR_TABS: CreatorTab[] = ['all', 'wait', 'stopped'];
export const isCreatorTab = (v: unknown): v is CreatorTab => CREATOR_TABS.includes(v as CreatorTab);

export type SettleStatus = 'none' | 'pending' | 'verified' | 'rejected' | 'toss';
/** 0124 myr_toss_card_state */
export type TossState = 'none' | 'rejected' | 'wait' | 'partial' | 'kyc' | 'approved' | 'corporate';
/** 0124 myr_toss_creator_ask — 크리에이터가 토스에서 할 일 */
export type TossAsk = 'auth' | 'kyc' | 'fix' | 'waiting' | 'register' | null;

/** 0135 myr_admin_creator_console */
export type AdminCreatorConsole = {
	waiting: boolean;
	stopped: boolean;
	settle: SettleStatus;
	toss: TossState;
	toss_ask: TossAsk;
	toss_ready: boolean;
	/** 확인하면 토스에 다시 등록돼 본인인증을 다시 해야 한다(사업자번호 · 대표자 변경) */
	reauth: boolean;
	live: number;
	total: number;
	/** 버튼 — 확인 · 다시 입력 요청(0136 · 토스 인증 대기 확인은 지급대행 테스트 키일 때만) · 정지 · 복구(5c). RPC 허용도 같은 함수(myr_admin_creator_can) */
	can: { verify: boolean; reject: boolean; stop: boolean; restore: boolean };
};
/** 0135 myr_admin_creator_row */
export type AdminCreatorRow = {
	id: string;
	name: string;
	handle: string;
	platform: string | null;
	avatar_url: string | null;
	joined_at: string;
	has_account: boolean;
	console: AdminCreatorConsole;
};
export type AdminCreatorList = { tabs: Record<CreatorTab, number>; rows: AdminCreatorRow[] };

/** 0126 myr_settle_info_json — 크리에이터 콘솔과 같은 응답(운영 상세가 쓰는 칸만) */
export type AdminCreatorSettle = {
	company: string | null;
	ceo: string | null;
	biz_no_masked: string | null;
	has_biz_no: boolean;
	bank: string | null;
	holder: string | null;
	account_masked: string | null;
	has_account: boolean;
	tax_email: string | null;
	status: SettleStatus;
	note: string | null;
	submitted_at: string | null;
	checked_at: string | null;
	hold: { code: string; label: string } | null;
};
export type AdminCreatorLog = { at: string; by: 'auto' | 'operator'; action: string; detail: { status?: SettleStatus; note?: string } };
export type AdminCreatorDetail = {
	row: AdminCreatorRow;
	settle: AdminCreatorSettle;
	/** 가린 연락처(0133 myr_mask_phone) — 원문은 [보기] 때만 */
	phone: string | null;
	products: AdminProductRow[];
	log: AdminCreatorLog[];
	/** 정지 안내(0137 myr_admin_creator_stop_info) — 정지가 아니면 null · 기록 없는 예전 정지는 at · note 가 null */
	stop: { at: string | null; note: string | null } | null;
};
/** [보기] 칸 — 0135 myr_app_admin_creator_reveal */
export type RevealKind = 'phone' | 'biz_no' | 'account';

/* ---------------- 공통 글자 ---------------- */

const TAB_NAME: Record<CreatorTab, string> = { all: '전체', wait: '대기', stopped: '정지' };
const EMPTY: Record<CreatorTab, string> = { all: '크리에이터가 없어요', wait: '확인이나 인증을 기다리는 크리에이터가 없어요', stopped: '정지한 크리에이터가 없어요' };

/** 사업자 정보 상태 칩 — 서버 상태 그대로(토스 인증 대기 = 운영 확인은 끝났고 크리에이터 토스 본인인증 차례) */
const SETTLE_CHIP: Record<SettleStatus, Chip> = {
	none: { label: '미입력', tone: 'red' },
	pending: { label: '확인 대기', tone: 'orange' },
	verified: { label: '확인 완료', tone: 'grey' },
	rejected: { label: '다시 입력 요청', tone: 'red' },
	toss: { label: '토스 인증 대기', tone: 'red' }
};
/** 목록 · 머리의 사업자 정보 칩 — 상태별 표(확인 완료 · 토스 인증 대기는 이 칩 대신 없음 / 토스 칩) */
const SETTLE_STATE_CHIP: Record<SettleStatus, Chip | null> = {
	none: SETTLE_CHIP.none,
	pending: SETTLE_CHIP.pending,
	rejected: SETTLE_CHIP.rejected,
	verified: null,
	toss: null
};
/** 사업자 정보는 끝났고 토스 할 일 칩도 없을 때 보일 칩(토스 인증 대기) — 상태별 표 */
const SETTLE_AFTER_CHIP: Record<SettleStatus, Chip | null> = { none: null, pending: null, rejected: null, verified: null, toss: SETTLE_CHIP.toss };
/** 크리에이터가 토스에서 할 일 칩(0124 toss_ask) — 할 일이 없으면 칩 없음 */
const ASK_CHIP: Partial<Record<NonNullable<TossAsk>, Chip>> = {
	auth: { label: '토스 본인인증 대기', tone: 'orange' },
	kyc: { label: '토스 추가 인증 필요', tone: 'red' },
	fix: { label: '토스 정보 확인 필요', tone: 'red' }
};
/** 토스 지급대행 칸 — 카드 상태(0124 myr_toss_card_state)별 칩 · 상태 글자 · 한도 · 안내 */
const TOSS_CARD: Record<TossState, { chip: Chip; state: string; tone: Tone | 'plain'; limit: string | null; note: string | null }> = {
	approved: { chip: { label: '토스 지급 가능', tone: 'grey' }, state: '지급 가능', tone: 'plain', limit: '한도 없음', note: null },
	partial: { chip: { label: '토스 지급 가능', tone: 'grey' }, state: '지급 가능', tone: 'plain', limit: TOSS_PARTIAL_LIMIT, note: null },
	corporate: { chip: { label: '토스 지급 가능', tone: 'grey' }, state: '지급 가능 · 법인', tone: 'plain', limit: TOSS_PARTIAL_LIMIT, note: null },
	wait: { chip: { label: '토스 본인인증 대기', tone: 'orange' }, state: '본인인증 대기', tone: 'orange', limit: '인증 전에는 지급할 수 없어요', note: '토스 본인인증 전이라 지급 보류, 크리에이터가 인증하면 자동으로 지급 대기가 돼요' },
	kyc: { chip: { label: '토스 추가 인증 필요', tone: 'red' }, state: '추가 인증 필요', tone: 'red', limit: '인증 전에는 지급할 수 없어요', note: `${TOSS_KYC_REASON} · 토스페이먼츠가 보낸 이메일에서 인증을 마칠 때까지 지급이 모두 막혀요` },
	rejected: { chip: { label: '토스 정보 확인 필요', tone: 'red' }, state: '정보 확인 필요', tone: 'red', limit: '고칠 때까지 지급할 수 없어요', note: '토스가 사업자번호나 계좌를 받아들이지 않았어요 · 크리에이터가 내 정보에서 고쳐야 해요' },
	none: { chip: { label: '토스 셀러 등록 전', tone: 'grey' }, state: '셀러 등록 전', tone: 'grey', limit: null, note: '토스 등록을 기다리고 있어요 · 등록되면 대표자 휴대폰으로 본인인증 문자가 가요' }
};
/** 카드 상태 · 크리에이터가 토스에서 할 일(서버 toss_ask)별 안내 — 셀러 등록 전(사업자번호는 있음)만 나눈다(크리에이터 콘솔 토스 카드와 같은 구분) */
const TOSS_ASK_NOTE: Partial<Record<TossState, Partial<Record<NonNullable<TossAsk>, string>>>> = {
	none: {
		waiting: '토스 응답을 기다리고 있어요 · 보통 몇 분 안에 결과가 와요',
		register: '토스 셀러 등록이 끝나지 않았어요 · 크리에이터가 내 정보에서 [다시 등록하기]를 눌러야 해요'
	}
};
/** 사업자 · 정산 정보 칸 안내 — 상태별 표(재인증 여부 · 반려 사유는 서버 값) */
const BIZ_NOTE: Record<SettleStatus, ((s: AdminCreatorSettle, k: AdminCreatorConsole) => string) | null> = {
	pending: (_s, k) => (k.reauth ? '새로 제출한 정보예요 · 확인하면 토스에 다시 등록되고, 크리에이터가 대표자 휴대폰으로 본인인증을 마쳐야 확인 완료예요' : '새로 제출한 정보예요 · 확인해 주세요'),
	rejected: (s) => `다시 입력 요청 사유 | ${s.note ?? ''}`,
	toss: () => '크리에이터가 토스 본인인증을 하면 자동으로 확인 완료로 바뀌어요',
	none: () => '아직 사업자, 정산 정보를 입력하지 않았어요 · 크리에이터 콘솔 내 정보에서 입력해요 · 입력 전까지 지급 보류예요',
	verified: null
};
/** 안내를 회색으로(미입력) · 오른쪽 패널 안내 — 상태별 표 */
const BIZ_NOTE_GREY: Record<SettleStatus, boolean> = { none: true, pending: false, rejected: false, toss: false, verified: false };
const SIDE_NOTE: Record<SettleStatus, string | null> = { pending: '사업자 정보가 확인돼야 지급 보류가 풀려요', none: null, rejected: null, toss: null, verified: null };

const avatarOf = (r: Pick<AdminCreatorRow, 'name' | 'handle' | 'avatar_url'>) => ({ ...creatorStyle(r), img: r.avatar_url });
/** 정산 계좌 한 줄 — "은행 · 계좌 · 예금주". 가린 값과 [보기] 원문이 같은 모양(가려진 숫자만 원문으로 바뀐다) */
export const accountLine = (bank: string | null, account: string, holder: string | null) => [bank, account, holder].filter(Boolean).join(' · ');

/** 목록 · 머리 칩 — 사업자 정보(확인 완료가 아니면 · 토스 인증 대기는 토스 칩으로) · 토스 할 일 · 정지 */
function stateChips(k: AdminCreatorConsole, withPrefix: boolean): Chip[] {
	const chips: Chip[] = [];
	const biz = SETTLE_STATE_CHIP[k.settle];
	if (biz) chips.push(withPrefix ? { ...biz, label: `사업자 정보 ${biz.label}` } : biz);
	const ask = (k.toss_ask && ASK_CHIP[k.toss_ask]) || SETTLE_AFTER_CHIP[k.settle];
	if (ask) chips.push(ask);
	if (k.stopped) chips.push({ label: '정지', tone: 'red' });
	return chips;
}

/* ---------------- 목록(§5-2) ---------------- */

export function creatorListView(res: AdminCreatorList, tab: CreatorTab) {
	return {
		tabs: CREATOR_TABS.map((id) => ({ id, name: TAB_NAME[id], count: res.tabs[id] ?? 0 })),
		rows: res.rows.map((r) => ({
			id: r.id,
			href: `/creators/${r.id}`,
			name: r.name,
			handle: r.handle,
			avatar: avatarOf(r),
			chips: stateChips(r.console, true),
			channel: platformName(r.platform ?? 'instagram'),
			prod: `판매 중 ${r.console.live}개 · 전체 ${r.console.total}개`,
			joined: kstDay(r.joined_at)
		})),
		empty: EMPTY[tab]
	};
}

/* ---------------- 상세(§5-3) ---------------- */

export function creatorDetailView(d: AdminCreatorDetail) {
	const r = d.row;
	const k = r.console;
	const s = d.settle;
	const card = TOSS_CARD[k.toss] ?? TOSS_CARD.none;
	const bizNote = BIZ_NOTE[s.status]?.(s, k) ?? null;
	return {
		id: r.id,
		name: r.name,
		handle: r.handle,
		avatar: avatarOf(r),
		headChips: [k.stopped ? ({ label: '정지', tone: 'red' } as Chip) : ({ label: '활성', tone: 'mint' } as Chip), ...stateChips({ ...k, stopped: false }, false)],
		liveText: `판매 중 상품 ${k.live}개`,
		basic: {
			name: `${r.name} ${r.handle}`,
			channel: platformName(r.platform ?? 'instagram'),
			phone: d.phone,
			joined: kstDay(r.joined_at),
			account: r.has_account ? '연결됨' : '연결 전'
		},
		biz: {
			chip: SETTLE_CHIP[s.status] ?? SETTLE_CHIP.none,
			info:
				!s.has_biz_no && !s.has_account
					? null
					: {
							firm: s.company ?? '—',
							bizNo: s.biz_no_masked,
							owner: s.ceo ?? '—',
							email: s.tax_email ?? '—',
							account: s.has_account && s.account_masked ? { masked: accountLine(s.bank, s.account_masked, s.holder), bank: s.bank, holder: s.holder } : null,
							submittedAt: kstStamp(s.submitted_at)
						},
			note: bizNote,
			noteGrey: BIZ_NOTE_GREY[s.status] ?? false,
			/** 지급 보류 이유(크리에이터 콘솔 홈 배너와 같은 서버 값 · myr_seller_next_hold_json) */
			hold: s.hold?.label ?? null
		},
		/** 토스 지급대행 — 사업자번호를 낸 뒤 */
		toss: s.has_biz_no
			? { chip: card.chip, state: { text: card.state, tone: card.tone }, limit: card.limit, note: (k.toss_ask && TOSS_ASK_NOTE[k.toss]?.[k.toss_ask]) || card.note }
			: null,
		products: d.products.map((p) => ({ id: p.id, href: `/products/${p.id}`, name: p.name, chip: productStatusChip(p), priceText: won(p.price), stockText: productStockText(p) })),
		activity: creatorLogView(d.log),
		sideNote: SIDE_NOTE[s.status] ?? null,
		can: k.can,
		/** 정지 안내 한 줄(머리 아래 빨간 칸) — 서버 정지 안내가 있을 때만 */
		stopBanner: d.stop ? stopBannerText(d.stop) : null,
		/** 확인 · 다시 입력 요청 창 — 화면에 띄운 제출 시각을 같이 보낸다(그사이 다시 냈으면 STALE) */
		settle: { at: s.submitted_at, verifyInfo: VERIFY_INFO[s.status]?.(k) ?? VERIFY_INFO_DEFAULT, rejectInfo: REJECT_INFO },
		talkHref: `/talk?cr=${r.id}`
	};
}
export type CreatorDetailView = ReturnType<typeof creatorDetailView>;

/* ---------------- 처리 이력 ---------------- */

const CHECKED: Record<SettleStatus, string> = {
	verified: '사업자 정보 확인 완료',
	toss: '사업자 정보 확인 완료 · 토스 인증 대기',
	rejected: '사업자 정보 다시 입력 요청',
	pending: '사업자 정보 확인',
	none: '사업자 정보 확인'
};
/** 처리 이력 — 운영이 확인한 줄(0136 settle_verify · 결과 상태: 확인 완료 · 토스 인증 대기) */
const VERIFIED_LOG: Record<SettleStatus, string> = { ...CHECKED, pending: CHECKED.verified, none: CHECKED.verified, rejected: CHECKED.verified };
const LOG_PLAIN: Record<string, string> = {
	joined: '가입했어요',
	joined_invite: '초대 링크로 가입했어요',
	settle_submit: '사업자 · 정산 정보를 제출했어요',
	view_phone: '연락처 열람',
	view_biz_no: '사업자등록번호 열람',
	view_account: '정산 계좌 열람',
	restore: '복구'
};
/** 처리 이력 한 줄 글자 — 서버가 남긴 동작 그대로 */
export function creatorLogText(e: Pick<AdminCreatorLog, 'action' | 'detail'>): string {
	if (e.action === 'settle_checked') return CHECKED[e.detail?.status ?? 'none'] ?? CHECKED.none;
	if (e.action === 'settle_verify') return VERIFIED_LOG[e.detail?.status ?? 'verified'] ?? CHECKED.verified;
	if (e.action === 'settle_reject') return e.detail?.note ? `${CHECKED.rejected} | ${e.detail.note}` : CHECKED.rejected;
	if (e.action === 'stop') return e.detail?.note ? `정지 | ${e.detail.note}` : '정지';
	return LOG_PLAIN[e.action] ?? e.action;
}
export const creatorLogView = (log: AdminCreatorLog[]): LogEntry[] => log.map((e) => ({ at: kstStamp(e.at), text: creatorLogText(e), who: e.by === 'operator' ? '운영' : '자동' }));


/* ---------------- 확인 완료 · 다시 입력 요청 창(0136) ---------------- */

/** 확인 창 안내 — 상태별 표(재인증 여부는 서버 값) */
const VERIFY_INFO: Partial<Record<SettleStatus, (k: AdminCreatorConsole) => string | null>> = {
	pending: (k) => (k.reauth ? '확인하면 토스에 다시 등록되고, 크리에이터가 대표자 휴대폰으로 본인인증을 마쳐야 확인 완료예요 · 그때까지 지급 보류예요' : null),
	toss: () => '토스 본인인증 전이에요 · 시범운영(테스트 키)처럼 인증 문자가 오지 않을 때만 확인해 주세요'
};
const VERIFY_INFO_DEFAULT = '확인하면 사업자 정보 때문에 걸린 지급 보류가 풀려요';
const REJECT_INFO = '크리에이터 콘솔 내 정보에 사유가 보이고, 다시 낼 때까지 지급 보류예요';

/** 다시 입력 요청 사유 — 입력 형식(있음 · 글자 수)만 · 서버가 최종(0136 NOTE_REQUIRED · 300자) */
export const SETTLE_NOTE_MAX = 300;
export function settleNoteError(note: string): string | null {
	const t = note.trim();
	if (!t) return '사유를 적어 주세요';
	if (t.length > SETTLE_NOTE_MAX) return `사유는 ${SETTLE_NOTE_MAX}자까지 쓸 수 있어요`;
	return null;
}

/** 서버 거절 코드 → 창 안 문구 */
const SETTLE_FAIL: Record<string, string> = {
	STALE: '그사이 크리에이터가 정보를 다시 냈어요 · 새로고침해서 새 정보를 확인해 주세요',
	NOT_PENDING: '지금 상태에서는 할 수 없어요 · 새로고침해 주세요',
	NOT_FOUND: '크리에이터를 찾을 수 없어요',
	NOTE_REQUIRED: `사유를 적어 주세요 (${SETTLE_NOTE_MAX}자까지)`,
	TOSS_FAILED: '토스에 바뀐 정보를 반영하지 못해 확인하지 않았어요 · 잠시 후 다시 눌러 주세요 · 토스 칸이 "정보 확인 필요"면 [다시 입력 요청]을 보내 주세요',
	TOSS_REJECTED: '토스가 이 정보를 받아들이지 않았어요 · [다시 입력 요청]으로 크리에이터에게 고쳐 달라고 해 주세요',
	TOSS_PENDING: '토스 반영이 끝나지 않았어요 · 잠시 후 다시 눌러 주세요',
	BAD_REQUEST: '잘못된 요청이에요 · 새로고침해 주세요'
};
export const settleCheckMessage = (code: string | undefined): string => (code && SETTLE_FAIL[code]) || '잠시 후 다시 시도해주세요';

/** 처리 뒤 토스트 — 결과 상태별 표(토스 반영 여부는 서버 값) */
const SETTLE_DONE: Partial<Record<SettleStatus, string>> = {
	verified: '사업자 정보를 확인 완료했어요',
	toss: '확인했어요 · 크리에이터가 토스 본인인증을 마치면 확인 완료예요',
	rejected: '다시 입력 요청을 보냈어요'
};
export function settleDoneText(r: { status?: string; toss?: string }): string {
	const base = SETTLE_DONE[r.status as SettleStatus] ?? '처리했어요';
	return r.toss === 'synced' ? `${base} · 토스에 바뀐 정보를 반영했어요` : base;
}

/** 홈 · 메뉴 숫자(0135 myr_app_admin_creator_counts) */
export type AdminCreatorCounts = { settleWait: number; tossWait: number; inviteAsk: number };
export function creatorCountsFromJson(v: unknown): AdminCreatorCounts | null {
	if (!v || typeof v !== 'object') return null;
	const o = v as Record<string, unknown>;
	const n = (k: string) => (typeof o[k] === 'number' ? (o[k] as number) : 0);
	return { settleWait: n('settle_wait'), tossWait: n('toss_wait'), inviteAsk: n('invite_ask') };
}

/* ---------------- 정지 · 복구 창 · 정지 안내(0137) ---------------- */

/** 정지 안내 — "정지 · 12월 2일 오후 3:10 · 운영 | 사유" · 기록 없는 예전 정지는 그 사실만 */
export function stopBannerText(st: NonNullable<AdminCreatorDetail['stop']>): string {
	if (!st.at) return '정지 · 처리 기록이 없어요(예전 스크립트로 정지)';
	return `정지 · ${kstStamp(st.at)} · 운영${st.note ? ` | ${st.note}` : ''}`;
}
/** 정지 창 안내(시안 §5-3) — 정산 · 지급은 그대로(2026-12-02 결정) */
export const STOP_INFO = '샵에서 이 크리에이터의 상품이 모두 내려가고, 크리에이터 콘솔은 정지 화면만 보여요 · 진행 중인 배송 · CS 답변은 운영이 챙겨야 해요 · 정산 · 지급은 그대로 나가요';
export const STOP_SURE = '정말 정지할까요? 바로 샵에서 상품이 내려가요';
export const RESTORE_INFO = '판매 중이던 상품이 그대로 다시 보이고, 크리에이터가 다시 로그인할 수 있어요';

/** 정지 사유 — 입력 형식(있음 · 글자 수)만 · 서버가 최종(0137 NOTE_REQUIRED · 300자 — 다시 입력 요청 사유와 같은 한도) */
export const stopNoteError = settleNoteError;

const STOP_FAIL: Record<string, string> = {
	WRONG_STATUS: '이미 처리됐어요 · 새로고침해 주세요',
	NOT_FOUND: '크리에이터를 찾을 수 없어요',
	NOTE_REQUIRED: `사유를 적어 주세요 (${SETTLE_NOTE_MAX}자까지)`,
	BAD_ACTION: '잘못된 요청이에요 · 새로고침해 주세요'
};
export const stopMessage = (code: string | undefined): string => (code && STOP_FAIL[code]) || '잠시 후 다시 시도해주세요';
export const stopDoneText = (stopped: boolean): string => (stopped ? '정지했어요 · 샵에서 상품이 내려갔어요' : '복구했어요 · 판매 중이던 상품이 다시 보여요');
