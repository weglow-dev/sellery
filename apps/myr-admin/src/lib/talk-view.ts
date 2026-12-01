/**
 * 운영 콘솔 파트너팀 톡 — 서버 응답(0125 · 0131 `myr_app_admin_partner_threads` · `_talk` · `_counts`)을 화면 모양으로.
 * `$env` · `$app` 을 import 하지 않는 순수 모듈 — `src/test/talk-view.test.ts`.
 * 판정(답할 차례 · 운영 안 읽음 · 기다린 분 · 탭 숫자)은 서버 값을 그대로 쓰고, 여기서는 글자(시각 · 날짜 · "3시간째") · 말풍선 묶음 · 아바타만 고른다.
 * 시각 글자는 서버에서 렌더해도 한국 시각이 되게 Asia/Seoul 로 바꾼다(크리에이터 콘솔 /messages 와 같은 표시 방식).
 */
import { creatorStyle } from '@sellery/myr-core/creator';
import { partnerMessagesFromJson, type PartnerMessage } from '@sellery/myr-core/partner-talk';

export type TalkTab = 'wait' | 'all';
export type TalkSeller = { id: string; name: string; handle: string; avatar_url: string | null; platform: string | null };

/** 0131 myr_app_admin_partner_threads 한 줄 */
export type AdminTalkRow = {
	seller_id: string;
	seller: TalkSeller;
	last_sender: 'seller' | 'admin' | null;
	last_preview: string | null;
	last_message_at: string | null;
	waiting: boolean;
	wait_mins: number | null;
	unread: number;
};
/** 0131 myr_app_admin_partner_talk */
export type AdminTalk = { seller: TalkSeller; messages: PartnerMessage[]; unread: number; waiting: boolean; wait_mins: number | null; last_sender: 'seller' | 'admin' | null };
/** 0131 myr_app_admin_partner_counts */
export type AdminTalkCounts = { waiting: number; total: number; oldestWaitMins: number | null };

/** 운영 말풍선 이름 — 운영 콘솔은 계정 하나로 써서 사람 이름 대신 팀 이름(2026-12-01) */
export const OPS_NAME = 'MYR 운영팀';

const obj = (v: unknown): Record<string, unknown> | null => (v && typeof v === 'object' && !Array.isArray(v) ? (v as Record<string, unknown>) : null);
const str = (v: unknown): string | null => (typeof v === 'string' ? v : null);
const num = (v: unknown): number | null => (typeof v === 'number' ? v : null);
const sender = (v: unknown): 'seller' | 'admin' | null => (v === 'seller' || v === 'admin' ? v : null);

export function talkSellerFromJson(v: unknown): TalkSeller | null {
	const o = obj(v);
	if (!o || typeof o.id !== 'string' || typeof o.name !== 'string' || typeof o.handle !== 'string') return null;
	return { id: o.id, name: o.name, handle: o.handle, avatar_url: str(o.avatar_url), platform: str(o.platform) };
}
export function talkRowsFromJson(v: unknown): AdminTalkRow[] {
	if (!Array.isArray(v)) return [];
	const out: AdminTalkRow[] = [];
	for (const x of v) {
		const o = obj(x);
		const seller = talkSellerFromJson(o?.seller);
		if (!o || !seller || typeof o.seller_id !== 'string') continue;
		out.push({
			seller_id: o.seller_id,
			seller,
			last_sender: sender(o.last_sender),
			last_preview: str(o.last_preview),
			last_message_at: str(o.last_message_at),
			waiting: o.waiting === true,
			wait_mins: num(o.wait_mins),
			unread: num(o.unread) ?? 0
		});
	}
	return out;
}
export function talkFromJson(v: unknown): AdminTalk | null {
	const o = obj(v);
	const seller = talkSellerFromJson(o?.seller);
	if (!o || o.ok !== true || !seller) return null;
	return { seller, messages: partnerMessagesFromJson(o.messages), unread: num(o.unread) ?? 0, waiting: o.waiting === true, wait_mins: num(o.wait_mins), last_sender: sender(o.last_sender) };
}
export function talkCountsFromJson(v: unknown): AdminTalkCounts | null {
	const o = obj(v);
	if (!o) return null;
	return { waiting: num(o.waiting) ?? 0, total: num(o.total) ?? 0, oldestWaitMins: num(o.oldest_wait_mins) };
}

/* ---------------- 글자 ---------------- */

