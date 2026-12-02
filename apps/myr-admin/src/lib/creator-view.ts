/**
 * 운영 콘솔 크리에이터 화면 — 서버 응답(0135 `myr_app_admin_creators` · `myr_app_admin_creator`)을 화면 모양으로(목록 · 상세 · 처리 이력).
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
	/** 버튼 — 5b(확인 · 다시 입력 요청) · 5c(정지 · 복구) RPC 허용도 같은 함수(myr_admin_creator_can) */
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
export type AdminCreatorLog = { at: string; by: 'auto' | 'operator'; action: string; detail: { status?: SettleStatus } };
export type AdminCreatorDetail = {
	row: AdminCreatorRow;
	settle: AdminCreatorSettle;
	/** 가린 연락처(0133 myr_mask_phone) — 원문은 [보기] 때만 */
	phone: string | null;
	products: AdminProductRow[];
	log: AdminCreatorLog[];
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
		stopNote: '정지하면 크리에이터의 판매 중인 상품이 모두 내려가고, 로그인할 수 없어요',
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
const LOG_PLAIN: Record<string, string> = {
	joined: '가입했어요',
	joined_invite: '초대 링크로 가입했어요',
	settle_submit: '사업자 · 정산 정보를 제출했어요',
	view_phone: '연락처 열람',
	view_biz_no: '사업자등록번호 열람',
	view_account: '정산 계좌 열람'
};
/** 처리 이력 한 줄 글자 — 서버가 남긴 동작 그대로 */
export function creatorLogText(e: Pick<AdminCreatorLog, 'action' | 'detail'>): string {
	if (e.action === 'settle_checked') return CHECKED[e.detail?.status ?? 'none'] ?? CHECKED.none;
	return LOG_PLAIN[e.action] ?? e.action;
}
export const creatorLogView = (log: AdminCreatorLog[]): LogEntry[] => log.map((e) => ({ at: kstStamp(e.at), text: creatorLogText(e), who: e.by === 'operator' ? '운영' : '자동' }));

/** 5b · 5c 전까지 버튼 안내 */
export const CREATOR_NOT_YET = '다음 단계에서 붙어요';

/** 홈 · 메뉴 숫자(0135 myr_app_admin_creator_counts) */
export type AdminCreatorCounts = { settleWait: number; tossWait: number; inviteAsk: number };
export function creatorCountsFromJson(v: unknown): AdminCreatorCounts | null {
	if (!v || typeof v !== 'object') return null;
	const o = v as Record<string, unknown>;
	const n = (k: string) => (typeof o[k] === 'number' ? (o[k] as number) : 0);
	return { settleWait: n('settle_wait'), tossWait: n('toss_wait'), inviteAsk: n('invite_ask') };
}
