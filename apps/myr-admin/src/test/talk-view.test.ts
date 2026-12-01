import { describe, expect, it } from 'vitest';
import { convView, dayLabel, rowsView, sumText, tabsOf, talkCountsFromJson, talkFromJson, talkRowsFromJson, timeLabel, waitText } from '../lib/talk-view';

const seller = { id: 's1', name: '민지', handle: '@minji.routine', avatar_url: null, platform: 'instagram' };
const msg = (id: string, sender: 'seller' | 'admin', body: string, created_at: string) => ({ id, sender, body, created_at });

describe('응답 읽기', () => {
	it('목록 — 크리에이터가 없거나 모양이 틀린 줄은 뺀다', () => {
		const rows = talkRowsFromJson([
			{ seller_id: 's1', seller, last_sender: 'seller', last_preview: '안녕', last_message_at: '2026-12-10T00:00:00Z', waiting: true, wait_mins: 30, unread: 2 },
			{ seller_id: 's2' },
			'x'
		]);
		expect(rows).toHaveLength(1);
		expect(rows[0]).toMatchObject({ seller_id: 's1', waiting: true, wait_mins: 30, unread: 2 });
	});
	it('대화 — ok 가 아니면 null · 메시지는 공용 파서', () => {
		expect(talkFromJson({ ok: false, code: 'NOT_FOUND' })).toBeNull();
		const t = talkFromJson({ ok: true, seller, messages: [msg('m1', 'seller', '문의', '2026-12-10T00:00:00Z'), { id: 'bad' }], unread: 1, waiting: true, wait_mins: 5, last_sender: 'seller' });
		expect(t?.messages).toHaveLength(1);
		expect(t?.waiting).toBe(true);
	});
	it('숫자', () => {
		expect(talkCountsFromJson({ waiting: 2, total: 5, oldest_wait_mins: 2880 })).toEqual({ waiting: 2, total: 5, oldestWaitMins: 2880 });
		expect(talkCountsFromJson({ waiting: 0, total: 0, oldest_wait_mins: null })).toEqual({ waiting: 0, total: 0, oldestWaitMins: null });
	});
});

describe('글자', () => {
	it('기다린 시간 — 서버 분을 글자로만', () => {
		expect(waitText(0)).toBe('1분째');
		expect(waitText(25)).toBe('25분째');
		expect(waitText(180)).toBe('3시간째');
		expect(waitText(2880)).toBe('2일째');
		expect(waitText(null)).toBe('');
	});
	it('한국 시각으로 쓴다(서버 렌더에서도)', () => {
		// 2026-12-10 00:54Z = 한국 09:54
		expect(timeLabel('2026-12-10T00:54:00Z')).toBe('오전 9:54');
		// 2026-12-09 16:30Z = 한국 12월 10일 01:30
		expect(dayLabel('2026-12-09T16:30:00Z')).toBe('12월 10일(목)');
	});
	it('탭 · 요약은 서버 숫자', () => {
		expect(tabsOf({ waiting: 3, total: 5, oldestWaitMins: 10 })).toEqual([
			{ id: 'wait', name: '답할 차례', count: 3 },
			{ id: 'all', name: '전체', count: 5 }
		]);
		expect(sumText(null)).toBe('답할 차례 0 · 전체 0');
	});
});

describe('목록 줄', () => {
	const now = new Date('2026-12-10T03:00:00Z'); // 한국 12월 10일 정오
	it('운영이 마지막이면 "운영: " · 첫 줄만 · 오늘이면 시각 · 아니면 날짜', () => {
		const [a, b] = rowsView(
			[
				{ seller_id: 's1', seller, last_sender: 'admin', last_preview: '네 가능해요\n둘째 줄', last_message_at: '2026-12-10T00:54:00Z', waiting: false, wait_mins: null, unread: 0 },
				{ seller_id: 's2', seller: { ...seller, id: 's2' }, last_sender: 'seller', last_preview: '문의', last_message_at: '2026-12-08T03:00:00Z', waiting: true, wait_mins: 2880, unread: 1 }
			],
			now
		);
		expect(a).toMatchObject({ preview: '운영: 네 가능해요', time: '오전 9:54', waiting: false, wait: '' });
		expect(b).toMatchObject({ preview: '문의', time: '12월 8일', waiting: true, wait: '2일째', unread: 1 });
		// 아바타는 공용 creatorStyle — 시안 크리에이터 색
		expect(a.avatarBg).toBe('#FFB088');
		expect(a.initial).toBe('민');
	});
});

describe('대화', () => {
	it('날짜 칩(한국 날짜가 바뀔 때) · 같은 쪽이 이어 보낸 묶음 · 운영 말풍선 이름은 팀 이름', () => {
		const v = convView({
			seller,
			messages: [
				{ id: 'm1', sender: 'seller', body: '첫 문의', createdAt: '2026-12-09T14:00:00Z' }, // 한국 9일 23:00
				{ id: 'm2', sender: 'seller', body: '이어서', createdAt: '2026-12-09T14:01:00Z' },
				{ id: 'm3', sender: 'admin', body: '답변', createdAt: '2026-12-09T15:30:00Z' } // 한국 10일 00:30 — 날짜가 바뀐다
			],
			unread: 0,
			waiting: false,
			wait_mins: null,
			last_sender: 'admin'
		});
		expect(v.msgs.map((m) => [m.isDay, m.first, m.showName, m.mine])).toEqual([
			[true, true, true, false],
			[false, false, false, false],
			[true, true, false, true]
		]);
		expect(v.msgs[2].by).toBe('MYR 운영팀 · 오전 12:30');
		expect(v.sub).toBe('운영이 마지막으로 답했어요');
	});
	it('머리 한 줄 — 답할 차례 · 대화 없음', () => {
		const base = { seller, unread: 0, last_sender: null };
		expect(convView({ ...base, messages: [], waiting: false, wait_mins: null }).sub).toBe('아직 나눈 대화가 없어요');
		expect(convView({ ...base, messages: [], waiting: true, wait_mins: 180, last_sender: 'seller' }).sub).toBe('크리에이터가 마지막으로 보냈어요 · 3시간째');
	});
});
