# 배포 · 운영 — Vercel 프로젝트 4개(+동결 1) · `sellery.life`

작성 2026-09-21 (S4 PR-7 초안) · **갱신 2026-09-21 S5 PR-11**(도메인 전환 완료 · `web/` 삭제 · `web/DEPLOY.md` §3 · §4 · §6 · §8 통합) · 설계 원본 [`monorepo-migration.md`](monorepo-migration.md) §0 결정 2·9·10 · §1 · §6 · §7 S4~S5 · §8.

**정본 관계.** 이 문서가 배포·운영의 정본이다. 옛 `web/DEPLOY.md`(Next `sellery-app` 용)는 S5 PR-11 에서 삭제됐고 외부 서비스 설정(§5) · DB 절차(§6) · 도메인·DNS(§3.8) · 배포 후 확인(§10)은 여기로 옮겼다. 정책·API·DB 계약은 [`app-plan.md`](app-plan.md) · [`inf-console-plan.md`](inf-console-plan.md) · [`data-model.md`](data-model.md)(역사 문서 — 파일 경로는 `web/` 기준이라 §3 이식 표로 읽는다).

값(키)은 이 문서·코드·PR 어디에도 쓰지 않는다 — 루트 `.env.local`(gitignored) 과 Vercel 프로젝트 환경변수에만. 아래 표는 **이름**만이다.

읽는 순서: §0 그림 → 외부 서비스 대시보드는 §5 → DB 는 §6 → 로컬 개발은 §7 → 운영은 §8 → 배포 뒤 확인은 §10. 도메인 전환 기록은 §3.

---

## 0. 한눈에

```
브라우저 ── https://sellery.life ─────────────────────────────────────────────────────────┐
                                                                                        │
   Vercel sellery-shop (Root apps/shop · SvelteKit adapter-vercel · base '')  ← 도메인(2026-09-21 부터) │
   ├─ /  /s/[handle]/[code]  /c/[code]  /login  /checkout*  /account/*  /terms  /privacy  │ SSR + +server.ts
   ├─ /auth/{callback,confirm,signout}  /api/{checkout,payments/*,cron/reconcile,health,me}  │
   ├─ /assets/*  /email/celery.png  /favicon.svg  /robots.txt                  (static/)   │
   └─ apps/shop/vercel.json rewrites (프록시 — 브라우저 오리진은 sellery.life 그대로)          │
        /influencer/oem, /influencer/oem/, /influencer/oem/:path*  ─→ makeyourrecipe.vercel.app  (브랜딩 랜딩 · base /influencer/oem · 2026-10-19 — 아래 /influencer/* 보다 먼저)
        /influencer, /influencer/, /influencer/:path*  ─→ sellery-influencer.vercel.app  (콘솔 SSR · 1~5단계)
        /brand, /brand/, /brand/:path*                 ─→ sellery-brand.vercel.app       (콘솔 SSR · 1~5단계 · 데모는 (demo) 그룹 PUBLIC_DEMO=1)
        /admin, /admin/, /admin/:path*                 ─→ sellery-admin.vercel.app       (데모 · 데모 띠 · noindex)

   sellery-influencer (Root apps/influencer · /influencer) ── 콘솔 SSR(가입 · 이메일 인증 · 로그인 · 홈 · 내 정보 · 채널 인증)
                                                             + (demo) 그룹(dev 또는 PUBLIC_DEMO=1) · 자기 /influencer/auth/{confirm,signout}
   sellery-brand      (Root apps/brand · /brand)           ── 콘솔 SSR(가입 · 로그인 · 홈 · 상품 · 캠페인 · 주문 · CS · 매출 · 정산 · 내 정보 — 2026-09-22 5단계) + (demo) 그룹 · 자기 /brand/auth/{confirm,signout}
   sellery-admin      (Root apps/admin · /admin)           ── 데모 SPA(ssr=false) + hooks(세션만)
   (sellery-app · Next 16 · Root web)                     ── 2026-09-21 삭제됨 — 도메인 전환 당일 정리(§1.1 · §3.6)

   Supabase sellery (ocxppeuoiysnkwwujvko · Seoul) ── 4 프로젝트가 같은 URL · anon · service_role
   토스페이먼츠 NHN_shingoonk ── 웹훅 URL https://sellery.life/api/payments/webhook (불변 · shop 이 받는다)
```

세션 쿠키 `sb-ocxppeuoiysnkwwujvko-auth-token*` 은 host-only(`sellery.life`) 이고 Vercel 리라이트가 요청 헤더(쿠키 포함)와 응답 `Set-Cookie` 를 그대로 옮기므로 shop · 콘솔 · 데모 앱이 같은 세션을 본다(`monorepo-migration.md §1.5`).

---

## 1. Vercel 프로젝트 (team `weglow-team` · 저장소 `weglow-dev/sellery`)

### 1.1 설정 표

| 항목 | `sellery-shop` | `sellery-influencer` | `sellery-brand` | `sellery-admin` | `sellery-app` (Next · **2026-09-21 삭제됨** — 기록용) |
|---|---|---|---|---|---|
| 역할 | 고객 사이트 + 도메인 루트 + 리라이트 출발점 | 인플루언서 콘솔 1~2단계(리라이트 대상) | 브랜드 센터 데모 | 관리자 데모 | **롤백 전용** — 빌드하지 않는다. 마지막 Production 배포 `sellery-lhpqlxil7-weglow-team.vercel.app`(커밋 `e6ccd1f`) 을 유지 |
| Root Directory | `apps/shop` | `apps/influencer` | `apps/brand` | `apps/admin` | `web`(저장소에서 삭제됨 — 배포는 남아 있다) |
| Include source files outside of the Root Directory | **ON**(`packages/*` · 루트 `package-lock.json`) | ON | ON | ON | off |
| Framework Preset | SvelteKit(자동) | 〃 | 〃 | 〃 | Next.js |
| Install / Build | 기본 — `npm install` 은 워크스페이스 루트 · `vite build` | 〃 | 〃 | 〃 | — |
| Node.js Version | **22.x** | 22.x | 22.x | 22.x | — |
| Region | `icn1`(`apps/shop/vercel.json` `regions` + `svelte.config.js`) | 〃 | 〃 | 〃 | `icn1` |
| **Domains** | **`sellery.life` · `www.sellery.life`(→ apex 308)** — 2026-09-21 이동(§3) | 없음(`sellery-influencer.vercel.app` — 리라이트 대상) | 없음 | 없음 | 없음(2026-09-21 제거 · `inf.sellery.life` 도 제거) |
| Deployment Protection | Preview **Off**(토스 `successUrl` 복귀 · 카카오 콜백 · 웹훅 테스트) · Production Off | Preview Off(콘솔 Preview 의 이메일 링크 착지) | Off | Off | Off |
| Ignored Build Step | `git diff --quiet HEAD^ HEAD -- . ../../packages ../../package.json ../../package-lock.json` | 〃 | 〃 | 〃 | **`exit 0`**(항상 스킵 — 다시는 빌드하지 않는다) |
| Git | 같은 저장소 · Production Branch `main` · PR = Preview(앱별 URL 댓글) | 〃 | 〃 | 〃 | 연결은 남아 있으나 위 스킵으로 무효 |
| 삭제 시점 | — | — | — | — | **2026-09-21 삭제 완료**(전환 당일 — 결제·환불·가입·채널 인증까지 실서비스 확인 뒤 1주 대기 없이 정리). 같은 날 옛 Supabase secret key(`default`) 삭제 · Redirect URLs 에서 `https://sellery-app.vercel.app/**` 제거 |

**MYR 프로젝트(같은 팀 · 같은 저장소 · 셀러리 리라이트에 안 물림 — docs/myr.md §2)**

| 항목 | `myr`(옛 `sellery-branding`) | `myr-shop` |
|---|---|---|
| 역할 | 제조의뢰 랜딩 `apps/myr`(base `/influencer/oem` · sellery.life 가 리라이트) | MYR 고객 샵 `apps/myr-shop`(base `''` · 자기 도메인 예정) |
| 생성 | 2026-10-14 CLI → 대시보드 Git 연결 | **2026-10-29 CLI**(`vercel project add myr-shop --scope weglow-team` · `vercel link --project myr-shop` · `vercel project update myr-shop --root-directory apps/myr-shop --framework sveltekit-1 --node-version 22.x --yes`) |
| Root Directory · Preset · Node | `apps/myr` · SvelteKit · 24.x | `apps/myr-shop` · SvelteKit · **22.x** |
| Include source files outside of the Root Directory | ON | **ON**(2026-10-29 확인 · 새 프로젝트 기본값이 Enabled) — M4 에서 `packages/*` 를 쓰므로 필수 |
| Git | `weglow-dev/sellery` · Production `main` | `weglow-dev/sellery` · Production Branch `main`(Settings → Environments). `vercel git connect` 는 **Vercel 계정에 GitHub 로그인 연결이 없으면 400** → 2026-10-29 대시보드 Account → Authentication 에서 GitHub 연결 뒤 Settings → Git 으로 연결. 연결 직후 `feat/myr-shop-ui` 푸시가 한 번 **Production** 으로 배포돼 `myr-shop.vercel.app` 이 그 브랜치를 보여줬다(`main` 에 앱이 없을 때의 첫 배포) — #226 병합 뒤 `main` 배포가 덮는다 |
| 환경변수 | `SLACK_WEBHOOK_URL` · 메타 픽셀(§1.2) | **`PUBLIC_SUPABASE_URL` · `PUBLIC_SUPABASE_ANON_KEY`**(2026-10-29 S2 · production + preview · 셀러리와 같은 값 · `vercel env add … --type config`). **`SUPABASE_SERVICE_ROLE_KEY`(2026-10-30 S4a 계정 장바구니·찜 — Production + Preview · 셀러리와 같은 값 · 대표가 직접 넣음 — 없으면 `/api/cart` `/api/likes` 가 503 이고 샵은 브라우저 장바구니로 계속 동작)**. **S4/S5 결제(2026-10-30 · 0058)**: `PUBLIC_TOSS_CLIENT_KEY`(결제위젯 클라이언트 키 `test_gck_`/`live_gck_` · `--type config` · 샵은 `$env/dynamic/public` 으로 읽어 없어도 빌드는 통과) · `TOSS_SECRET_KEY`(짝 `test_gsk_`/`live_gsk_` · 비밀 · 없으면 승인이 `CONFIG_ERROR` 로 실패) · `CRON_SECRET`(`/api/cron/reconcile` 10분마다 · `vercel.json` crons) · 선택 `PUBLIC_TOSS_WIDGET_VARIANT`. **토스 개발자센터 웹훅 URL 에 `https://myr-shop.vercel.app/api/payments/webhook` 을 추가**(셀러리 `sellery.life/...` 는 그대로 — 각 웹훅은 모르는 주문을 200 ignored 로 넘긴다 · 도메인이 생기면 교체). 로컬 리허설은 루트 `.env.local` 에 같은 테스트 키(Vercel 의 비밀값은 pull 이 안 되니 토스 개발자센터에서 복사). **S6-3 거래 메일(2026-11-02 · docs/myr.md §6.5)**: `RESEND_API_KEY`(**Production 만** · Sensitive · 셀러리와 같은 키(§5.7 · 도메인 `sellery.life` 제한) 를 써도 된다 · Preview 는 비워 테스트 결제 메일이 실제 주소로 가지 않게 · 없으면 비활성 + 로그 1회) · `MAIL_FROM`(발신자 · 기본 `MYR <noreply@sellery.life>` — Resend 에 Verified 된 도메인만 · MYR 도메인이 생기면 값만 교체 · **대표 결정 대기**) · `PUBLIC_SITE_URL`(메일 링크 오리진 · 없으면 `https://myr-shop.vercel.app` · 도메인이 생기면 교체 — **2026-11-04 부터 canonical · og:url · robots.txt 의 Sitemap 줄 · sitemap.xml 도 이 값**(`lib/seo.ts siteOrigin`) 이라 도메인 전환 때 빠뜨리면 검색엔진이 옛 주소를 정식으로 본다). 넣은 뒤 **재배포**(§8.3). **환불 사진(2026-11-03 · 0068)**: Storage 버킷 `myr-refunds` 는 마이그레이션이 만든다(`db push`) — 대시보드 작업 없음 · 환경변수 추가 없음. **발송 처리(S8 · 0069)**: 운영자는 로컬에서 `node packages/db/scripts/myr-ops.mjs ship …` — 루트 `.env.local` 의 `CRON_SECRET` 이 Vercel `myr-shop` 의 값과 같아야 한다(`/api/ops/ship` 인증) · `MYR_SHOP_URL` 은 기본 `https://myr-shop.vercel.app` · **배송준비중 수동 전환(0077)** `myr-ops.mjs prepare` 도 같은 인증. **이벗 발주 · 송장 수집(0077 · docs/myr.md §6.8)**: `EBUT_ID` · `EBUT_CUST_CODE` · `EBUT_API_KEY`(비밀) · `EBUT_ORD_SHOP` · `EBUT_SENDER_NAME` · `EBUT_SENDER_PHONE` · `EBUT_SENDER_ZIPCODE` · `EBUT_SENDER_ADDRESS` · 선택 `EBUT_COURIER` — **Production 만** · 하나라도 비면 크론 `/api/cron/ebut-prepare`(평일 11시) · `/api/cron/ebut-sync`(매일 18시)는 아무것도 안 한다(지금 상태) · 이벗 재고 크론 `/api/cron/ebut-stock`(5분마다 · 0139)은 계정 키 셋(`EBUT_ID` · `EBUT_CUST_CODE` · `EBUT_API_KEY`)만 있으면 돈다 · 교환 · 환불 회수 크론 `/api/cron/ebut-pickup`(5분마다 · 승인된 요청 이벗 회수 신청) · `/api/cron/ebut-pickup-sync`(매일 10:00 KST · `0 1 * * *` UTC · 회수 운송장 · 0142)도 계정 키 셋만 있으면 돈다 · 넣은 뒤 재배포 · `EBUT_API_URL` 은 로컬 목 검증용이라 운영에 넣지 않는다. **교환 · 환불 요청(0078)**: 운영 처리는 `myr-ops.mjs claims · collected · reship-claim · claim-refund`(같은 `CRON_SECRET`) · 요청 환불 재시도는 기존 `/api/cron/reconcile` 이 한다(크론 추가 없음). **정산(0087 · 0106)**: 크론 `/api/cron/settle`(매일 13:00 KST · `0 4 * * *` · 같은 `CRON_SECRET` · 환경변수 추가 없음) — 정산할 차례인 달(`myr_settlement_due` · 평소 1일에 지난달 · 실패하면 다음 날 따라잡기)을 계산 · 확정(원장 없는 상품만 보류) · 차례가 없으면 바로 끝 · 자동 실행 실패는 `payment_events`(source `settlement` · handled=false) 운영 할 일 · 운영 입력은 로컬 `node packages/db/scripts/myr-settle.mjs …`(운영 Supabase 키로 env 를 덮어쓴다) **공휴일 동기화(2026-11-19 · 0123)**: `DATA_GO_KR_SERVICE_KEY`(Production + Preview · 공공데이터포털 **공용 계정** 일반 인증키 · Decoding · "한국천문연구원_특일 정보" 활용신청 · 활용 기간이 끝나기 전 마이페이지에서 연장) — 크론 `/api/cron/holidays` 매일 03:00 KST(`0 18 * * *` UTC) · 없으면 NO_KEY 로 건너뜀 · 실패 · 올해 비어 있음은 운영 할 일(`payment_events` source `holidays`). |
| Supabase Redirect URLs | — | `http://localhost:5178/**` · `https://myr-shop.vercel.app/**` 추가 완료(2026-10-29 · Owner 가 넣음 · 프리뷰는 기존 `https://*-weglow-team.vercel.app/**`). 카카오 provider 는 셀러리와 공유(동의 화면 앱 이름 "셀러리" — docs/myr.md §9-2). Preview 에서 카카오 없이 로그인하려면 `PUBLIC_DEV_LOGIN=1` + 클라우드에 dev 계정(`dev-user.mjs` 는 service role 필요) — 아직 안 넣음 |
| Supabase 스키마 | — | 0056 `myr_products` 클라우드 적용 + 시드 8개(2026-10-29). **루트 `.env.local` 은 로컬 Supabase(`127.0.0.1:54321`) 를 가리킨다** — 운영에 쓰는 값은 `vercel env pull --cwd apps/shop` 으로 `sellery-shop` 의 값을 가져와 넣었다(anon 키는 공개값). `vercel env add` 로 복사할 때 `.env.local` 값을 그대로 쓰면 로컬 주소가 운영에 들어간다(한 번 그랬다 · 같은 날 교체) |
| 공개 주소 | `https://makeyourrecipe.vercel.app/influencer/oem/` · `https://sellery-branding.vercel.app/influencer/oem/`(옛 별칭) | `https://myr-shop.vercel.app`(도메인 결정 전) |
| 배포 후 확인 | — | `curl -s https://myr-shop.vercel.app/api/health` → 200 `{"ok":true,"checks":{"supabaseAdmin":"ok"}}` — 로그인 없이 `SUPABASE_SERVICE_ROLE_KEY` 가 이 프로젝트 키인지 본다(`myr_cart_get(null)` 1회). 503 이면 Vercel Logs 의 `[health]` 줄: `Invalid API key` = 다른 프로젝트(로컬 등) 키 · 미설정 = 키 없음. 2026-10-30 첫 등록 때 로컬 키가 들어가 `/api/cart` 가 500 났던 사례 |
| 로컬 로그인 테스트 | — | 루트 `.env.local` 은 **로컬 Supabase** 라 카카오 provider 가 없다(`Unsupported provider`). ① 카카오 없이: `npm run dev:myr-shop` → `http://localhost:5178/login` 의 Dev login 폼(`PUBLIC_DEV_LOGIN=1`) + `dev-user.mjs` 로 만든 로컬 계정 — 2026-10-29 에 만든 것: `myr-dev@myr.test` / `myrdev1234`(로컬 DB 전용 · `supabase db reset` 하면 사라지니 `node --env-file=.env.local packages/db/scripts/dev-user.mjs myr-dev@myr.test myrdev1234` 로 다시) ② 카카오까지: 루트 `.env.cloud.local`(gitignore · 클라우드 `PUBLIC_SUPABASE_*` · `PUBLIC_DEV_LOGIN=0`) 을 두고 **`npm run dev:myr-shop:cloud`**(Vite `--mode cloud`) — Redirect URL 에 `localhost:5178` 이 있어 로그인 뒤 로컬로 돌아온다. 클라우드 값은 `vercel env pull --cwd apps/shop` 으로 |

