/**
 * 서버 환경값 → 공용 패키지 `@sellery/myr-core` 에 1회 주입 (샵 · 크리에이터 콘솔 `$lib/server/env.ts` 와 같은 관례).
 * `$env` 는 여기서만 읽는다. hooks.server.ts 와 `$lib/server/*` 파일이 이 모듈을 import 하므로 요청을 처리하기 전에 주입이 끝난다.
 * 값이 비어 있어도 실패하지 않는다(키 없는 로컬 · CI 더미) — service role 이 필요한 호출 시점에만 throw.
 *   - 메일 링크는 고객이 여는 **샵** 주소라 `PUBLIC_MYR_SHOP_URL`(없으면 패키지 기본값 myr-shop.vercel.app).
 *   - 결제 키(TOSS_SECRET_KEY)를 넣는다(2026-12-04 결정 · 열린 결정 10) — 교환 · 환불 [회수 완료] · [환불 다시] · 대행 승인 바로 환불이 refundItems 를 바로 부른다(0143).
 *   - 이벗은 계정 키 셋만(EBUT_ID · EBUT_CUST_CODE · EBUT_API_KEY) — 재고 조회(0139 · 없으면 코드 확인 안내 없이 저장) · 교환 · 환불 회수 신청(0142 · 대행 승인 직후 · [회수 다시 신청] · 없으면 샵 크론이 신청).
 *   - 크리에이터 초대 링크는 **크리에이터 콘솔** 주소로 만든다(`PUBLIC_MYR_INFLUENCER_URL` · 없으면 개발은 localhost:5179 · 배포는 myr-influencer.vercel.app).
 */
import { dev } from '$app/environment';
import { env } from '$env/dynamic/private';
import { env as pub } from '$env/dynamic/public';
import { PUBLIC_SUPABASE_URL } from '$env/static/public';
import { configureMyrCore } from '@sellery/myr-core/server/config';

configureMyrCore({
	supabaseUrl: PUBLIC_SUPABASE_URL,
	serviceKey: env.SUPABASE_SERVICE_ROLE_KEY,
	tossSecretKey: env.TOSS_SECRET_KEY,
	tossPayoutSecretKey: env.TOSS_PAYOUT_SECRET_KEY,
	tossPayoutSecurityKey: env.TOSS_PAYOUT_SECURITY_KEY,
	resendApiKey: env.RESEND_API_KEY,
	resendApiUrl: env.RESEND_API_URL,
	mailFrom: env.MAIL_FROM,
	shopUrl: pub.PUBLIC_MYR_SHOP_URL,
	// 이벗 계정 키 셋 — 재고 조회(0139) · 회수 신청(0142) · 발주 키(보내는 사람 등)는 넣지 않는다
	ebutId: env.EBUT_ID,
	ebutCustCode: env.EBUT_CUST_CODE,
	ebutApiKey: env.EBUT_API_KEY,
	ebutApiUrl: env.EBUT_API_URL
});

/** 크리에이터 콘솔 주소(끝 / 없음) — 초대 링크 `<주소>/invite/<토큰>` 의 앞부분 */
export const influencerConsoleUrl = (pub.PUBLIC_MYR_INFLUENCER_URL || (dev ? 'http://localhost:5179' : 'https://myr-influencer.vercel.app')).replace(/\/+$/, '');
