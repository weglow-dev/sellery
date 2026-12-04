/**
 * 서버 환경값 → 공용 패키지 `@sellery/myr-core` 에 1회 주입 (샵 · 크리에이터 콘솔 `$lib/server/env.ts` 와 같은 관례).
 * `$env` 는 여기서만 읽는다. hooks.server.ts 와 `$lib/server/*` 파일이 이 모듈을 import 하므로 요청을 처리하기 전에 주입이 끝난다.
 * 값이 비어 있어도 실패하지 않는다(키 없는 로컬 · CI 더미) — service role 이 필요한 호출 시점에만 throw.
 *   - 메일 링크는 고객이 여는 **샵** 주소라 `PUBLIC_MYR_SHOP_URL`(없으면 패키지 기본값 myr-shop.vercel.app).
 *   - 결제 키(TOSS_SECRET_KEY)는 넣지 않는다 — 환불 실행 위치는 열린 결정 10(docs/myr-admin-plan.md §11).
 *   - 이벗은 재고 조회 계정 키 셋만(EBUT_ID · EBUT_CUST_CODE · EBUT_API_KEY · 0139) — 없으면 코드 확인 안내 없이 저장한다.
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
	tossPayoutSecretKey: env.TOSS_PAYOUT_SECRET_KEY,
	tossPayoutSecurityKey: env.TOSS_PAYOUT_SECURITY_KEY,
	resendApiKey: env.RESEND_API_KEY,
	resendApiUrl: env.RESEND_API_URL,
	mailFrom: env.MAIL_FROM,
	shopUrl: pub.PUBLIC_MYR_SHOP_URL,
	// 이벗 재고 조회만(0139 — 상품 [이벗 상품코드] 저장 · 승인 때 코드 확인) · 계정 키 셋 · 발주 키(보내는 사람 등)는 넣지 않는다
	ebutId: env.EBUT_ID,
	ebutCustCode: env.EBUT_CUST_CODE,
	ebutApiKey: env.EBUT_API_KEY,
	ebutApiUrl: env.EBUT_API_URL
});

/** 크리에이터 콘솔 주소(끝 / 없음) — 초대 링크 `<주소>/invite/<토큰>` 의 앞부분 */
export const influencerConsoleUrl = (pub.PUBLIC_MYR_INFLUENCER_URL || (dev ? 'http://localhost:5179' : 'https://myr-influencer.vercel.app')).replace(/\/+$/, '');