**크리에이터 콘솔 `myr-influencer`(apps/myr-influencer · 2026-11-04 로그인 · docs/myr.md §4.2.1 2번)**

- **Vercel**: Root `apps/myr-influencer` · SvelteKit · Node 22 · **함수 리전 `icn1`(서울 · `vercel.json` `regions` — 2026-11-05 전까지 빠져 있어 기본값 iad1(워싱턴)에서 돌았고, 서울 Supabase 를 부를 때마다 태평양 왕복으로 화면 데이터 요청이 0.75~1.5초 걸렸다. MYR 샵도 같이 고침)** · "Include source files outside of the Root Directory" ON · 공개 주소 `https://myr-influencer.vercel.app`(도메인 결정 전) · `vercel.json` 이 모든 응답에 `X-Robots-Tag: noindex, nofollow`.
- **환경변수**: `PUBLIC_SUPABASE_URL` · `PUBLIC_SUPABASE_ANON_KEY`(2026-11-04 · production + preview · 샵과 같은 값 · `--type config` — **없으면 빌드 실패**) · **`SUPABASE_SERVICE_ROLE_KEY`(Production + Preview · 샵과 같은 값 · Secret 이라 CLI 로 복사가 안 돼 대표가 직접 넣는다 — 없으면 로그인 뒤 콘솔 화면이 503 "콘솔 서버 설정이 아직 끝나지 않았어요"(크리에이터 연결을 service role 로 조회한다 · Vercel Logs 에 `[seller]` 줄))** · 선택 `PUBLIC_MYR_SHOP_URL`(메일 링크가 가리킬 샵 주소 · 없으면 `https://myr-shop.vercel.app`) · 문의 답변 · 교환/환불(5 · 7번)부터 `RESEND_API_KEY` · `MAIL_FROM`. **지급대행 `TOSS_PAYOUT_SECRET_KEY` · `TOSS_PAYOUT_SECURITY_KEY`(2026-11-19 · Production + Preview · Secret — 정산 정보 저장 직후 토스 셀러 등록 · 시범운영은 `tpeerkeamf5` 테스트 키 · 샵 `myr-shop` 도 같은 두 이름(웹훅 재조회 · 자동 이체) · docs/myr.md 7-7)** · **`TOSS_SECRET_KEY` 는 넣지 않는다**(2026-11-06 대표 결정 — 결제 키는 샵 한 곳에만: 교환/환불을 승인하면 콘솔은 "환불할 차례" 로만 남기고 샵 크론 `/api/cron/reconcile`(10분마다)이 토스 부분 취소 · 바로 하려면 `myr-ops.mjs claim-refund RQ…`).
- **Supabase Redirect URLs**(조직 Owner): `http://localhost:5179/**` · `https://myr-influencer.vercel.app/**` — 비밀번호 찾기 · 초대 메일 링크가 콘솔 `/auth/confirm` 으로 돌아오게. 없으면 Supabase 가 Site URL(셀러리)로 떨어뜨린다. 프리뷰는 기존 `https://*-weglow-team.vercel.app/**`. 메일 문구는 셀러리와 한 벌(템플릿이 프로젝트당 1벌 · "셀러리 파트너" 표기) — MYR 문구로 바꾸려면 템플릿을 역할 중립으로 다듬어야 한다(docs/myr.md §9).
- **계정**: 가입 화면 전(10번)이라 운영이 만든다 — `node packages/db/scripts/myr-creators.mjs account <@handle> <email> [--password pw]`(메일 인증 완료로 생성 · 비밀번호를 안 주면 임시 비밀번호를 한 번 출력) · `invite <@handle> <email> --console https://myr-influencer.vercel.app`(초대 메일 → 크리에이터가 비밀번호를 정한다) · `list` · `unlink`(정지 · 복구는 운영 콘솔 크리에이터 상세 · 0137). 클라우드는 env 를 덮어써서 실행(스크립트 머리 주석).
- **테스트 계정(2026-11-04 · `myr-creators.mjs account`)**: 시드 크리에이터 4명 — `minji.routine@myr.test` · `haru.well@myr.test` · `jun.fit@myr.test` · `soy.clean@myr.test` / 비밀번호 `myrlocal1234`. **로컬 DB 와 운영 DB 둘 다**(대표 결정 2026-11-04 · 운영은 루트 `.env.cloud.local` 로 실행 — `node --env-file=.env.cloud.local packages/db/scripts/myr-creators.mjs …`). 로컬은 `supabase db reset` 하면 사라지니 같은 명령으로 다시. **운영 계정은 MYR 실판매 전에 지우거나 비밀번호를 바꾼다**(docs/launch-checklist.md §3) — 공개 콘솔이고 비밀번호가 이 문서에 있다. `@myr.test` 는 예약 도메인이라 크리에이터 알림 메일이 나가지 않는다.
- **로컬**: `npm run dev:myr-influencer`(5179 · 로컬 DB) · 운영 DB 로 띄우려면 `cd apps/myr-influencer && npx vite dev --mode cloud`(루트 `.env.cloud.local` — 실데이터라 주의). 파일을 옮기거나 이름을 바꾼 브랜치로 바꾸면 dev 서버를 다시 켠다(2026-11-04 — 이름 바꾸기를 감시가 놓쳐 옛 루트 레이아웃이 남아 상단 내비가 두 번 그려졌다).
- **배포 후 확인**: 비로그인으로 `https://myr-influencer.vercel.app/` → `/login` 302 · 로그인 → 홈에 크리에이터 이름 · 로그아웃 → `/login`.
- **비밀번호 재설정 메일(2026-11-05)**: Supabase 기본 메일(프로젝트 공용 템플릿 = "셀러리 비밀번호 재설정" · 보낸 사람 Sellery)이 아니라 콘솔 서버가 **MYR 디자인으로 Resend 발송**(`@sellery/myr-core/server/password-reset` — admin `generateLink(recovery)` 로 토큰만 받고 Supabase 는 메일을 안 보냄 · **크리에이터 계정에만** — 아니면 화면에 "MYR 크리에이터로 가입된 이메일이 아니에요"(2026-11-05 대표 결정 · 계정 유무가 드러나는 대신 레이트리밋) · 이메일당 10분 3회 · IP 30분 10회). 링크 `/auth/confirm?token_hash=…&type=recovery` → `/password/new` · 만료는 Supabase Email OTP Expiration(기본 1시간). **Supabase 기본 메일로 대체하지 않는다** — `RESEND_API_KEY` · `SUPABASE_SERVICE_ROLE_KEY` 가 없으면 보내지 않고 서버 로그만. Supabase Auth 템플릿 3종도 2026-11-05 MYR 문구로 교체(docs/emails/README.md — 대시보드에 붙여넣기 · Sender name `MYR`).
- **크리에이터 초대(2026-11-04 · 0070 · docs/myr.md §4.2.1 10번)**: 가입은 초대 링크로만. **2026-12-01 부터 발급은 운영 콘솔 [초대 보내기]**(아래 운영 콘솔 절) — 스크립트는 목록 · 취소용으로 남는다. 스크립트 발급은 `MYR_INFLUENCER_URL=<콘솔 주소> node packages/db/scripts/myr-invites.mjs send <email> [--by 이름]`(초대 메일 + 링크 출력 · 링크는 그 콘솔 주소로 만들어진다) · `list [--state requested]` · `revoke <email>`. 스크립트는 콘솔의 운영 API `/api/ops/invites` 를 `CRON_SECRET` 으로 부른다 — **Vercel `myr-influencer` 에 `CRON_SECRET`(루트 `.env.local` 의 `CRON_SECRET` 과 같은 값 — 2026-11-04 Preview 배포로 확인 · 샵 myr-shop 의 값과는 다르다 · 없으면 503 NOT_CONFIGURED) · 초대 메일은 `RESEND_API_KEY` · `MAIL_FROM`(없으면 메일 없이 링크만)**. 이미 크리에이터인 이메일(시드 4명 등)은 초대가 아니라 `myr-creators.mjs account`. `@myr.test` 는 메일이 안 나간다(링크만). 화면 확인은 Preview 배포의 `/invite/preview` · `/invite/preview-used` · `/invite/preview-expired`(저장 안 함 · Production 에서는 안 열린다). `MAIL_FROM` 은 비워 두면 `MYR <noreply@sellery.life>`(Resend 에 Verified 된 sellery.life — myr-shop 도 비어 있음).

**운영 콘솔 `myr-admin`(apps/myr-admin · 2026-12-01 프로젝트 · 로그인 — 화면은 아직 목 데이터 · docs/myr-admin-plan.md)**

- **Vercel**: 2026-12-01 대시보드에서 생성(Import `weglow-dev/sellery` → Root `apps/myr-admin`) · SvelteKit · **Node 22.x**(새 프로젝트 기본값이 26.x 라 바꿨다 · `svelte.config.js` 가 `nodejs22.x`) · "Include source files outside of the Root Directory" ON · Production Branch `main` · 함수 리전 `icn1`(`vercel.json` `regions`) · `vercel.json` 이 모든 응답에 `X-Robots-Tag: noindex, nofollow` + `app.html` noindex 메타 · `static/robots.txt` 는 수집 허용(크리에이터 콘솔과 같은 이유). 공개 주소 `https://myr-admin.vercel.app`(도메인 결정 전 · base `''`).
- **환경변수**(2026-12-01 대표가 넣음 · `myr-influencer` 와 같은 값): `PUBLIC_SUPABASE_URL` · `PUBLIC_SUPABASE_ANON_KEY`(Config · Production + Preview — `PUBLIC_` 이름을 Secret 으로 넣으면 대시보드가 "Change to Config" 를 띄운다 · 공개값이라 Config 가 맞다 · **없으면 빌드 실패**) · `SUPABASE_SERVICE_ROLE_KEY`(Secret · Production + Preview) · `PUBLIC_MYR_SHOP_URL`(Config · 메일 · 공구 링크가 가리킬 샵 주소) · `RESEND_API_KEY`(Secret · **Production 만**) · `TOSS_PAYOUT_SECRET_KEY` · `TOSS_PAYOUT_SECURITY_KEY`(Secret · 크리에이터 정산 정보 승인 때 토스 반영 — 그 화면부터 쓴다) · 이벗 계정 키 셋 `EBUT_ID` · `EBUT_CUST_CODE` · `EBUT_API_KEY`(Secret · **Production 만** · `myr-shop` 과 같은 값 · 상품 [이벗 상품코드] 저장 · 승인 때 코드 확인 — 0139 · 없으면 확인 안내 없이 저장 · 교환 · 환불 운영 대행 승인 직후 · [회수 다시 신청]의 이벗 회수 신청 — 0142 · 0143 · 없으면 `EBUT_DISABLED` · 대행 승인 회수는 샵 크론이 신청) · **`TOSS_SECRET_KEY`**(Secret · 결제 키 · `myr-shop` 과 같은 값 · Production + Preview — 교환 · 환불 [회수 완료] · [환불 다시] · 운영 대행 승인 바로 환불 — 2026-12-04 결정 · 0143 · **0143 병합 전에 넣을 것** · 없으면 환불이 `CONFIG_ERROR` 로 실패 기록). `CRON_SECRET` 은 없다(콘솔은 운영자 세션으로 RPC 를 부른다). 선택 `PUBLIC_MYR_INFLUENCER_URL`(Config · [초대 보내기]가 만드는 초대 링크의 크리에이터 콘솔 주소 · 없으면 배포 `https://myr-influencer.vercel.app` · 개발 `http://localhost:5179` — 크리에이터 콘솔 도메인이 바뀌면 넣는다).
- **로그인**: 이메일 + 비밀번호(`/login` · 가입 · 비밀번호 찾기 없음) · 게이트 `profiles.role='admin'`(`app_role()` 을 세션 클라이언트로 · `lib/server/operator.ts` `requireOperator`) — 셀러리 관리자와 같은 Supabase · 같은 판정이라 **`role='admin'` 계정은 셀러리 `/admin` 과 MYR 운영 콘솔에 둘 다 들어간다**(docs/myr.md 결정 9). 로그인은 됐지만 admin 이 아니면 바로 로그아웃하고 "운영 계정이 아니에요".
- **계정**: **`myradmin@weglow.biz` 하나로 운영**(2026-12-01 대표 결정 · 운영 DB · 로컬 DB 둘 다 같은 이메일/비밀번호 · 비밀번호는 문서에 쓰지 않는다 — 대표 보관). 운영 DB 는 2026-12-01 §5.6 절차로 만들었다. 로컬은 `node --env-file=.env.local packages/db/scripts/dev-admin.mjs --email myradmin@weglow.biz --password <비밀번호>`(멱등 · `supabase db reset` 뒤 같은 한 줄). 계정이 하나라 처리 기록(`admin:<user id>`)은 모두 같은 사람으로 남는다.
- **Supabase Redirect URLs**: 지금은 필요 없다(메일 링크가 없다). 운영자 비밀번호 재설정을 붙이면 `https://myr-admin.vercel.app/**` · `http://localhost:5180/**`.
- **로컬**: `npm run dev:myr-admin`(5180 · 로컬 DB) — dev 서버는 다른 출처 폼 POST 를 막지 않는다(프로덕션 빌드는 403).
- **배포 후 확인**: 비로그인으로 `https://myr-admin.vercel.app/payouts` → `/login?next=%2Fpayouts` 302 · `myradmin@weglow.biz` 로그인 → `/payouts` · 크리에이터 계정으로 로그인 → "운영 계정이 아니에요"(세션 안 남음) · 내 계정 → 로그아웃 → `/login`.

CLI 로 만들 때 `vercel link` 가 `apps/<앱>/.gitignore`(`.vercel` `.env*`) 와 `.env.local` 을 만들어 두는데, 루트 `.gitignore` 가 이미 둘 다 덮으므로 지운다. 프로젝트 안의 `.vercel/project.json` 은 커밋하지 않는다.

Preview 주소는 `sellery-<앱>-git-<branch>-weglow-team.vercel.app`(앱별 자기 base). shop Preview 의 리라이트는 **프로덕션** 콘솔·데모를 가리킨다(결정 H). 정적 자산(`/assets/*`)은 shop 만 응답하므로 다른 앱 Preview 에서는 이미지 대신 이모지 폴백. Preview 의 결제 테스트는 브랜치 고정 도메인(`sellery-shop-git-<branch>-weglow-team.vercel.app`)을 쓰면 Supabase Redirect URL(와일드카드) · 토스 웹훅 URL 을 매번 바꾸지 않아도 된다.

### 1.2 환경변수 (이름만 · Production + Preview 둘 다 · 비밀은 "Sensitive")

