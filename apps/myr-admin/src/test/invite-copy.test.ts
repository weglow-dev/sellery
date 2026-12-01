import { describe, expect, it } from 'vitest';
import { inviteSentMessage } from '../lib/invite-copy';

const now = new Date('2026-12-01T03:00:00Z');

describe('초대를 보냈어요 안내', () => {
	it('메일까지 보냄 — 만료일은 한국 날짜', () => {
		expect(inviteSentMessage({ expiresAt: '2026-12-31T03:00:00Z', reissued: false, mailed: true }, now)).toBe('링크는 12월 31일까지 쓸 수 있어요 · 받는 사람 메일로도 보냈어요');
	});
	it('메일 실패 — 링크로 전달 안내', () => {
		expect(inviteSentMessage({ expiresAt: '2026-12-31T03:00:00Z', reissued: false, mailed: false }, now)).toBe('링크는 12월 31일까지 쓸 수 있어요 · 메일은 보내지 못했어요 — 링크를 복사해 직접 전달해 주세요');
	});
	it('같은 이메일로 다시 보냄 — 이전 링크 무효 안내', () => {
		expect(inviteSentMessage({ expiresAt: '2026-12-31T03:00:00Z', reissued: true, mailed: true }, now)).toBe('링크는 12월 31일까지 쓸 수 있어요 · 받는 사람 메일로도 보냈어요 · 전에 보낸 링크는 이제 쓸 수 없어요');
	});
	it('만료 시각을 못 읽으면 날짜 없이', () => {
		expect(inviteSentMessage({ expiresAt: 'nope', reissued: false, mailed: true }, now)).toBe('링크를 만들었어요 · 받는 사람 메일로도 보냈어요');
	});
});