const TZ = 'Asia/Seoul';
const dayFmt = new Intl.DateTimeFormat('ko-KR', { timeZone: TZ, month: 'long', day: 'numeric', weekday: 'short' });
const shortFmt = new Intl.DateTimeFormat('ko-KR', { timeZone: TZ, month: 'long', day: 'numeric' });
const timeFmt = new Intl.DateTimeFormat('ko-KR', { timeZone: TZ, hour: 'numeric', minute: '2-digit' });
const keyFmt = new Intl.DateTimeFormat('en-CA', { timeZone: TZ, year: 'numeric', month: '2-digit', day: '2-digit' });

/** "12월 10일 (수)" → "12월 10일(수)"(시안 모양) */
export const dayLabel = (iso: string) => dayFmt.format(new Date(iso)).replace(/\s*\((.)\)$/, '($1)');
/** "오전 9:54" */
export const timeLabel = (iso: string) => timeFmt.format(new Date(iso));
/** 한국 날짜 열쇠(같은 날 묶기 · 오늘인지) — 표시용 */
const dayKey = (iso: string | Date) => keyFmt.format(typeof iso === 'string' ? new Date(iso) : iso);

/** 서버 기다린 분 → "25분째" · "3시간째" · "2일째" */
export function waitText(mins: number | null): string {
	if (mins === null) return '';
	if (mins >= 1440) return `${Math.floor(mins / 1440)}일째`;
	if (mins >= 60) return `${Math.floor(mins / 60)}시간째`;
	return `${Math.max(1, mins)}분째`;
}

/** 아바타(사진이 없을 때 이니셜 + 색) — 샵 · 크리에이터 콘솔과 같은 공용 함수 */
const avatarOf = (s: TalkSeller) => creatorStyle(s);

/* ---------------- 목록 ---------------- */

export const TAB_NAME: Record<TalkTab, string> = { wait: '답할 차례', all: '전체' };
export const EMPTY: Record<TalkTab, string> = { wait: '답할 대화가 없어요', all: '아직 크리에이터와 나눈 대화가 없어요' };

export function tabsOf(c: AdminTalkCounts | null) {
	return (['wait', 'all'] as const).map((id) => ({ id, name: TAB_NAME[id], count: id === 'wait' ? (c?.waiting ?? 0) : (c?.total ?? 0) }));
}
/** 머리 요약 — "답할 차례 3 · 전체 5" */
export const sumText = (c: AdminTalkCounts | null) => `답할 차례 ${c?.waiting ?? 0} · 전체 ${c?.total ?? 0}`;

/** 목록 한 줄 — 미리보기(운영이 마지막이면 "운영: " · 첫 줄만) · 오늘이면 시각 아니면 날짜 · 기다린 시간 */
export function rowsView(rows: AdminTalkRow[], now: Date = new Date()) {
	const today = dayKey(now);
	return rows.map((r) => {
		const a = avatarOf(r.seller);
		const at = r.last_message_at;
		return {
			id: r.seller_id,
			name: r.seller.name,
			handle: r.seller.handle,
			initial: a.initial,
			avatarBg: a.bg,
			preview: `${r.last_sender === 'admin' ? '운영: ' : ''}${(r.last_preview ?? '').split('\n')[0]}`,
			time: at ? (dayKey(at) === today ? timeLabel(at) : shortFmt.format(new Date(at))) : '',
			waiting: r.waiting,
			wait: waitText(r.wait_mins),
			unread: r.unread
		};
	});
}

/* ---------------- 대화 ---------------- */

/** 대화 — 머리(이름 · 칩 · 한 줄) + 말풍선(날짜 칩 · 같은 쪽이 이어 보낸 묶음) */
export function convView(t: AdminTalk) {
	const a = avatarOf(t.seller);
	const wait = waitText(t.wait_mins);
	const msgs = t.messages.map((m, i, all) => {
		const prev = all[i - 1];
		const isDay = !prev || dayKey(prev.createdAt) !== dayKey(m.createdAt);
		const first = isDay || prev.sender !== m.sender;
		const time = timeLabel(m.createdAt);
		return {
			key: m.id,
			isDay,
			day: dayLabel(m.createdAt),
			top: i === 0,
			mine: m.sender === 'admin',
			text: m.body,
			time,
			by: `${OPS_NAME} · ${time}`,
			first,
			showName: m.sender === 'seller' && first
		};
	});
	return {
		id: t.seller.id,
		name: t.seller.name,
		handle: t.seller.handle,
		initial: a.initial,
		avatarBg: a.bg,
		waiting: t.waiting,
		wait,
		sub: t.waiting ? `크리에이터가 마지막으로 보냈어요 · ${wait}` : t.last_sender === 'admin' ? '운영이 마지막으로 답했어요' : '아직 나눈 대화가 없어요',
		hasMsgs: t.messages.length > 0,
		msgs
	};
}
export type TalkConvView = ReturnType<typeof convView>;