| 이름 | `sellery-shop` | `sellery-influencer` | `sellery-brand` · `sellery-admin` | 비고 |
|---|---|---|---|---|
| `PUBLIC_SUPABASE_URL` | 필수 | 필수 | 필수 | `$env/static/public` — 빌드 시 인라인. **이름이 없으면 빌드 실패**(hooks.server.ts 가 import). Supabase → Project `sellery` → Settings → API |
| `PUBLIC_SUPABASE_ANON_KEY` | 필수 | 필수 | 필수 | 〃 |
| `PUBLIC_SITE_URL` | **Production `https://sellery.life`** · Preview `https://sellery-shop.vercel.app` | Production `https://sellery.life` · Preview `https://sellery-shop.vercel.app` | Production `https://sellery.life` · Preview `https://sellery-shop.vercel.app` | og · canonical · 메일 링크 절대 URL(2026-09-21 4 프로젝트 모두 반영 · 재배포). OAuth `redirectTo` · 토스 `successUrl` 은 `window.location.origin` 이라 Preview 마다 바꿀 필요 없다 |
| `PUBLIC_TOSS_CLIENT_KEY` | 필수 — Production `live_gck_…`(실판매 직전) · Preview `test_gck_…` | **필수(4단계 샘플 결제 · 2026-09-21 PR-B 부터)** — shop 과 **같은 값**(같은 상점 · Production/Preview 짝 동일) | — | 결제위젯 연동 키 클라이언트 키. `TOSS_SECRET_KEY` 와 **짝**(gck ↔ gsk) — §5.3. 빌드 시 인라인이라 값 변경은 Redeploy |
| `PUBLIC_TOSS_WIDGET_VARIANT` | 선택 | 선택(shop 과 같은 값) | — | 상점관리자에서 확인한 결제수단 UI 변형 이름 · 비우면 `DEFAULT-2` |
| `PUBLIC_DEV_LOGIN` | Preview 선택(`1`) | — | — | 개발용 이메일 로그인 폼 — dev 또는 `VERCEL_ENV=preview` 에서만 렌더, Production 은 값이 있어도 안 뜬다 |
| `PUBLIC_DEMO` | — | 선택(`1` 이면 `(demo)` 그룹 노출) | **brand: `1` 을 Production 에 둔다(2단계 병합까지 — 그 전엔 데모가 브랜드에게 보여줄 유일한 화면, brand-console-plan §6) · 없으면 `/brand/demo` 등 데모 경로 404** · admin: 예약 | `monorepo-migration.md` 결정 8 · C · §1.2 · brand-console-plan §2.1 |
| `SUPABASE_SERVICE_ROLE_KEY` | **비밀** | **비밀**(Production + Preview) | **brand: 비밀(Production + Preview) — 브랜드 콘솔 1단계부터 `requireBrand()` · `create_brand_from_signup` 이 쓴다** · admin: — | RLS 우회 — `$lib/server/env.ts` → `configureDb()` 에서만 읽는다 |
| `TOSS_SECRET_KEY` | **비밀** | **비밀(4단계 · shop 과 같은 값 · Production + Preview)** | **brand: 비밀(브랜드 콘솔 4단계 브랜드 환불 = 토스 취소 · shop 과 같은 값 · Production + Preview)** · **admin: 선택(관리자 환불 · 0020 PR-A · `$lib/server/money.ts` 가 주입 · 없으면 CANCEL_FAILED)** | 〃 → `configurePayments()` — influencer 는 `apps/influencer/src/lib/server/env.ts`. 없으면 `/pay/success` 확정이 CONFIG_ERROR 로 실패(돈은 잡히지 않음 — 위젯 승인 전) |
| `CRON_SECRET` | **비밀** | — | — | `/api/cron/reconcile` · `/api/cron/campaign-tick` · `/api/cron/grade-tick` · `/api/cron/tracking` Bearer(`openssl rand -hex 32` 로 생성 · Preview 는 별도 값). 없으면 라우트가 503. **Vercel Cron 은 이 이름의 env 가 있으면 `Authorization: Bearer <값>` 을 자동으로 붙인다**(§8.2) |
| `SWEETTRACKER_API_KEY` | **비밀**(Production 만 · 선택) | — | — | 스마트택배(SweetTracker) API 키 — `/api/cron/tracking` 택배 자동 추적(0049 · §5.8). 없으면 크론이 `{skipped:'NO_KEY'}` 로 건너뛰고 [수령 확인] 수동 흐름만 남는다. **월 5,000회 요금제를 다른 서비스와 공유** — Preview 에는 넣지 않는다(프리뷰 크론은 돌지 않지만 수동 호출로 호출량을 쓰지 않게). 값은 대표의 `.env.cloud.local` `SWEETTRACKER_API_KEY` |
| `SLACK_WEBHOOK_URL` | 선택 | 선택 | brand: 선택 · admin: — | `/auth/confirm` 가입 알림 · 채널 [인증 확인] · 브랜드 가입·정지 한 줄(이메일·핸들·사업자번호 없이) |
| `PUBLIC_META_PIXEL_ID` · `META_CAPI_ACCESS_TOKEN` · `META_CAPI_TEST_EVENT_CODE`(선택) | — | — | — (**`myr`(옛 `sellery-branding`) 프로젝트**에만) | 메타 광고 전환(2026-10-19) — 브랜딩 랜딩 sellery.life/influencer/oem 의 픽셀(PageView · ViewContent · Lead)과 서버 전환 API(Lead · 전화번호 SHA-256 · `_fbp`/`_fbc`) 를 같은 `event_id` 로 중복 제거. 비면 둘 다 조용히 꺼짐 · 테스트 코드는 검증 뒤 삭제 |
| `META_APP_ID` · `META_APP_SECRET` | — | — | admin: 선택 | 관리자 아웃리치 **[Instagram 연결] 버튼**(2026-11-26 · 0128) — 콘솔에서 Facebook 로그인으로 Instagram 비즈니스 계정을 연결하고, 받은 페이지 토큰을 암호화해 DB(`outreach_meta_connection`)에 저장한다(암호화 키는 앱 시크릿에서 유도 — 시크릿을 바꾸면 [다시 연결]). 메타 앱(Facebook 로그인 → 설정)의 "유효한 OAuth 리디렉션 URI" 에 `https://sellery.life/admin/outreach/meta/callback` 을 등록해야 한다. 둘 다 없으면 버튼이 꺼지고 아래 환경변수 토큰 방식만 동작. 연결이 있으면 그 연결이 아래 토큰보다 우선 |
| `META_PAGE_ACCESS_TOKEN` · `META_IG_USER_ID` | — | — | admin: 선택 | 관리자 아웃리치 [조건으로 수집] **메타 공식** Instagram Creator Marketplace API(무료 · 2026-10-22) — @makeyour.recipe 에 연결된 페이지의 Page 토큰 + IG 사용자 id. 권한 `instagram_creator_marketplace_discovery` 는 App Review 로 Advanced Access(전엔 모의 데이터). 있으면 Modash 보다 우선. **토큰은 `packages/db/scripts/meta-page-token.mjs`** 로(탐색기 사용자 토큰 → 장기 → 만료 없는 페이지 토큰 · 시스템 사용자 토큰엔 이 권한이 못 들어감 · 2026-10-23 부터 브랜드 IG = makeyour.recipe · 팔로워 0 인 새 계정은 마켓플레이스 대상이 아님) |
| `MODASH_API_KEY` · `MODASH_KR_LOCATION_ID`(선택) | — | — | admin: 선택 | 관리자 아웃리치 [조건으로 수집] 대안(유료) — Modash Discovery API 검색에 대표 조건(팔로워 5만↑ · 여성 60%↑ · 20~40대 80%↑ · 한국 80%↑ · 성장률 ≥0)을 보내 걸러진 후보를 큐에 넣는다. 없으면 버튼만 꺼짐(수동·CSV 는 동작). 페이지당 ≤15건 · 0.01 크레딧/건 |
| `RESEND_API_KEY` | **필수(비밀)** — 주문 확인(고객+브랜드) · 고객 셀프 환불 · 토스 콘솔 취소 · 문의 접수 메일 | — | **brand: 필수(비밀)** — 배송 시작 · 브랜드 환불 · 문의 답변 · **admin: 선택** — 관리자 환불 | 거래 메일(2026-09-22 · `packages/db/src/mail` · docs/emails/README.md "거래 메일"). Resend → API Keys → Create → Permission **Sending access** · Domain `sellery.life`(§5.7). `$lib/server/env.ts` → `configureMail()`. **없으면 발송 비활성**(서버 로그 1회 안내 · 주문·환불 흐름은 정상) — Preview 는 비워 둔다(테스트 결제로 실제 고객 주소에 메일이 가지 않게) |
| `RESEND_API_URL` | — | — | — | 로컬 검증용 목 서버 주소(기본 `https://api.resend.com`). Vercel 에는 넣지 않는다 |
| `RRN_ENC_KEY` | — | **비밀(5단계 0013 · Production + Preview 는 서로 다른 값)** | brand: — · **admin: 선택(지급명세서 자료 `exportRrn` · 0020 · `money.ts` 가 주입 · 인플루언서 앱과 같은 값 · 없으면 RRN_KEY_MISSING)** | 주민등록번호 `pgp_sym_encrypt` 키 → `configureDb({ rrnEncKey })`. **DB·코드·마이그레이션에 없다.** 없으면 `/settle` 의 주민번호 저장만 `RRN_KEY_MISSING`(다른 화면 정상). 생성·회전·백업은 §6.4 |
| `TOSS_PAYOUT_SECRET_KEY` | **비밀**(웹훅 `/api/payouts/webhook` 의 셀러·지급 재조회) | **비밀**(정산 정보 저장 뒤 토스 셀러 등록) | **brand: 비밀**(정산 정보 저장 뒤 셀러 등록) · **admin: 비밀 — 지급대행을 켤 때 필수**(잔액 · [토스로 지급 요청] · 셀러 동기화) | **토스 지급대행(0040 · §5.3.1)** — 지급대행 계약 상점의 **API 개별 연동 시크릿 키**(`test_sk_`/`live_sk_`). 결제위젯 `TOSS_SECRET_KEY`(gsk) 와 **다른 키·다른 종류**. `$lib/server/env.ts`(admin 은 `money.ts`) → `configurePayouts()`. 둘 다 없으면 지급대행 기능이 조용히 비활성(파트너 화면 상태 줄 없음 · 관리자 "키 없음" 안내) — `payout_mode` 가 `manual` 이면 영향 없음 |
| `TOSS_PAYOUT_SECURITY_KEY` | **비밀** | **비밀** | **brand · admin: 비밀** | 〃 **보안 키**(개발자센터 → API 개별 연동 키 → 보안 키 · 64자 16진수) — 셀러 등록 · 지급 요청 본문 JWE(`dir` · `A256GCM`) 암호화(`packages/payments/src/jwe.ts`). 위 키와 같은 상점. Production/Preview 는 라이브/테스트 상점 짝으로 |

앱 환경변수가 **아닌** 것(대시보드에만 입력): 카카오 REST API 키 · Client Secret → Supabase Authentication → Providers → Kakao(§5.2). `NEXT_PUBLIC_INF_HOST` · `NEXT_PUBLIC_BRAND_HOST`(호스트 모드)는 폐기 — 경로 모드만(결정 11). 4 SvelteKit 앱은 `kit.env.dir: '../..'` 로 로컬에서 **루트 `.env.local` 하나**를 읽는다(§7). 비밀은 `$env/dynamic/private`(런타임)라 빌드·CI 에 불필요 — 빌드가 실제 키를 요구하면 설계 위반. `sellery-app` 의 환경변수는 동결 상태 그대로 두고 건드리지 않는다(롤백 시 그대로 쓰인다). 대시보드에서 저장이 실패할 때는 §8.3.

---

## 2. rewrite (`apps/shop/vercel.json`)

JSON 이라 주석을 못 넣으므로 각 줄의 뜻은 여기에 둔다. 규칙(`monorepo-migration.md §1.3`): shop 앱에는 `/influencer` `/brand` `/admin` 으로 시작하는 라우트를 두지 않는다 · shop `/robots.txt` 는 이 셋을 disallow · 리라이트 대상 SvelteKit 앱의 `_app/immutable/*` 은 자기 base 아래라 별도 항목이 없다. `:path*` 는 빈 경로와 트레일링 슬래시를 못 잡아 `/influencer` · `/influencer/` 를 따로 둔다(#18).

| `source` | `destination` | 이유 |
|---|---|---|
| `/influencer/oem` · `/influencer/oem/` · `/influencer/oem/:path*` | `https://makeyourrecipe.vercel.app/influencer/oem…` | 셀러리 브랜딩(인플루언서 PB 제조의뢰) 랜딩 — `apps/myr` · Vercel `myr`(옛 `sellery-branding`)(Root Directory `apps/myr`) · base `/influencer/oem` · **인플루언서 콘솔 규칙보다 앞에 둔다**(순서대로 첫 매치). 공개 주소 sellery.life/influencer/oem (2026-10-19) |
| `/influencer` · `/influencer/` · `/influencer/:path*` | `https://sellery-influencer.vercel.app/influencer…` | 인플루언서 콘솔(SvelteKit · S5 PR-10 #20 부터). 콘솔 전용 `/influencer/auth/{confirm,signout}` 도 이 줄로 간다(결정 15) |
| `/brand` · `/brand/` · `/brand/:path*` | `https://sellery-brand.vercel.app/brand…` | **브랜드 콘솔(SvelteKit SSR · 1단계부터)** — 콘솔 전용 `/brand/auth/{confirm,signout}` 도 이 줄로 간다. 데모 화면은 `(demo)` 그룹(`/brand/demo` · `/brand/demo-*` · `/brand/camps` …)으로 옮겨져 `PUBLIC_DEMO=1` 일 때만 열린다(데모 띠 + `noindex` + `/brand/robots.txt` disallow 는 그대로) |
| `/admin` · `/admin/` · `/admin/:path*` | `https://sellery-admin.vercel.app/admin…` | 결정 D — 데모 노출(데모 띠 + `noindex` + `/admin/robots.txt` disallow) |

콘솔이 도메인 루트에서 쓰는 경로는 리라이트 없이 **shop 의 SvelteKit 포트**가 받는다(1:1 이식 — 결정 15): 옛 가입 메일 착지 `GET /auth/confirm?token_hash=…&type=signup&next=/influencer/home`(파트너면 `createSellerFromSignup` 뒤 `/influencer/home` 302) · `/api/health`. S5 부터 콘솔은 자기 사본 `/influencer/auth/{confirm,signout}` 을 쓴다(가입 메일 `emailRedirectTo` 는 `${origin}/influencer/auth/confirm?next=…`).

`/_next/:path*` 규칙(S4 임시 · Next 정적 자산)은 PR-10 에서 삭제됐다. 리라이트 대상 프로젝트 이름을 바꾸면 이 파일도 같이.

---

## 3. 도메인 전환 (S4 — 2026-09-21 완료)

`monorepo-migration.md §1.6` 의 실행 체크리스트. 코드는 PR-7(#17) · PR-10(#20) 으로 끝났고 아래는 2026-09-21 에 Vercel API 로 실행한 대시보드·CLI 작업의 **기록**이다.

### 3.0 사전 준비

- [x] PR-7 병합 → `sellery-shop` Production 배포 성공. `sellery-brand` · `sellery-admin` · `sellery-influencer` 도 데모 띠가 든 배포가 Production.
- [x] `sellery-shop` **Production 환경변수** 확정(§1.2 표) — `PUBLIC_SITE_URL=https://sellery.life` · `PUBLIC_SUPABASE_*` · `SUPABASE_SERVICE_ROLE_KEY` · `PUBLIC_TOSS_CLIENT_KEY`/`TOSS_SECRET_KEY`(실판매 전까지 **테스트 짝** — §5.3) · `CRON_SECRET`. 재배포 완료.
- [x] `sellery-shop.vercel.app` 에서 S3 검증 재실행 — `/api/health` 200 `ok:true` · `/account/orders` `cache-control: private, no-store` · 토스 테스트 카드 결제 + 환불(shop Preview 에서 확인).
- [x] 리라이트 통과 확인 — `/influencer/login` 200 · `/influencer/home` 302 · `/brand/` `/admin/` 200(SvelteKit) · `/brand/robots.txt` `Disallow: /`.
- [x] Supabase → Authentication → URL Configuration: Site URL `https://sellery.life` · Redirect URLs 에 `https://sellery.life/**` · `https://sellery-shop.vercel.app/**` · `https://*-weglow-team.vercel.app/**` · `https://sellery-app.vercel.app/**`(2026-09-28 삭제 시 제거) — 변경 없음.
- [x] 토스 웹훅 URL **`https://sellery.life/api/payments/webhook` 그대로**(테스트 · 라이브 상점) — 호스트가 같으므로 바꿀 것이 없고, 도메인이 옮겨지는 순간부터 shop 이 받는다.

### 3.1 Vercel Domains 이동 (`sellery-app` → `sellery-shop`)

같은 팀 안의 이동이라 **DNS 는 손대지 않았다**(호스팅케이알 `@` · `www` 의 `A 76.76.21.21` 그대로 — §3.8).

- [x] `sellery-app` Domains 에서 `www.sellery.life` · `sellery.life` 제거 → `sellery-shop` Domains 에 `sellery.life` · `www.sellery.life`(→ apex 308) 추가 — Vercel API 로 실행, 인증서 정상 발급.
- [x] `inf.sellery.life` 는 더 이상 쓰지 않아 `sellery-app` 에서 제거(호스트 모드 폐기 · 결정 11).
- [x] `sellery-app` 은 도메인 없이 **동결**(§1.1) — Ignored Build Step `exit 0`, 마지막 Production 배포를 롤백 대상으로 유지.

### 3.2 환경변수 확인 (이동 뒤)

- [x] 4 프로젝트 Production `PUBLIC_SITE_URL=https://sellery.life` · Preview `https://sellery-shop.vercel.app` → 4 프로젝트 모두 재배포(§8.3 의 재배포 주의 참고).
- [x] `sellery-app` 의 `NEXT_PUBLIC_SITE_URL` 은 `https://sellery.life` 그대로(동결 — 롤백 시 그대로 쓰인다).

### 3.3 Supabase

- [x] URL Configuration 변경 없음(`https://sellery.life/**` 가 이미 있다). 콘솔 가입 메일의 `RedirectTo` 는 `https://sellery.life/influencer/auth/confirm?next=…` — 리라이트로 `sellery-influencer` 가 받는다(§2).
- [x] 카카오 개발자 앱 Redirect URI 는 Supabase 콜백(`…supabase.co/auth/v1/callback`) 이라 **무관**.

### 3.4 토스페이먼츠

- [x] 웹훅 URL 변경 없음. 토스 테스트 카드 결제 + 환불을 shop Preview 에서 확인.
- [ ] 실판매 시점이면 Production 에 **라이브 짝**(`live_gck_` + `live_gsk_`) — 둘을 함께, Redeploy(§5.3). 아직 테스트 짝.

### 3.5 확인 (curl · 브라우저)

| 확인 | 명령 | 기대 | ✅ 2026-09-21 |
|---|---|---|---|
| 도메인이 shop | `curl -sI https://sellery.life/` | 200 · `x-vercel-id` 있음 · `x-powered-by: Next.js` **없음**(SvelteKit) · `www.sellery.life` → 308 `https://sellery.life/` | ✅ 200 SvelteKit · www 308 |
| 헬스 | `curl -s https://sellery.life/api/health` | 200 `{"ok":true,"checks":{"supabaseAdmin":"ok","toss":"ok"}}` — 503 이면 Logs `[health]` | ✅ `ok:true` |
| 판매 링크 | `curl -sD - -o /dev/null https://sellery.life/s/jiyu_beauty/c1` · `curl -sI https://sellery.life/c/c1` | 200 + `set-cookie: slry_linkctx=c1; …HttpOnly; SameSite=Lax; Secure` · `/c/c1` → 308 | ✅ 쿠키 설정 · 308 |
| 캐시 헤더 | `curl -sI https://sellery.life/account/orders` | `cache-control: private, no-store` | ✅ |
| robots | `curl -s https://sellery.life/robots.txt` | `/api/` `/checkout` `/account` `/login` `/auth/` `/influencer` `/brand` `/admin` disallow · `/s/` `/c/` allow | ✅ |
| 콘솔(SvelteKit) | `curl -sI https://sellery.life/influencer/login` · `curl -sI https://sellery.life/influencer/home` | 200(SvelteKit · title `로그인 — 셀러리 파트너`) · 302 `/influencer/login?next=%2Finfluencer%2Fhome` | ✅ 200 · 302 |
| 콘솔 로그인 | 파트너 계정으로 로그인 → `/influencer/home` · 내 정보 · 로그아웃(`POST /influencer/auth/signout` → 303) | 같은 브라우저에서 `sellery.life/` 고객 홈 persona 가 **로그아웃 상태가 아님**(같은 세션 · 콘솔 `foreign` 안내로 이어짐) | (브라우저 시나리오 — `inf-console-plan.md §7` 2단계 재실행 시) |
| 카카오 → 결제 | `/login` 카카오 → `next` 복귀 → LIVE 캠페인 `구매하기` → 테스트 결제 1건 → `/checkout/success` → `/account/orders` 1건 → 환불 → `환불 완료` | `app-plan §11.3` | ✅ shop Preview 에서 테스트 카드 결제 + 환불 |
| 데모 | `curl -sI https://sellery.life/brand/` · `/admin/` · `curl -s https://sellery.life/brand/robots.txt` | 200(SvelteKit) + 맨 위 **데모 띠** · 응답 HTML 에 `<meta name="robots" content="noindex, nofollow">` · robots `Disallow: /` | ✅ 200 · noindex · Disallow |
| 약관 | `curl -sI https://sellery.life/terms` · `/privacy` | 200 | ✅ |
| 세션 공유 | 콘솔 로그인 뒤 DevTools `document.cookie` 에 `sb-ocxppeuoiysnkwwujvko-auth-token` · 로그아웃 뒤 고객 홈 persona 즉시 해제 | §0 쿠키 공유 | (브라우저 시나리오) |
| 로그 | Vercel `sellery-shop` Logs 5분 | `permission denied` · env 누락 · `CONFIG_ERROR` 없음 | ✅ |

### 3.6 롤백

- ~~`sellery-app` 도메인 되돌리기~~ — `sellery-app` 은 2026-09-21 삭제됐다(동결 배포 `sellery-lhpqlxil7…` 포함). 도메인 롤백 대상은 없다.
- **현재 롤백 수단**: shop 앱 자체의 문제면 도메인은 두고 Vercel → `sellery-shop` → Deployments → 이전 배포 "Promote to Production"(Instant Rollback). 콘솔 문제면 `sellery-influencer` 에서 같은 방법.

### 3.7 전환 뒤 정리 (같은 날)

- [x] README "현재 서비스 상태" · CLAUDE.md 같은 절 · 이 문서 §0 의 `<!-- S4 -->` 문장 삭제 — S5 PR-11.
- [x] `web/DEPLOY.md §6` 도메인 표 → 이 문서 §3.8 로 이동(S5 PR-11).

### 3.8 도메인 · DNS 현황 (2026-09-21)

등록기관 **호스팅케이알**, 네임서버 `ns1~4.hosting.co.kr`. DNS 레코드는 호스팅케이알 → 도메인 → "DNS 레코드 관리". Vercel 쪽 도메인은 전부 `sellery-shop`(§1.1). **호스팅케이알 주의**: 레코드 목록에 보여도 네임서버 4대에 실리기까지 20~40분, 서버마다 시차가 있다(`nslookup -type=A <host> ns1.hosting.co.kr` 로 서버별 확인). 로컬 KT 리졸버는 더 늦으니 `8.8.8.8`/`1.1.1.1` 로 본다. Vercel 인증서가 "being generated" 에서 멈추면 `vercel certs issue sellery.life www.sellery.life --scope weglow-team`.

| 호스트 | 레코드 | 용도 | 상태 |
|---|---|---|---|
| `@` | `A 76.76.21.21` | `sellery.life` → `sellery-shop` | 연결 완료(2026-09-18 인증서 발급 · 2026-09-21 프로젝트 이동) |
| `www` | `A 76.76.21.21` 권장 (CNAME `cname.vercel-dns.com` 은 호스팅케이알이 존에 싣지 않았다 — 2026-09-18) | apex 로 308(Vercel Domains 에서 설정) | 2026-09-21 308 확인 |
| `inf` | (미사용) | 호스트 모드 폐기(결정 11) — Vercel 도메인 2026-09-21 제거. 호스팅케이알의 `inf` A 레코드는 지워도 된다 | 해제 |
| `brand` | (미사용 — 경로 모드 `sellery.life/brand`) | — | — |
| (메일) | Resend 가 보여 주는 DKIM(TXT 또는 CNAME) · SPF(TXT) · DMARC(TXT) | `noreply@sellery.life` 발신(§5.5) | §5.5 표에 기록 |

---

## 4. S5 진행표

| 시점 | 변경 | 상태 |
|---|---|---|
| S5 PR-10 | `apps/shop/vercel.json` `/influencer*` → `sellery-influencer.vercel.app` · `/_next/:path*` 줄 **삭제** | ✅ #20 (2026-09-21) |
| S4 도메인 이동 | `sellery.life` · `www` → `sellery-shop` · `PUBLIC_SITE_URL` 4 프로젝트 · `sellery-app` 동결 | ✅ 2026-09-21 (§3) |
| S5 PR-11 | `web/` 삭제 · `.github/workflows/web-ci.yml` 삭제 · `web/DEPLOY.md §3 · §4 · §6 · §8` 을 이 문서 §5 · §6 · §3.8 · §10 으로 이동 · README/CLAUDE.md 서비스 상태 갱신 | ✅ 이 PR (2026-09-21) |
| 브랜치 보호 | required check 는 `프로토타입 점검` 뿐(`web-ci` 는 required 가 아니었다) — 제거할 것 없음 | ✅ 확인 2026-09-21 |
| 뒷정리 | Supabase Redirect URLs 에서 `https://sellery-app.vercel.app/**` 제거 · 옛 secret key `default` 삭제(2026-09-21 대화 노출로 회전) → Vercel `sellery-app` 프로젝트 삭제(결정 10 · A — 1주 대기 없이 당일) | ✅ 2026-09-21 |
| 이후 | 인플루언서 콘솔 3~6단계(`inf-console-plan.md §7`) → `apps/brand` → `apps/admin` | ☐ |

---

## 5. 외부 서비스 설정 (코드 밖 · 대시보드)

전부 `sellery.life` 호스트 기준이라 Vercel 프로젝트 이동과 무관했다. 값은 대시보드에만.

### 5.1 Supabase (`sellery`, ref `ocxppeuoiysnkwwujvko`)

- **Authentication → Providers → Kakao**: Enabled, Client ID = 카카오 REST API 키, Client Secret = 카카오 Client Secret(§5.2). 콜백 URL 은 Supabase 가 보여 주는 `https://ocxppeuoiysnkwwujvko.supabase.co/auth/v1/callback`.
- **Authentication → URL Configuration**:
  - Site URL: `https://sellery.life`
  - Redirect URLs (전부 있어야 한다): `https://sellery.life/**` · `https://sellery-shop.vercel.app/**` · `https://*-weglow-team.vercel.app/**`(Preview) · `http://localhost:5176/**`(shop dev).
  - 여기 없는 `redirectTo` 는 Site URL 로 떨어져 `next` 를 잃는다 — Preview 브랜치 도메인도 와일드카드로 포함시킬 것. Next 시절의 `http://localhost:3000/**` · `https://inf.sellery.life/**` 는 더 쓰지 않는다.
- **키**: Settings → API 의 URL · anon · service_role 을 §1.2 표대로. service_role 은 서버 전용.
- **Realtime (2026-10-08 · 콘솔 실시간 갱신)**: Project Settings → Realtime 에서 **"Allow public access"(공개 채널 허용) 이 켜져 있어야 한다**(새 프로젝트 기본값 ON — "private channels only" 로 바꾸면 구독이 `CHANNEL_ERROR` 로 끝나고 콘솔은 폴링만 쓴다 · 기능이 멈추지는 않는다). 캠페인 상세는 공개 Broadcast 채널 `campaign:<campaigns.id>` 를 anon 키로 구독하고, 서버가 쓰기 직후 `POST <url>/realtime/v1/api/broadcast`(service role · `{kind, at}` 만 · 본문 없음) 로 신호를 보낸다 — `packages/db/src/realtime.ts` 헤더. 새 환경변수·마이그레이션·RLS 는 없다(`PUBLIC_SUPABASE_URL` · `SUPABASE_SERVICE_ROLE_KEY` 그대로). 로컬 CLI(`supabase start`)는 `[realtime] enabled = true` 기본값으로 바로 된다.
- 스키마·권한: §6.

### 5.2 카카오 개발자 앱

- 카카오 로그인 활성화, **Redirect URI** 에 `https://ocxppeuoiysnkwwujvko.supabase.co/auth/v1/callback` (앱 도메인이 아니라 Supabase 콜백 — 도메인 이전과 무관).
- 동의 항목: 닉네임 · 이메일. **이메일을 필수 동의로 받으려면 비즈 앱 전환**이 필요 — 미전환이면 선택 동의라 `user.email` 이 null 일 수 있고 앱은 이미 optional 로 다룬다(`app-plan.md §4.1`).
- 앱은 `signInWithOAuth` 에 `scopes` 를 지정하지 않는다 — 동의 항목은 카카오 콘솔이 결정.

### 5.3 토스페이먼츠 (상점 `NHN_shingoonk`)

- **키**: 개발자센터 → 내 개발정보 → **결제위젯 연동 키**. 테스트 짝(`test_gck_`/`test_gsk_`)은 루트 `.env.local` 과 Vercel `sellery-shop` Preview, 라이브 짝(`live_gck_`/`live_gsk_`)은 실판매 직전 Vercel Production. 라이브 전환은 **둘을 함께**(`PUBLIC_TOSS_CLIENT_KEY` 는 빌드 시 인라인이라 Redeploy). API 개별연동 키(`ck_/sk_`)를 섞으면 위젯이 안 뜨거나 승인 실패.
- **위젯 설정**(상점관리자 → 결제위젯): 결제수단에서 **가상계좌 · 계좌이체 비활성화**(카드 · 간편결제만 — 승인 응답이 200 이어도 `WAITING_FOR_DEPOSIT` 이면 돈이 없는 상태, glo 실사고 · 앱은 `status==='DONE'` 만 인정). UI 변형 이름 2개(결제수단 · 약관)를 확인해 결제수단 값을 `PUBLIC_TOSS_WIDGET_VARIANT` 에, 약관은 `AGREEMENT` 인지 확인(다르면 `packages/ui/src/site/checkout/PaymentWidget.svelte` 의 `AGREEMENT_VARIANT_KEY` 수정).
- **웹훅 URL** (개발자센터 → 웹훅, 테스트 상점 · 라이브 상점 각각):

  | 시점 | 웹훅 URL |
  |---|---|
  | 프로덕션 | `https://sellery.life/api/payments/webhook` |
  | shop Preview 로 테스트할 때 | `https://sellery-shop.vercel.app/api/payments/webhook`(또는 브랜치 고정 도메인) |
  | 로컬 테스트 | 터널 URL + `/api/payments/webhook` (`app-plan.md §11.4` · §7) |

  이벤트 `PAYMENT_STATUS_CHANGED` (`DEPOSIT_CALLBACK` 은 무관 — 켜 두어도 무해). 웹훅은 **서명이 없는 공개 엔드포인트**다 — 앱(`apps/shop/src/routes/api/payments/webhook/+server.ts` → `@sellery/payments` `checkout-sync`)은 본문을 믿지 않고 `paymentKey` 재조회로만 상태를 바꾸며(`app-plan.md §7.3`), 그 위에 **Vercel Firewall(Custom Rules → Rate Limit) 로 `/api/payments/webhook` 에 IP 기준 레이트리밋(예: 분당 60)** 을 건다(플랜에 없으면 upstash ratelimit 을 라우트 앞에 — 다음 슬라이스). 콘솔의 "웹훅 테스트 전송" 으로 등록을 확인한다(§10).
- **운영 규칙**: 토스 콘솔에서 **부분취소를 하지 않는다**(슬라이스 1 은 전액 취소만 정식 지원 — 부분취소는 `payment_events handled=false` 큐로 남아 수동 정산 조정). 정산 완료 캠페인 · 샘플 주문의 콘솔 취소도 같은 큐(`orders.status='CANCELED'`)로 간다(§8.2 운영 큐).

#### 5.3.1 토스 지급대행(Payouts) — 정산 지급 자동화 (0040 · 2026-10-07 대표 결정)

이체 파일 대신 토스가 파트너 계좌로 입금한다(`docs/admin-console-plan.md` "정산·돈" §7 · 토스 문서 `guides/v2/payouts` · `reference/additional`). 코드는 전부 들어가 있고 **`platform_settings.payout_mode` 가 `manual`(기본) 인 동안은 아무것도 달라지지 않는다.**

- **계약**: 토스페이먼츠 **지급대행 서비스 계약**(별도 심사 · 상점에 지급대행 활성화). 지급 재원은 토스 지급대행 잔액(`GET /v2/balances` — 정산금이 상점 잔액으로 들어오고 거기서 셀러에게 나간다). 테스트 상점에서는 잔액이 0 이고 지급 요청은 실패한다.
- **정정(2026-11-19 · 대표 확인 · MYR 지급대행 준비 중 실측)**: `peerkeamf5` 는 **의사 CRM 서비스가 실제로 쓰는 지급대행 상점**이고 **셀러리 · MYR 지급대행은 아직 신청 전**이다(아래 "결정"은 그 상점을 빌려 쓰자는 뜻 — 셀러리 계약이 아니다). 라이브 키로 지급하면 의사 CRM 정산 대금에서 나가므로 **테스트 키만** 쓴다. 이 상점에는 **API 키 접근 정책**이 켜져 있어, IP 허용 목록이던 때 Vercel 서버에서 부르면 `403 API_KEY_ACCESS_DENIED` 였다(셀러리 관리자 `/admin/settle/payouts` 잔액 줄 · 요청 IP 54.117.x — Vercel IP 는 매번 바뀐다). 2026-11-19 테스트 키 정책을 **국가(한국) 허용**으로 바꿔 서울 리전(icn1) 함수에서 통과한다. 같은 날 테스트 환경 지급대행 API 가 `403 FORBIDDEN_REQUEST` 였다가 토스 처리 뒤 200. 실서비스는 셀러리 · MYR 각자 지급대행을 신청해야 한다(접근 정책을 켜면 국가 허용 또는 Vercel Static IPs).
- **MID 결정 — A(2026-10-08 대표)**: 지급대행 상점은 `peerkeamf5`. 이 상점은 **같은 회사의 다른 서비스와 함께 쓰므로 지급대행 잔액(`GET /v2/balances`)이 공유 풀**이다 — 잔액이 있어도 전부 셀러리 몫이 아니다. 그래서 **공유 잔액 가드**(0043 · `packages/payments/src/payout-rules.ts` `checkPayoutGuard` · 앱 `requestDuePayouts` 와 `partner-admin.mjs toss-payout-request` 둘 다): 한 배치가 ① 토스 `availableAmount`(못 읽으면 `BALANCE_UNKNOWN` → 요청 안 함) ② 셀러리 지급 대기 합계(requestable 행의 합 = 우리 몫 · `QUEUE_EXCEEDED`) ③ 하루(KST) 요청 합계 + 이번 ≤ `platform_settings.payout_daily_cap`(기본 ₩5,000,000 · `payout-cap <원>` · `DAILY_CAP_EXCEEDED`) 를 넘으면 **한 건도 보내지 않고** `payout_events`(`request.refused`)에 남긴다. 오늘 합계는 `toss_requested_at` 이 오늘인 행 중 REQUESTED · IN_PROGRESS · COMPLETED(취소·거절·실패·삭제 제외). 관리자 `/admin/settle/payouts` 상단에 "토스 잔액 · 셀러리 지급 대기 · 오늘 요청 / 상한" 한 줄과 사전 경고. (B · `NHN_shingoonk` 계약)로 바꿔도 코드는 같고 환경변수 값만 달라진다 — `TOSS_PAYOUT_SECRET_KEY`(그 상점의 API 개별 연동 시크릿) · `TOSS_PAYOUT_SECURITY_KEY`(보안 키). 어느 쪽이든 `TOSS_SECRET_KEY`(결제위젯 gsk) 와는 **다른 키**다 — 섞으면 401. 라이브 전환은 `toss-live-switch.mjs`(§8.1).
- **키 이름**: §1.2 표의 `TOSS_PAYOUT_SECRET_KEY` · `TOSS_PAYOUT_SECURITY_KEY` — Production 4 프로젝트 전부(admin 은 `money.ts`, 나머지는 `$lib/server/env.ts` 가 `configurePayouts()` 로 주입). Preview 는 테스트 상점 키.
- **웹훅 등록**(개발자센터 → 웹훅 · 지급대행 상점): URL `https://sellery.life/api/payouts/webhook` · 이벤트 `seller.changed` · `payout.changed`. 결제 웹훅과 같은 원칙 — **서명이 없으므로 앱은 본문을 믿지 않고 id 재조회로만 반영**(`apps/shop/src/routes/api/payouts/webhook/+server.ts` → `@sellery/payments/server/payouts` `handleSellerChanged` · `handlePayoutChanged`). Vercel Firewall 레이트리밋을 `/api/payouts/webhook` 에도 건다. Preview 로 테스트할 때는 `https://sellery-shop.vercel.app/api/payouts/webhook`.
- **MYR 웹훅(2026-11-19 · 0124 · docs/myr.md 7-7 5번)**: 같은 지급대행 상점(시범운영 `peerkeamf5` 테스트)에 `https://myr-shop.vercel.app/api/payouts/webhook` · `seller.changed`(자동 이체 때 `payout.changed`)를 더 등록한다(대표 확인). 셀러리 · 의사 CRM 웹훅과 같은 상점에 함께 있어도 각자 모르는 셀러를 200 으로 넘긴다(MYR 은 `sellers.myr_toss_ref` 가 있는 행만 · id 재조회).
- **흐름**: 파트너가 `/settle` 에서 정산 정보를 저장 → 앱이 `POST /v2/sellers`(JWE) 로 토스 셀러 등록 → 개인/개인사업자는 토스가 **본인인증 문자**(`settle_phone` · 브랜드 `manager_phone`)를 보내고 `APPROVAL_REQUIRED` → 인증 뒤 `PARTIALLY_APPROVED`(주 1천만 원) → 1천만 초과 시 `KYC_REQUIRED` → `APPROVED`. 관리자 `/admin/settle/payouts` 에서 [토스로 지급 요청](즉시 EXPRESS · 영업일 08~15시 / 예약 SCHEDULED) → `payout.changed` 웹훅 `COMPLETED` 면 자동 **지급 완료**(이체 파일 흐름의 [지급 완료] 와 같은 전이 · 메모 `토스 지급대행 <id>`).
- **켜기**: 키 투입 → 재배포 → 파트너에게 정산 정보 재저장(또는 `partner-admin.mjs toss-seller-sync`)으로 셀러 등록 → `node packages/db/scripts/partner-admin.mjs payout-mode toss`(보류 조건에 `PHONE_MISSING` · `TOSS_SELLER_PENDING` 이 더해지고 전체 지급을 재검사) → 관리자 화면에서 요청. 되돌리기 `payout-mode manual`(토스 조건 보류가 풀리고 이체 파일로).
- **테스트 상점 한계(2026-10-07 실측 · `peerkeamf5` test_sk)**: `GET /v2/balances` 200(잔액 0) · 셀러 등록은 JWE 본문을 토스가 복호해 **국세청 사업자 상태까지 검증**한다(`INVALID_BUSINESS_NUMBER — not registered`) → 가짜 번호로는 셀러를 만들 수 없고, 테스트 상점은 CORPORATE 만 `KYC_REQUIRED` 까지 간다(문서). 실제 사업자번호를 가진 브랜드 계정으로 등록 → 삭제(`toss-seller-delete`)로 리허설한다. 지급 요청은 잔액이 있어야 하므로 라이브 계약 뒤 소액으로.
- **운영 스크립트**: `payout-mode` · `toss-balance` · `toss-queue` · `toss-seller-sync <seller|brand> [--brand]` · `toss-seller-delete` · `toss-payout-request [--all|--id] [--express|--date]` · `toss-payout-refresh` · `toss-payout-cancel`(§8.1). 원문 기록은 `payout_events`(결제 `payment_events` 와 분리).

### 5.4 다음 우편번호 API

외부 스크립트 `t1.daumcdn.net` — 체크아웃 배송지 입력에 쓴다. CSP 를 두면 허용 목록에 추가.

### 5.5 파트너 이메일 인증 (Supabase Auth — 인플루언서 콘솔 2단계, `inf-console-plan.md §4.1 · §4.8`)

인플루언서(나중에 브랜드) 계정은 **이메일/비밀번호 + 인증 메일**이다(고객 카카오 계정과 별개). 인증 메일 링크를 누르는 요청(`/influencer/auth/confirm` — `apps/influencer/src/routes/(console)/auth/confirm/+server.ts`; shop 의 `/auth/confirm` 도 같은 일을 한다)이 `sellers` 행을 만들고 바로 콘솔에 들여보낸다 — 수동 심사 없음. 아래 값은 저장소로는 확인할 수 없으므로 **대시보드에서 설정한 뒤 "현재값" 열에 기록**한다.

| 항목 | 설정할 값 | 현재값(기록) |
|---|---|---|
| Authentication → Providers → **Email** | Enable **ON** · **Confirm email ON** · Minimum password length **8** (앱 규칙은 영문+숫자 8자 이상 — `packages/db/src/partner/signup-rules.ts`, 클라이언트·서버가 따로 검사) · Secure email change ON(기본) | ☐ 미기록 |
| Authentication → URL Configuration → **Redirect URLs** | §5.1 의 목록. 경로 모드라 `https://sellery.life/**` 하나로 콘솔 착지(`/influencer/auth/confirm?next=…`)까지 덮는다 — 없으면 `emailRedirectTo`/`redirectTo` 가 Site URL 로 떨어져 `next` 를 잃고 콘솔이 아니라 고객 홈에 착지한다 | ☐ |
| Authentication → Emails → **SMTP Settings (Custom SMTP)** | **Resend**: Host `smtp.resend.com` · Port `465` · Username `resend` · Password = **Resend API key**(비밀 — 이 문서·코드·PR 어디에도 쓰지 않는다) · Sender email `noreply@sellery.life` · Sender name `Sellery`. **Sender email 은 반드시 Resend 에서 Verified 된 도메인(`sellery.life`) 주소** — 다른 도메인이면 Auth Logs 에 `550 This API key is not authorized to send emails from <도메인>` 이 찍히고 가입 폼은 "가입 처리에 실패했어요" 만 보인다(2026-09-21 `noreply@weglow.biz` 로 실제 발생). 메일함이 있을 필요는 없다(도메인 소유 확인만). 기본 Supabase SMTP 는 시간당 소량·팀원 주소 위주라 외부 인플루언서에게 가지 않는다 | ☐ |
| Resend 대시보드 → **Domains** | `sellery.life` 추가 → 호스팅케이알 "DNS 레코드 관리" 에 Resend 가 보여 주는 레코드를 그대로 추가 → Verified. 2026-09-21 확인된 레코드: `resend._domainkey` TXT(DKIM) · `send` CNAME `send.forge.rmta.net` · `rsend` CNAME `rsend-apne1.forge.rmta.net`(리전 ap-northeast-1). `_dmarc` TXT 는 아직 없음(권장). 호스팅케이알은 반영에 20~40분(§3.8) | ✅ 2026-09-21 |
| Authentication → **Rate Limits** | 이메일 발송 한도(시간당) 확인 — Custom SMTP 를 켜야 상향할 수 있다. 앱의 [메일 다시 보내기] 는 60초 쿨다운 | ☐ |
| Authentication → Emails → **Templates** | 3종(Confirm signup · Reset password · Invite user)의 링크를 **token_hash 방식**으로 바꾼다 — 본문·제목은 [`docs/emails/`](emails/README.md)(정본 · 그대로 붙여넣기). **2026-11-05 MYR 문구로 교체**(셀러리 운영 중단) — 템플릿은 프로젝트당 1벌 · 제목도 README 표대로 · SMTP Sender name `MYR` | ☐ |

**링크 방식.** 기본 `{{ .ConfirmationURL }}` 은 PKCE(`?code=`) 링크라 **가입한 브라우저에서만** 열리고, 데스크톱에서 가입하고 휴대폰 메일 앱에서 열면 실패한다. `{{ .RedirectTo }}` 는 앱이 넘긴 `emailRedirectTo`(예 `https://sellery.life/influencer/auth/confirm?next=%2Finfluencer%2Fhome`) 그대로이므로 거기에 `&token_hash={{ .TokenHash }}&type=signup|recovery|invite` 만 붙인다(`auth/confirm/+server.ts` 가 `verifyOtp({ type, token_hash })` 로 세션을 만든다). 로고는 `https://sellery.life/email/celery.png`(`apps/shop/static/email/celery.png` · 불변).

- 로컬·Preview 확인(실제 메일 없이): `auth.admin.generateLink({ type:'signup'|'magiclink'|'recovery', email })` 의 `hashed_token` 으로 `GET /influencer/auth/confirm?token_hash=…&type=…&next=/influencer/home` 을 열면 같은 경로를 탄다. 시드 연결은 `node packages/db/scripts/dev-seller.mjs --email … --seller s1`(production 거부), 실제 계약자 초대는 `node packages/db/scripts/partner-admin.mjs invite <email> --link s2`(§8.1).
- 운영 절차(관리자 화면 없음): 가입 완료·채널 [인증 확인] 은 Slack 한 줄(`SLACK_WEBHOOK_URL`, 선택 — 이메일·핸들 없이) → `partner-admin.mjs channels --pending` → 인플루언서 프로필 bio 또는 `@makeyour.recipe` DM 수신함에서 코드 `SLRY-XXXX` 확인 → `verify-channel <ch>`. 정지·복귀는 `suspend`/`reactivate`, 목록은 `list`. **`@makeyour.recipe` DM 수신함 확인 담당자**를 정한다(`inf-console-plan.md §7` 2단계).

### 5.6 관리자 계정 (`profiles.role='admin'`)

`profiles.role` 은 `customer|seller|brand|admin` 을 허용하지만(`0001_init.sql:51`) **`admin` 을 넣는 코드 경로가 없다** — 가입 트리거(`handle_new_user`)는 `customer`, 인플루언서는 `create_seller_from_signup` 이 `seller` 로 바꾼다. 관리자는 수동 생성뿐이다. `app_role()`(`0001_init.sql:87` · security definer · `authenticated` 에만 execute)이 이 값을 읽고, `apps/admin` 의 게이트가 그것으로 판정한다.

| 계정 | 용도 | 비밀번호 | 생성 |
|---|---|---|---|
| `official@weglow.biz` | 공용 1개(운영 결정 2026-09-21). `/admin` 콘솔 | 팀 금고 보관 — 이 문서·코드·PR 에 쓰지 않는다 | ✅ 2026-09-21 |
| `myradmin@weglow.biz` | MYR 운영 콘솔 `myr-admin`(2026-12-01 대표 결정 · 이 계정 하나로 운영 · 같은 판정이라 셀러리 `/admin` 에도 들어간다) | 대표 보관 — 쓰지 않는다 · 로컬 DB 도 같은 값(`dev-admin.mjs`) | ✅ 2026-12-01 |

**생성 절차**(루트에서 · 실 운영 DB 작업이다 · 멱등하지 않으니 중복 생성 주의)

```bash
# 1) auth 계정 — email_confirm:true 라 확인 메일 없이 바로 로그인된다. 같은 이메일이 있으면 skip
node --env-file=.env.local packages/db/scripts/dev-user.mjs <email> <password>

# 2) role 승격 — profiles 행은 1) 직후 트리거가 role='customer' 로 만들어 둔다
npx supabase db query --linked \
  "update public.profiles set role='admin' where id = (select id from auth.users where email='<email>')"
```

CLI 링크가 아직 없으면 2)를 service role 키 + `@supabase/supabase-js` 로 대신할 수 있다(`profiles` 는 `revoke all from anon, authenticated` 라 service role 필요). Step 1 은 CLI 가 필요 없다.

**로컬 개발용 관리자 계정은 스크립트로** — `node --env-file=.env.local packages/db/scripts/dev-admin.mjs --email admin@local.test --pending-channel`(§8.1). 계정 생성 + `role='admin'` 승격 + 채널 인증 대기 1건을 한 번에 하고 멱등하다. `npx supabase db reset` 뒤 같은 한 줄로 복구된다. **production 은 거부**하므로 운영 계정은 위 절차를 쓴다.

**검증** — 실제 세션에서 확인한다. 대시보드 SQL Editor 에서 `app_role()` 을 호출하면 `auth.uid()` 가 없어 `null` 이 나오는 것이 정상이다.

```
signInWithPassword(email, password) → rpc('app_role') === 'admin'
대시보드: Authentication → Users 에서 Confirmed ✓ · SQL Editor 에서
  select u.email, p.role from auth.users u join public.profiles p on p.id=u.id where u.email='<email>'
```

**주의**

- 아이디가 공개돼 있다 — `official@weglow.biz` 는 전자상거래법상 모든 페이지 푸터·개인정보처리방침에 실리는 고객센터 주소다(`packages/db/src/company.ts`). 공격자에게 아이디는 주어진 값이므로 비밀번호는 서비스 이름이 들어가지 않은 랜덤 문자열이어야 한다. **미교체 상태다(2026-09-28 기준)** — 관리자 콘솔 실서비스 전환(PR #38~#69)이 끝났고, 2026-09-28 정리(§6.5)로 이 계정이 **DB 의 유일한 계정**이 되었다. 정지 · 채널 인증 승인 · 정산 실행 · 브랜드 대행 발신이 모두 이 하나에 달려 있으니 오픈 전에 교체한다.
- `role='admin'` 은 게이트를 통과하는 유일한 조건이고, 관리자 화면은 service role 로 동작해 RLS 를 우회한다. 회수는 같은 방식으로 `role='customer'` 로 내리거나 Authentication → Users 에서 계정 삭제.
- Basic Auth 이중 잠금(`ADMIN_PASSWORD`)은 `app_role()='admin'` **위에** 얹는 선택 항목이며 단독 인증이 아니다(`app-plan.md §3`). glo 의 `/admin` Basic Auth 블록은 복사하지 않는다 — 세션 갱신을 건너뛰는 구조다.

### 5.7 거래 메일 — Resend HTTP API (2026-09-22 · 대표 결정 "이메일 보내야지")

주문 확인(고객 + 브랜드) · 배송 시작 · 환불 완료 · 문의 답변/접수 메일을 **앱 서버가 Resend `POST https://api.resend.com/emails` 로 직접** 보낸다(Supabase Auth 메일 §5.5 와 별개 · 같은 Resend 계정 · 같은 도메인). 템플릿·훅 위치·멱등 규칙은 [`docs/emails/README.md`](emails/README.md) "거래 메일", 코드는 `packages/db/src/mail/{layout,templates,resend}.ts` + `packages/db/src/server/{mail,mail-events}.server.ts`.

| 항목 | 설정할 값 | 현재값(기록) |
|---|---|---|
| Resend → **Domains** | `sellery.life` Verified(§5.5 와 같은 항목 — 이미 완료). 발신은 `Sellery <noreply@sellery.life>` 고정(`MAIL_FROM_DEFAULT`) — 다른 도메인은 `403 not authorized to send` | ✅ 2026-09-21 |
| Resend → **API Keys** → Create API key | Name `sellery-app` · Permission **Sending access**(Full access 불필요) · Domain **`sellery.life`** 로 제한 → 생성 직후 한 번만 보이는 값을 Vercel `sellery-shop` · `sellery-brand`(필수) · `sellery-admin`(선택) 의 `RESEND_API_KEY`(Sensitive · **Production 만**) 에 넣는다(§1.2 · 저장 실패 시 §8.3). §5.5 의 SMTP 비밀번호로 쓴 키와 같은 키를 써도 되지만, 분리하면 회전할 때 인증 메일이 끊기지 않는다 | ☐ |
| Vercel Preview | `RESEND_API_KEY` 를 **비워 둔다** — 테스트 결제·시드 주문의 메일이 실제 주소(브랜드 `brands.email` · 개발자 계정)로 나가지 않게. 비어 있으면 서버 로그에 `[mail] RESEND_API_KEY 가 없어 거래 메일을 보내지 않습니다` 1회 | ☐ |
| Resend → **Emails** (로그) | 발송 결과 확인 — tag `event`(`order_paid` · `order_paid_brand` · `order_shipped` · `order_refunded` · `cs_replied` · `cs_opened` · `cs_followup`) 로 필터. bounce/complaint 는 Resend 대시보드에서만 보인다(웹훅 미연동) | — |
| 시드 `brands.email` | `*.example` 이라 Resend 가 반송한다 — 실판매 전 실제 담당자 주소로(launch-checklist §2). 비회원·카카오 고객은 이메일이 없을 수 있어 **조용히 건너뛴다**(메일은 보조 수단 — 주문 조회 화면이 정본) | ☐ |

- 로컬 확인: `.env.local` 에 `RESEND_API_KEY` 를 두지 않으면 비활성 경로. 실제 요청을 보려면 가짜 키 + `RESEND_API_URL=http://127.0.0.1:<port>` 로 목 서버(요청을 받아 200 `{"id":"…"}` 을 돌려주는 node 스크립트)를 가리킨다 — 이벤트당 정확히 1 요청 · 받는 사람 · 제목 · `idempotency-key` 헤더를 확인.
- 실패 정책: 메일은 **주문·환불·발송·문의 흐름을 절대 막지 않는다**(throw 없음 · `console.error` 만). 재발송 큐는 없다 — Resend 4xx/5xx 면 그 통은 유실되고 다음 같은 이벤트 훅(웹훅 재시도 등)이 다시 시도한다. 고객은 언제나 `/account/orders` · `/orders/lookup` 에서 같은 정보를 본다.
- 개인정보: 브랜드 메일에는 주문자 이름만(배송지·연락처·이메일 없음 — 콘솔에서), 고객 메일에는 본인 배송지. Resend 는 이메일 주소·주문 내용을 처리하므로 개인정보처리방침 처리위탁 표에 **Resend 추가 필요**(launch-checklist §4 (a) 이미 후보) — 법률 검토.

### 5.8 택배 자동 추적 — 스마트택배(SweetTracker) API (2026-10-08 · 대표 결정 · 0049)

샘플 송장(캠페인 `SAMPLE_SHIPPED`)과 고객 주문 송장(`PAID` + `tracking_no` + `delivered_at` 없음)을 **매시 크론 `/api/cron/tracking`** 이 스마트택배 `info.sweettracker.co.kr` 에 조회해 — 샘플 배송 완료면 `app_receive_sample` 와 같은 전이를 **actor system** 으로 자동 실행(`TESTING` · `test_due` = 오늘+`platform_settings.test_days`(14) · `campaign_events sample_received{auto:true, source:'sweettracker'}`), 주문 배송 완료면 `orders.delivered_at` 을 적는다(고객 `/account/orders` · 비회원 `/orders/g/<code>` · 브랜드 `/orders` 에 '배송 완료'). 마지막 조회 스냅샷(`tracking_status` · `tracking_last` · `tracking_checked_at`)을 두 표에 남겨 화면은 API 없이 "배송 중 · 간선상차 · 서울집중 (10/8 14:00)" 을 그린다. 인플루언서의 [수령 확인] 버튼은 그대로(먼저 누르면 자동 전이는 `already`). 메일은 보내지 않는다(추후). 코드: `packages/db/src/tracking/{sweettracker,sweep}.ts`(순수 · vitest) · `server/tracking.server.ts` · `supabase/migrations/0049_delivery_tracking.sql`.

| 항목 | 설정할 값 | 현재값(기록) |
|---|---|---|
| API 계약 | **전부 `POST` + `Content-Type: application/json`** — `POST /api/v1/trackingInfo {t_key, t_code, t_invoice}` · `POST /api/v1/companylist {t_key}` · `POST /api/v1/key/usage {t_key}`. GET 은 2026-10-30 14:00 에 종료(405) · 폼 인코딩은 companylist/key-usage 가 415(실키로 확인 2026-10-08) — 코드는 GET·폼을 쓰지 않는다 | ✅ |
| 택배사 코드(`t_code`) | `packages/db/src/tracking/sweettracker.ts` `SWEETTRACKER_CODES` — 우체국택배 `01` · CJ대한통운 `04` · 한진택배 `05` · 로젠택배 `06` · 롯데택배 `08`(companylist 로 확인 2026-10-08). 바뀌면 `partner-admin.mjs tracking-companies` 로 대조 | ✅ |
| 오류 모양 | `{"status":false,"msg":"유효하지 않은 운송장번호 이거나 택배사 코드 입니다.","code":"104"}` → `NOT_FOUND`(택배사 미등록 송장 — 발송 직후 흔함 · 6시간 뒤 재조회). 키·한도·서버 오류는 `ERROR`(다음 간격에 재시도) | ✅ |
| Vercel `sellery-shop` → `SWEETTRACKER_API_KEY` | Sensitive · **Production 만**(§1.2). 없으면 크론 200 `{skipped:'NO_KEY'}` | ☐ |
| 호출량(요금제 **월 5,000회 · 다른 서비스와 공유**) | 크론은 매시 돌지만 **간격은 DB `app_tracking_due` 가 판정** — 배송 중 소포당 3시간(하루 ≤8회) · `NOT_FOUND` 6시간 · 발송 14일 경과면 `TIMEOUT`(더 조회하지 않음 · 화면은 송장 조회 링크) · 완료되면 끝. 한 번에 최대 50건(샘플 먼저 · `?limit=`) · 스윕마다 `key/usage` 1회를 더 불러 응답 `usage{used,remaining,limit}` 에 싣고 남은 호출량 < 500 이면 경고 로그. 수치 감각: 샘플 10건 + 주문 100건이 동시에 배송 중이면 하루 ≤ 880회 — 공유 한도를 보며 `limit` 이나 간격(0049 `interval '2 hours 55 minutes'`)을 조정한다 | — |
| 첫 배포 | 적용 시점에 이미 발송 14일이 지난 미완료 주문은 첫 스윕에서 전부 `TIMEOUT` 으로 닫힌다(API 호출 없음 — 호출량 보호). 그 이후 발송분만 추적 | — |
| 확인 | `curl https://sellery.life/api/cron/tracking -H "Authorization: Bearer $CRON_SECRET"` → `{ok:true, checked, delivered, transitioned[], usage}` · Vercel 로그 `[tracking] … testing=c123` · `partner-admin.mjs tracking-usage` | ☐ |

- 운영 스크립트(§8.1): `tracking-due`(조회 대상 · 호출 없음) · `tracking-sweep [--dry-run]`(크론과 같은 한 바퀴 · dry-run 도 **API 는 호출**) · `track <택배사> <송장>`(1회 조회 · 응답 원문) · `tracking-usage` · `tracking-companies`. 스크립트는 루트 `.env.local` 의 `SWEETTRACKER_API_KEY` 를 읽는다(클라우드 키는 `--env-file=.env.cloud.local`).
- 송장을 정정하면(브랜드 [수정] · 재발송) 트리거가 스냅샷을 비워 다음 스윕에서 새 송장을 조회한다. 수동 수령 확인이 먼저면 전이 없이 스냅샷만 남는다.
- 개인정보: 요청에는 택배사 코드·송장번호만 나간다(이름·주소 없음). 응답의 `receiverName` 은 저장하지 않는다(`tracking_last` 는 시각·장소·단계만).

---

## 6. 데이터베이스

### 6.1 마이그레이션 (저장소 루트에서)

`supabase/` 는 **저장소 루트**에 있고 CLI 도 루트에서 실행한다. 클라우드 `sellery` 에 `0001~0013` 적용 완료(`0001~0008` 2026-09-15 · `0010_partner_signup` 2026-09-18 · `0011_sample_request` · `0012_partner_payments` · `0013_partner_settlement` 2026-09-21, `supabase_migrations.schema_migrations` 로 확인). 이후 변경은 이미 적용된 파일을 고치지 말고 **새 번호(`0014_…`)** 로 추가 → PR → 병합 → 로그인 · 링크된 PC 에서:

```bash
npx supabase login
npx supabase link --project-ref ocxppeuoiysnkwwujvko     # DB 비밀번호 필요 (최초 1회)
npx supabase db push --linked --dry-run
npx supabase db push --linked
npm run gen:types                                        # 루트 — packages/db/scripts/gen-types.mjs → packages/db/src/database.types.ts (UTF-8 · LF · 실패 시 파일 보존)
npm run check                                            # 타입 깨짐 확인 → 같은 PR 에 포함
```

시드 재투입은 `npx supabase db query --linked --file supabase/seed.sql`(멱등). 원격 조회는 `npx supabase db query --linked "select …"`. 절차 · 주의(`--include-seed` 가 SQL 을 실행하지 않는 문제, `service_role` grant 0007)는 `data-model.md §8 · §10`.

> **운영(`--linked`)에 `seed.sql` 을 넣지 않는다.** 2026-09-28 에 시드·테스트 데이터를 전부 지웠다(§6.5) — 다시 넣으면 고객 페이지에 데모 브랜드·상품과 가짜 누적 판매액이 되살아난다. 시드는 로컬(`npx supabase db reset` · §7.1)에서만 쓴다.

**DB 마이그레이션은 앱 배포보다 먼저**: 새 컬럼·함수를 쓰는 앱을 먼저 올리면 그 사이 요청이 실패한다. 반대로 컬럼을 지우는 마이그레이션은 앱이 더 이상 쓰지 않는 것을 배포한 **다음** 에. DB 마이그레이션은 되돌리지 않고 앞으로만 고친다.

### 6.2 적용 후 스모크

`data-model.md §8.4`(anon 가시성) · `§10.4`(0008 함수 · grant) 의 쿼리를 `npx supabase db query --linked` 로 문장별 실행. 요지: anon 은 `campaign_card('c1')` 을 읽고 `checkout_sessions` · `app_*` 함수는 permission denied, service_role 은 전부 가능.

### 6.3 크론 · 수동 운영 잡

**Vercel Cron(2026-09-22 · 브랜드 콘솔 4단계 PR-A)** — `apps/shop/vercel.json` `crons`: `/api/cron/campaign-tick` 매시 5분(UTC · 0018 `app_campaign_tick` — KST 자정 직후 첫 실행에서 SCHEDULE_CONFIRMED→LIVE · LIVE→CLEARING) · `/api/cron/reconcile` 10분마다. Production 배포에만 등록되고 Vercel 이 GET + `Authorization: Bearer $CRON_SECRET` 으로 부른다(§8.2). 세션 만료 · PII 파기 · 운영 큐는 §8.2 표대로 손으로.

### 6.4 주민등록번호 암호화 키 `RRN_ENC_KEY` (0013 · 인플루언서 콘솔 5단계)

인플루언서 개인(`settle_type='personal'`)의 3.3% 원천징수 지급명세서에 필요한 주민등록번호는 `sellers.rrn_enc` 에 `pgcrypto` `pgp_sym_encrypt` 로만 저장된다(`inf-console-plan.md §5.9`). **키는 DB 에 없고** 서버 env `RRN_ENC_KEY` 가 RPC 인자(`app_set_seller_rrn(p_key)` · `app_seller_rrn_decrypt(p_key)`)로 흐른다 — 마이그레이션·시드·코드 어디에도 값이 없다.

1. **생성**: `openssl rand -base64 48` (아무 긴 문자열이면 된다 — 32바이트 이상 권장). Production 과 Preview 는 **다른 값**.
2. **등록**: Vercel `sellery-influencer` → Environment Variables → `RRN_ENC_KEY`(Sensitive · Production / Preview 각각) → Redeploy(§8.3). 로컬은 루트 `.env.local`.
3. **백업**: 키를 잃으면 저장된 번호는 복구할 수 없다(운영자 비밀 금고에 별도 보관 — 대시보드만 믿지 않는다). 콘솔은 `has_rrn`/마스크만 보므로 키 없이도 화면은 뜬다.
4. **키 없음 판정**: `app_set_seller_rrn(…, p_key => '')` → `{ok:false, code:'RRN_KEY_MISSING'}`(스모크에서 확인). 앱은 `configureDb({ rrnEncKey })` 가 비면 DB 를 부르지 않고 같은 코드를 돌려준다.
5. **열람(복호)**: 콘솔 함수가 아니다 — 지급명세서 제출 시 운영 스크립트가 `app_seller_rrn_decrypt(seller_id, key, actor, purpose)` 를 호출하고, 호출마다 `sensitive_access_log`(field='rrn' · actor · purpose · at) 1행이 남는다(키 불일치도 로그). `npx supabase db query --linked "select * from sensitive_access_log order by at desc limit 20"` 로 감사.
6. **회전**: 새 키를 발급한 뒤 행마다 `app_seller_rrn_decrypt(옛 키)` → `app_set_seller_rrn(새 키, p_skip_checksum => true)` 를 한 트랜잭션으로 돌리는 스크립트(미작성 — 필요할 때 `packages/db/scripts/`)를 실행하고 env 를 바꾼다. 그 사이의 저장은 새 키로만 되므로 회전은 점검 시간에.
7. 계좌번호(`bank_info`)는 §5.9 의 의도적 결정대로 평문 jsonb(service role 전용 · 콘솔 마스킹)이다 — 정산 지급 수단 확정 때 같은 키로 옮길지 결정.

**2026-10-06 재발급 기록.** 두 앱의 Production 키가 **같은 값인지 확인할 방법이 없어**(Vercel `Secret` 은 생성 후
값을 돌려주지 않는다 — 대시보드·CLI·API 모두) 새 키를 만들어 양쪽에 같은 값으로 넣었다. 저장된 번호가 0건이던
시점이라 교체 비용이 0이었다(프로덕션 인플루언서 0명). 현재 상태:

| 프로젝트 | Production | Preview |
|---|---|---|
| `sellery-influencer` | 2026-10-06 재발급 | 2026-09-21(미대조) |
| `sellery-admin` | 2026-10-06 **같은 값** | 2026-09-22(미대조) |

- 관리자의 `Production, Preview` 한 행에서 `vercel env rm RRN_ENC_KEY production` 은 **Preview 를 남기고
  Production 만 떼어낸다**(실측). 행 전체가 지워지지 않는다.
- **Preview 는 양쪽을 대조하지 않았다** — Preview 에서 주민번호 왕복을 테스트할 때 같은 방식으로 맞춘다.
- **키 일치는 아직 증명되지 않았다.** 증명에는 프로덕션 인플루언서 계정 1개 + `settlements` 행 1개가 필요하다
  (인플루언서 `/settle` 이 암호화 → 관리자 `rrn.csv` 가 복호). 첫 개인 인플루언서가 등록할 때 드러나고,
  불일치면 CSV 행에 `RRN_DECRYPT_FAILED` 가 뜬다 — 그 1명에게 재입력을 요청하면 된다.
- 로컬 왕복은 검증했다(0013): 가짜 번호 `9001011000000` + `p_skip_checksum => true` 로 저장 →
  같은 키 복호 `ok:true` · 다른 키 `RRN_DECRYPT_FAILED` · `sensitive_access_log` 에 성공·실패 모두 1행.
  **실제 주민등록번호를 테스트에 쓰지 않는다.**

### 6.5 운영 DB 시드·테스트 데이터 전체 삭제 (2026-09-28 실행)

**클라우드 `sellery` 의 업무 데이터를 전부 비웠다.** 오픈 전 정리 — 데모 시드(브랜드 2 · 상품 10 · 캠페인 17 · 주문 1,052)가 고객 페이지에 그대로 노출되고 있었고(`누적 판매액 ₩4.7억` — 전액 `brands.gmv_base` 시드값), 시드 인플루언서 8명이 `/influencers` 에 떠 있었다. 운영팀 확인으로 **실가입자 없음**(`weglow.biz` 셀러 2개도 내부 계정)이라 이관 없이 삭제했다.

**새 Supabase 프로젝트를 만들지 않았다** — 프로젝트를 바꾸면 4개 Vercel 프로젝트의 `PUBLIC_SUPABASE_*` · `SUPABASE_SERVICE_ROLE_KEY` 와 토스 웹훅 · 카카오 리다이렉트를 전부 다시 맞춰야 한다. 스키마는 그대로 두고 행만 지우는 쪽이 짧고 되돌리기도 쉽다.

지운 것 — 자식 → 부모 순서(FK `on delete restrict` 회피). 이 순서가 그대로 재사용 가능한 절차다:

```
payouts · settlements · cs_messages · cs_conversations · payment_events · orders ·
checkout_sessions · partner_payments · celery_purchases · celery_ledger · referral_earnings ·
data_views · product_views · seller_external_sales · sensitive_access_log · campaign_events ·
exclusive_requests · campaigns · products · seller_channels · sellers · brands · customers
```

남긴 것:

| 대상 | 이유 |
|---|---|
| `categories`(7) · `platform_settings`(26) · `grade_tiers`(7) · `brand_grade_tiers`(7) | 설정·기준값이다. 지우면 `clear_days` · `default_stock_on_approve` · 등급 구간이 사라진다 |
| `official@weglow.biz` (`profiles.role='admin'`) | **유일한 관리자.** 이것까지 지우면 `/admin` 에 들어갈 수 없다(§5.6 으로 재생성해야 함) |
| 마이그레이션 `0001~0022` | 스키마는 건드리지 않았다 — `db push` 다시 할 필요 없다 |

지운 계정 10개: `dev-*.sellery.test`(5) · `shingoonk@weglow.biz` · `junho763@weglow.biz` · `orangebear851011@gmail.com` · `chrisneeds@daum.net` · `junho763@naver.com`.

**백업** — 저장소 **밖**(`../sellery-backup/`, git 추적 안 됨):

```
full-dump-2026-09-28.json    1.2MB  28개 테이블 전체 + auth 계정 11개(메타데이터)
seed-orders-2026-09-28.json  0.9MB  시드 주문 1,052건
```

복원 시 주의 — `orders.amount` 는 `generated always as (qty * unit_price)` 라 **insert 에서 빼야 한다**(넣으면 거부). `orders` 를 지우면 `cs_conversations.order_id` 가 `on delete set null` 로 끊기므로 복원 후 `order_code` 로 다시 이어야 한다.

**미처리로 남은 것 — `o2005`**: 환불되지 않은 실제 카드 결제(₩31,900 · 2026-09-15 · `payment_key` `tNHN_2026091519023309KI2` · 배송지 있음 · 운송장 없음). DB 행은 지워졌고 **토스에는 거래가 그대로 있다** — 환불은 토스 콘솔에서 직접 해야 한다. 근거는 위 백업 파일과 토스 대시보드.

정리 직후 상태 확인:

```
public_stats            gmv 0 · brands 0 · sellers 0
app_admin_payments_health  settlements · payment_events 전부 0
sellery.life / · /influencers · /admin/login   200 (빈 상태 렌더 정상 — "진행 중인 판매가 없습니다")
```

> `official@weglow.biz` 는 §5.6 에서 약한 비밀번호로 만들어졌고 이제 **유일한 계정**이다 — 교체 필요.

---

## 7. 로컬 개발

```bash
npm install                  # 처음 한 번 (Node 22+)
cp .env.example .env.local   # 이름 표 — 값은 비워도 4 앱이 뜬다 (hooks.server.ts 가 Supabase 없이 통과)
npm run check                # 앱 4개 svelte-check + packages/{db,payments} tsc (CI 와 동일)
npm test                     # vitest — 순수 규칙
node scripts/check-boundaries.mjs
npm run build                # 앱 4개 vite build → apps/*/.vercel/output (adapter-vercel · CI 와 동일)
```

| 앱 | 명령 | 주소 | 비고 |
|---|---|---|---|
| 고객(shop) | `npm run dev:shop` | http://localhost:5176/ | base `''`(도메인 루트) · `/robots.txt` · `/api/health` |
| 인플루언서 | `npm run dev:influencer` | http://localhost:5173/influencer | 콘솔(`/influencer/login` …) + dev 에서는 `(demo)` 그룹도 · `/influencer/robots.txt` |
| 브랜드 | `npm run dev:brand` | http://localhost:5174/brand | 데모(데모 띠) · `/brand/robots.txt` |
| 관리자 | `npm run dev:admin` | http://localhost:5175/admin | 데모(데모 띠) · `/admin/robots.txt` · [데이터 초기화] |

포트는 `apps/*/vite.config.ts` 의 `strictPort`. 개발 서버는 포트가 달라 localStorage 가 앱별로 분리되고, 다른 앱 링크(`/influencer/…`)는 shop dev 서버에 없으니 위 포트로 직접 연다. 공용 이미지·파비콘(`/assets/*` `/favicon.svg` `/email/*`)은 `apps/shop/static/` 한 곳 — `scripts/vite-root-assets.mjs` 가 4 앱 dev 서버에서 서빙.

**`.env.local`(루트 하나 · gitignored)** — 4 앱이 `kit.env.dir: '../..'` 로 읽는다. `vercel env pull` 은 앱 폴더가 아니라 루트로(`vercel env pull ../../.env.local`; `apps/<앱>/.env.local` 은 읽히지 않는다).

| 이름 | 로컬 | 비고 |
|---|---|---|
| `PUBLIC_SUPABASE_URL` · `PUBLIC_SUPABASE_ANON_KEY` | 비워도 됨(이름은 필수) | 비면 데모 앱은 Supabase 없이 뜨고, shop 은 빈 목록 · 콘솔은 로그인 불가 |
| `PUBLIC_SITE_URL` | 비우면 `http://localhost:5176` | |
| `PUBLIC_TOSS_CLIENT_KEY` | `test_gck_…`(이름 필수) | |
| `PUBLIC_TOSS_WIDGET_VARIANT` · `PUBLIC_DEV_LOGIN` | 선택 | `PUBLIC_DEV_LOGIN=1` 이면 `/login` 에 개발용 이메일 폼(dev 만) — 계정은 §8.1 `dev-user.mjs` |
| `SUPABASE_SERVICE_ROLE_KEY` · `TOSS_SECRET_KEY` · `CRON_SECRET` · `SLACK_WEBHOOK_URL` | 결제·가입을 눌러볼 때만 | 런타임 비밀 — check·build 에 불필요 |

카카오 로그인은 Supabase Redirect URLs 에 `http://localhost:5176/**` 가 있어야 한다(§5.1). 결제는 테스트 키로 실제 토스 결제창이 뜬다(테스트 카드). 웹훅을 로컬에서 받으려면 터널(`npx cloudflared tunnel --url http://localhost:5176`) — `app-plan.md §11.4`. 시드 기준 오늘(KST) LIVE 캠페인이 있어야 결제까지 눌러볼 수 있다(`supabase/seed.sql` 상대 날짜 절). 콘솔 계정은 시드 8명이 실제 메일을 못 받으므로 로컬·Preview 는 `dev-seller.mjs`(§8.1).

### 7.1 로컬 Supabase (권장 · 2026-09-22 부터)

`.env.local` 에 **클라우드(운영) 키를 넣고 개발하면 로컬에서 누른 가입·정지·정산이 운영 DB 에 남고 실제 메일이 발송된다.** 관리자 콘솔이 인플루언서 정지·채널 인증 승인을 다루기 시작했으므로 **로컬 개발은 로컬 Supabase 를 쓴다.** 스테이징 프로젝트는 없다.

```bash
npx supabase start          # Docker 필요 · API :54321 · Studio :54323 · 메일함(Mailpit) :54324
                            #   출력된 API URL · anon key · service_role key 를 루트 .env.local 에
npx supabase db reset       # migrations 0001~ + seed.sql 적용 (sellers 8 · brands 2 · products 10 · campaigns 15)
```

로컬 키는 모든 Supabase 로컬 프로젝트가 공유하는 공개 데모 키다(`iss: supabase-demo`) — 비밀이 아니므로 `.env.example` 에 주석으로 적어 둔다. **인증 메일은 외부로 나가지 않고 Mailpit 에 잡힌다** — 가입·비밀번호 재설정 흐름을 실제 메일 없이 끝까지 눌러볼 수 있다(Custom SMTP 는 클라우드 전용 설정, §5.5).

테스트 계정은 §8.1 의 `dev-{admin,seller,brand,user}.mjs`(모두 production 거부). `db reset` 으로 계정이 사라지면 같은 한 줄로 복구된다.

**새 마이그레이션을 만들 때 — 번호는 `git fetch` 뒤 `origin/main` 기준으로 고른다.**

```bash
git fetch origin && git ls-tree --name-only origin/main supabase/migrations/ | tail -3
npm run check:migrations     # 같은 번호가 둘 이상이면 실패 (CI 도 같은 검사를 돌린다)
```

번호가 같아도 **파일명이 다르면 git 이 충돌로 알려주지 않는다.** 두 사람이 각자 같은 번호를 쓰면
양쪽 브랜치가 조용히 병합되고, 병합 뒤 `db push` 에서 터진다 —
`duplicate key value violates unique constraint "schema_migrations_pkey"`.
그때는 **SQL 이 이미 실행된 뒤** 버전 기록만 실패하므로 클라우드 상태와 기록이 어긋난다
(다시 올리려면 번호를 옮긴다 — 전부 `create or replace` 면 재실행은 안전하다).
실제로 두 번 났다: **0043**(팀원 `purge_demo_data` × `campaign_alerts` → 0044) ·
**0047**(팀원 `no_monthly_sample_quota` × `settle_cancel` → 0048). 그래서
`scripts/check-migrations.mjs` 를 CI 에 넣었다.

**새 마이그레이션이 들어오면(`git pull` 로 `supabase/migrations/` 가 늘면) 로컬을 다시 맞춘다.**

```bash
npx supabase db reset                                   # 새 번호까지 적용 + seed.sql
node --env-file=.env.local packages/db/scripts/dev-admin.mjs --email admin@local.test --password localdev1234
                                                        # reset 으로 지워진 계정 복구 (필요하면 dev-seller/brand/user 도)
```

로컬이 뒤처지면 **새 함수가 없어서 화면이 조용히 실패한다** — 예: 0020 이 없던 로컬에서 정산 화면 전체가 오류였고,
반대로 0022 를 클라우드에 `db push` 하지 않아 운영 매출·순수익이 "손익을 불러오지 못했습니다" 로 떴다(2026-09-28).
**마이그레이션이 든 PR 은 병합 뒤 `npx supabase db push --linked` 를 잊지 않는다**(§6.1 · `--dry-run` 으로 올라갈 파일을 먼저 확인).

**함정 세 가지.**

1. **`.env.local` 을 바꾸면 dev 서버를 재시작한다.** `PUBLIC_*` 는 `$env/static/public` — 기동 시점에 번들에 인라인되므로 HMR 로 반영되지 않는다. 브라우저 탭도 하드 리로드(`Cmd+Shift+R`)가 필요하다. 로컬로 바꿨는데 로그인이 실패하면 거의 이것이다(요청이 옛 번들의 클라우드 주소로 간다 — Network 탭의 `token?grant_type=password` Request URL 로 확인).
2. **쉘 `export` 를 쓰지 않는다.** Node 의 `--env-file` 은 **이미 설정된 변수를 덮어쓰지 않고**, Vite 의 `loadEnv` 도 `PUBLIC_` 접두가 붙은 `process.env` 를 파일보다 우선한다. 클라우드 값이 export 된 상태에서 `--env-file=.env.local` 로 스크립트를 돌리면 로컬인 줄 알고 **운영 DB 를 건드린다.** 값은 파일로만 준다(`printenv | grep SUPABASE` 로 확인).
3. **운영 계정을 로컬에 만들지 않는다.** 로컬은 `*.test` · `*.local` 주소로 통일(`admin@local.test`). 실수로 운영 DB 를 보고 있을 때 로컬 비밀번호로는 로그인이 안 되므로 그 자체가 안전장치다.

클라우드에 붙어야 할 때는 `.env.cloud` 를 따로 두고 파일을 교체한다(`vercel env pull .env.cloud`). Vite 는 `.env.[mode]` 만 읽으므로 파일만 두면 dev 에서는 무시되고, 필요하면 `npm run dev:admin -- --mode cloud`. 운영 DB 를 상대로 스크립트를 돌릴 때는 §5.6 절차를 따른다.


> **Windows**: `npm run build` 는 adapter-vercel 이 `.vercel/output` 안에 심링크를 만들어 `EPERM` 으로 실패할 수 있다 — 설정 → 개발자 모드(개발자용 → "개발자 모드") 를 켜거나 관리자 터미널, 또는 WSL 에서 빌드. CI(ubuntu) · Vercel 은 영향 없고 `npm run check` · `npm test` · `npm run dev:*` 는 Windows 에서 그대로 된다. 줄바꿈은 `.gitattributes` 가 LF 로 강제.

---

## 8. 운영 스크립트 · 수동 잡 · Vercel 주의

### 8.1 스크립트

전부 **저장소 루트**에서 실행하고 루트 `.env.local`(`PUBLIC_SUPABASE_URL` · `SUPABASE_SERVICE_ROLE_KEY` · 스크립트에 따라 `PUBLIC_SITE_URL`)을 읽는다. 값은 출력하지 않는다. 파일 머리 주석이 사용법의 정본([`packages/db/README.md`](../packages/db/README.md)).

| 스크립트 | 용도 | 예 |
|---|---|---|
| `packages/db/scripts/partner-admin.mjs` | 인플루언서 운영(관리자 화면 없음) — `list [--inactive]` · `suspend <seller> ["사유"]` · `reactivate` · `link <seller> <user_id>` · `invite <email> --link <seller>`(초대 메일 → `${PUBLIC_SITE_URL}/influencer/auth/confirm?next=/influencer/password/new`) · `channels [--pending]` · `verify-channel <ch>` · `unverify-channel` · **4단계** `payments [--pending] [--seller s7]`(결제 표 · 운영 큐) · `refund-sample <payment id | slrp_ orderId> ["사유"]`(브랜드 발송 전 취소 — 토스 전액 취소 → `app_partner_payment_refund`: 🥬 복구 · 캠페인 DECLINED · 주문 CANCELED, 두 번 실행해도 원장 1행 · `TOSS_SECRET_KEY` 필요). production 허용 | `node packages/db/scripts/partner-admin.mjs payments --pending` |
| `packages/db/scripts/dev-seller.mjs` | 개발용 인플루언서 계정(확인 완료) + 시드 `sellers` 행 연결. **production 거부** | `node packages/db/scripts/dev-seller.mjs --email dev-seller@sellery.test --seller s1` |
| `packages/db/scripts/partner-admin.mjs` (브랜드) | 브랜드 운영(브랜드 콘솔 1단계 · 0014) — `brands [--inactive]` · `suspend-brand <b> ["사유"]`(listed 상품은 자동으로 내리지 않고 경고) · `reactivate-brand <b>` · `link-brand <b> <user_id>` · `invite-brand <email> --link <b>`(초대 메일 → `${PUBLIC_SITE_URL}/brand/auth/confirm?next=/brand/password/new`). 시드 b1·b2 는 `*.example` 이라 실제 담당자 메일로. 2단계 `products` · `review-product` · 3단계 `campaign <c>` · **4단계(0018)** `tick`(스케줄러 전체 · 크론 대신 수동) · `tick-campaign <c>` · `orders --campaign <c>\|--brand <b> [--unshipped]` · `cs [--open] [--brand <b>]` | `node packages/db/scripts/partner-admin.mjs brands` |
| `packages/db/scripts/partner-admin.mjs` (정산 · 돈) | 관리자 콘솔 PR-A(0020 · docs/admin-console-plan.md) — 화면(PR-B) 전까지: `settle-preview <c>`(calc 전 라인 · 보류 예고 · 실행 가능) · `settle-run <c> [--force]`(CLEARING · D+21 도래분 · 한 트랜잭션 · SETTLED 면 already) · `settle-due`(도래분 일괄) · `settlements [--status]`(대기 큐 + 스냅샷 + 카운트) · `payouts [--status]` · `payouts-export --purpose "…" [--out f.csv]`(계좌 **원문** CSV · 건마다 `sensitive_access_log` · actor = `ADMIN_ACTOR` env) · `payout-paid <id> ["메모"]` · `payout-hold <id> ["사유"]` · `payout-release <id>`(완비 재검사) · `payments-health` · `admin-orders [--filter] [--q]`. production 허용 | `node packages/db/scripts/partner-admin.mjs settle-preview c5` |
| `packages/db/scripts/partner-admin.mjs` (토스 지급대행) | 0040 · §5.3.1 — `payout-mode [manual\|toss]`(보기/전환 · 전환 시 전체 지급 재검사) · **`payout-cap [<원>]`**(하루 KST 지급 요청 상한 `platform_settings.payout_daily_cap` · 기본 5,000,000 · 0043 공유 잔액 가드) · `toss-balance`(잔액 + 셀러리 지급 대기 · 오늘 요청/상한 한 줄) · `toss-queue`(요청 가능/사유) · `toss-seller-sync <s\|b> [--brand]`(정산 정보 → 토스 셀러 등록/수정 · JWE · `sensitive_access_log`) · `toss-seller-delete` · `toss-payout-request [--all\|--id <payout id>] [--express\|--date YYYY-MM-DD]`(**보내기 전 가드** — 토스 잔액 · 셀러리 지급 대기 합계 · 오늘 요청+이번 ≤ 상한, 걸리면 한 건도 안 보내고 `payout_events` `request.refused` · 100건씩 · Idempotency-Key) · `toss-payout-refresh <payout id>` · `toss-payout-cancel <payout id>`(REQUESTED 만). `TOSS_PAYOUT_SECRET_KEY` · `TOSS_PAYOUT_SECURITY_KEY` 필요. production 허용 | `node packages/db/scripts/partner-admin.mjs toss-queue` |
| `packages/db/scripts/partner-admin.mjs` (택배 추적) | 0049 · §5.8 — `tracking-due [--limit N]`(조회 대상 · 14일 경과분 TIMEOUT 처리 · API 호출 없음) · `tracking-sweep [--dry-run] [--limit N]`(크론 `/api/cron/tracking` 과 같은 한 바퀴 — 조회 → 스냅샷 → 샘플 TESTING 전이 · 주문 `delivered_at` · dry-run 은 기록 없이 결과만 · **API 는 호출**) · `track <택배사> <송장>`(1회 조회 · DB 기록 없음) · `tracking-usage`(이번 달 호출량) · `tracking-companies`(코드 표 대조). `SWEETTRACKER_API_KEY` 필요(`tracking-due` 제외). production 허용 | `node --env-file=.env.cloud.local packages/db/scripts/partner-admin.mjs tracking-sweep --dry-run` |
| `packages/db/scripts/purge-seed.mjs` | **시드·데모·개발 데이터 일괄 삭제**(0043 `admin_purge_demo_data` · launch-checklist §2 · §10 D-1). 기본 **dry-run**(표별 삭제/잔존 · auth 계정 마스킹 · 스토리지 객체 · 시퀀스 계획) · `--confirm PURGE` 만 실행 — DB 한 트랜잭션(RPC · 자식→부모 순서) → `auth.admin.deleteUser` → `partner-docs` · `public-assets` 객체(best-effort) → 표별 잔존 후검사. 항상 남김: `platform_settings`(값 불변) · `grade_tiers` · `brand_grade_tiers` · `categories` · 관리자(`*@sellery.demo` · `*@sellery.test` 는 삭제). 옵션 `--keep-email a@b,c@d` · `--keep-owner`(`scripts/lib/purge-plan.mjs` `OWNER_EMAILS`) · `--keep s104,b101,c107`(코드) · `--reset-seq`(빈 표의 코드 시퀀스만) · `--skip-storage` · `--json`. production 허용(목적) — 로컬이 아니면 10초 카운트다운. 되돌릴 수 없다 | `node --env-file=.env.cloud.local packages/db/scripts/purge-seed.mjs` → `… --confirm PURGE --reset-seq` |
| `packages/db/scripts/toss-live-switch.mjs` | **토스 라이브 키 전환**(launch-checklist §1 · §10 D-day). 루트 `.env.cloud.local` 의 `TOSS_LIVE_WIDGET_CLIENT_KEY`(`live_gck_` → `PUBLIC_TOSS_CLIENT_KEY` shop·influencer) · `TOSS_LIVE_WIDGET_SECRET_KEY`(`live_gsk_` → `TOSS_SECRET_KEY` 4개) · `TOSS_LIVE_PAYOUT_SECRET_KEY`(`live_sk_` → `TOSS_PAYOUT_SECRET_KEY` 4개) · `TOSS_LIVE_PAYOUT_SECURITY_KEY`(64자 hex → `TOSS_PAYOUT_SECURITY_KEY` 4개)를 Vercel **Production 만** 업서트(Vercel API · 토큰은 `vercel login` 의 `%APPDATA%/com.vercel.cli/Data/auth.json` · 팀은 `config.json` `currentTeam`). 기본 dry-run(계획 + 현재값 접두) · `--apply` · `--rollback [--apply]`(테스트 짝 `PUBLIC_TOSS_CLIENT_KEY` · `TOSS_SECRET_KEY` · `TOSS_PEER_SECRET_KEY` · `TOSS_PEER_PAYOUT_SECURITY_KEY`) · `--status`. 값은 출력하지 않고 접두/길이만 · 네 값이 전부 기대 형식이어야 적는다. **적용 뒤 shop·influencer 재배포(§8.3)**. 계획은 `scripts/lib/toss-live-switch-plan.mjs`(vitest) | `node packages/db/scripts/toss-live-switch.mjs` → `… --apply` |
| `packages/db/scripts/dev-brand.mjs` | 개발용 브랜드 계정(확인 완료) + 시드 `brands` 행 연결(`create_brand_from_signup(p_link_id)`). **production 거부**. 표준 테스트 계정 `dev-brand@sellery.test ← b1 바인허브` | `node packages/db/scripts/dev-brand.mjs --email dev-brand@sellery.test --brand b1` |
| `packages/db/scripts/dev-admin.mjs` | 개발용 관리자 계정(확인 완료) + `profiles.role='admin'` 승격. `--pending-channel` 로 채널 인증 대기 1건 생성(시드에는 큐가 없다). **production 거부** · 로컬 Supabase 가 아니면 경고 후 3초 대기. 표준 로컬 계정 `admin@local.test` | `node --env-file=.env.local packages/db/scripts/dev-admin.mjs --email admin@local.test --pending-channel` |
| `packages/db/scripts/dev-user.mjs` | 개발용 고객 이메일/비밀번호 계정(`PUBLIC_DEV_LOGIN=1` 폼용) | `node --env-file=.env.local packages/db/scripts/dev-user.mjs <email> <password>` |
| `packages/db/scripts/gen-types.mjs` | Supabase 타입 → `packages/db/src/database.types.ts`(UTF-8 · LF). `supabase link` 전제(§6.1) | `npm run gen:types` |

### 8.2 크론 · 수동 잡

**Vercel Cron(`apps/shop/vercel.json` `crons` · Production 만)** — 스케줄은 UTC. Vercel 이 각 `path` 를 GET 으로 호출하고, 프로젝트 env 에 **`CRON_SECRET`** 이 있으면 `Authorization: Bearer <CRON_SECRET>` 을 자동으로 붙인다 — 라우트(`$lib/server/cron` rejectCron)가 이 헤더(또는 `x-cron-secret`)를 상수 시간 비교로 검사하고, env 가 없으면 503(실행 안 함). Hobby 플랜은 크론이 하루 1회로 제한되므로 팀 `weglow-team` 이 Pro 인지 확인(대시보드 → sellery-shop → Settings → Cron Jobs 에 두 잡이 보이고 마지막 실행 로그가 200 이면 정상).

| 크론 | 경로 · 스케줄 | 하는 일 |
|---|---|---|
| 캠페인 스케줄러 | `/api/cron/campaign-tick` · `5 * * * *`(매시 5분 UTC = KST 매시 5분) | 0018 `app_campaign_tick()` — SCHEDULE_CONFIRMED · `start_date ≤ 오늘(KST)` → LIVE(`went_live`) · LIVE · `end_date < 오늘` → CLEARING(`ended{due_on}`). 멱등. 정산(→ SETTLED)은 관리자. 수동: `curl https://sellery.life/api/cron/campaign-tick -H "Authorization: Bearer $CRON_SECRET"` 또는 `partner-admin.mjs tick` |
| reconcile | `/api/cron/reconcile` · `*/10 * * * *` | 아래 표의 reconcile 행과 동일(고객 세션 + 파트너 샘플 결제) |
| 택배 자동 추적 | `/api/cron/tracking` · `20 * * * *`(매시 20분) | 0049 `app_tracking_due` → 스마트택배 조회 → `app_tracking_record` — 샘플 배송 완료 → `TESTING`(actor system) · 주문 → `delivered_at` · 스냅샷. 소포당 간격은 DB 가 판정(배송 중 3시간 · NOT_FOUND 6시간 · 14일 TIMEOUT). `SWEETTRACKER_API_KEY` 없으면 `{skipped:'NO_KEY'}`. 응답 `usage` 로 월 호출량 확인(§5.8). 수동: `curl … /api/cron/tracking?limit=10 -H "Authorization: Bearer $CRON_SECRET"` 또는 `partner-admin.mjs tracking-sweep` |

수동 잡:

| 잡 | 방법 | 주기 |
|---|---|---|
| reconcile — CONFIRMING 고착 · `FAILED(CANCEL_PENDING)` 종결(`app-plan.md §7.5`) + **파트너 샘플 결제**(0012 `app_partner_payments_expire` · `app_partner_payments_stale` → 재조회 종결 · 응답 `partner:{expired,checked,results}`) | `curl -X POST https://sellery.life/api/cron/reconcile -H "Authorization: Bearer $CRON_SECRET"` | 크론 10분 — 수동은 결제 테스트 직후 확인용 |
| 세션 만료 — PENDING · payment_key 없는 CONFIRMING → EXPIRED | `npx supabase db query --linked "select expire_checkout_sessions()"` | 하루 1회 |
| PII 파기 — FAILED/EXPIRED 30일 경과 세션의 실명 · 연락처 · 배송지 + **주문 없는 비회원 `customers` 행 삭제**(0021 · 반환값은 두 작업 행 수 합) | `npx supabase db query --linked "select purge_checkout_pii()"` | 주 1회 |
| 운영 큐 확인(부분취소 · 정산 완료 뒤 취소 등) | `select id, source, result, received_at from payment_events where handled = false order by received_at desc` | 매일 |
| 채널 인증 대기 | `partner-admin.mjs channels --pending` → bio / `@makeyour.recipe` DM 에서 코드 확인 → `verify-channel` | 매일 |
| 거래 메일 발송 확인 | Resend 대시보드 → Emails — bounce · 4xx(도메인 미인증 `403` · 키 만료 `401`) · Vercel 로그의 `[mail] resend responded …`. 재발송 큐는 없다(§5.7) — 유실분은 고객이 주문 조회 화면에서 보고, 필요하면 브랜드가 문의로 안내 | 매일(첫 주) → 주 1회 |

### 8.3 Vercel 환경변수 · 재배포 주의 (2026-09-21 실측)

- **대시보드에서 SvelteKit 프로젝트의 환경변수 저장이 "Failed to verify the project's public environment variable prefix" 로 실패**할 때가 있다 → REST API(`POST /v10/projects/<project>/env?upsert=true&teamId=<team>` · 비밀은 `type: "sensitive"`) 또는 Vercel CLI(`vercel env add`)로 넣는다. 값은 셸 히스토리·문서에 남기지 않는다.
- **환경변수만 바꾼 뒤 `vercel redeploy`(또는 대시보드 Redeploy)가 CANCELED** 된다 — Ignored Build Step 의 `git diff`(`VERCEL_GIT_PREVIOUS_SHA`) 가 비어 "변경 없음" 으로 스킵하기 때문. `PUBLIC_*` 는 빌드 시 인라인이라 재빌드가 필요하므로: `PATCH /v9/projects/<project>` 로 `commandForIgnoringBuildStep` 을 잠시 비움 → redeploy → 원래 명령(§1.1 표)으로 복구. `sellery-app` 의 `exit 0` 은 복구하지 않는다(동결).
- 환경변수는 **추가·변경 뒤 재배포해야 반영된다** — `$env/dynamic/private` 도 마찬가지(Vercel 이 배포 시점의 값을 함수에 고정한다). 2026-11-02 MYR 샵에 `TOSS_SECRET_KEY` 를 넣은 뒤 재배포 없이 결제해 `CONFIG_ERROR` 가 났고, `vercel redeploy <현재 Production URL>` 로 해결했다. 대시보드에서는 Deployments → 최신 배포 ⋯ → Redeploy.

---

## 9. CI · 브랜치 보호

- `.github/workflows/ci.yml` — job **`프로토타입 점검`**(이름이 required check 컨텍스트): `npm ci` → `npm run check` → `npm test` → `node scripts/check-boundaries.mjs` → `npm run build`(더미 `PUBLIC_*` — 비밀 없음). 앱·패키지 PR 전부.
- `.github/workflows/web-ci.yml`(Next `web/`)은 S5 PR-11 에서 삭제됐다. required check 는 `프로토타입 점검` 하나(2026-09-21 확인).
- `main` 보호: PR 필수 · 위 check · 대화 해결 · 관리자 예외 없음. squash 병합(`gh pr merge --squash --delete-branch`).
- Vercel GitHub 연동: `main` 병합 = 4 프로젝트 Production(Ignored Build Step 으로 무관한 앱은 스킵) · PR = 앱별 Preview 댓글.

---

## 10. 배포 후 확인 (매 배포 · Production)

0. `curl -s https://sellery.life/api/health` → 200 `{"ok":true,"checks":{"supabaseAdmin":"ok","toss":"ok"}}` — 로그인 없이 서버 비밀키 2개(`SUPABASE_SERVICE_ROLE_KEY` · `TOSS_SECRET_KEY`)가 맞는 값인지 확인한다(DB HEAD 조회 1회 + 토스 존재하지 않는 결제 조회 1회). 503 이면 Vercel → `sellery-shop` Logs 의 `[health]` 줄에 원인.
1. `/` 200 — 헤더 · 푸터 · 사업자 정보 · 배경 `#eef3dc`.
2. `/s/<handle>/<code>` 200 + 응답에 `set-cookie: slry_linkctx=<code>; HttpOnly; SameSite=Lax; Secure` · `/c/<code>` → 308 정식 URL · 없는 코드 → 404.
3. `/login` → 카카오 → `/auth/callback` → `next` 복귀 · 미로그인 `/checkout` → `/login?next=`.
4. (Preview · 테스트 키) 결제창 → 성공 페이지 → 내 주문 1건 → 환불 신청 → `환불 완료` · 성공 페이지 새로고침 → 주문 중복 없음.
5. 토스 콘솔 "웹훅 테스트 전송" → 200 · `payment_events` 1행. 임의 본문 `curl -X POST …/api/payments/webhook -d '{}'` → 400 · 행 없음.
6. `/robots.txt` — `/api` `/checkout` `/account` `/login` `/auth` `/influencer` `/brand` `/admin` disallow, `/s` `/c` allow · `/brand/robots.txt` · `/admin/robots.txt` `Disallow: /`.
7. 콘솔: `/influencer/login` 200(이메일 폼 · SvelteKit) · `/influencer/signup` 200 · 미로그인 `/influencer/home` → `/influencer/login?next=%2Finfluencer%2Fhome` 302 · (콘솔을 바꿨을 때) 실제 외부 이메일로 가입 → 인증 메일(발신 `no-reply@sellery.life`) → 링크를 다른 기기에서 열어도 `/influencer/home` 에 활동명·스타터·🥬 3 · `db query` 로 `sellers`·`seller_channels`·`celery_ledger signup_bonus`·`profiles.role='seller'` 확인 · 같은 링크 재클릭 → `/influencer/login?error=expired`(행 1개 유지).
8. Vercel → `sellery-shop` · `sellery-influencer` Logs 에 `permission denied for table`(0007 미적용) · env 누락 · `CONFIG_ERROR` 없음.
