# 셀러리 (Sellery)

브랜드사와 인플루언서(셀러)를 잇는 **건강·웰니스 전용** 브랜드사 협업판매 중개 플랫폼.
태그라인: **"좋은 브랜드를 만나는 공간, 셀러리"**

이 저장소는 클릭 가능한 UI/UX 프로토타입입니다. 백엔드·결제·인증은 없고, 데이터는 브라우저 localStorage에 있습니다.
브랜드 입점제안서·인플루언서 제안서(PDF, 2026.09)가 따로 있고, 거기 인쇄된 데모 주소는 옛 저장소(`junho763-dotcom/sellery-prototype`)이므로 지우지 않습니다.

## 현재 서비스 상태 (2026-09-21 · S5 완료 · 도메인 전환 완료)

- **정식 주소 https://sellery.life 는 `apps/shop`(Vercel `sellery-shop`) 이 서비스합니다** — 고객 사이트 전부(`/` `/s/*` `/c/*` `/about` `/influencers` `/login` `/auth/*` `/checkout*` `/account/*` `/orders/*`(비회원 주문 조회) `/api/*` `/terms` `/privacy` · Supabase SSR · 토스페이먼츠). 옛 Next.js 앱 `web/` 은 S5 PR-11 에서 저장소에서 삭제됐고(설계 문서의 `web/src/…` 경로는 역사 — 이식 위치는 docs/monorepo-migration.md §3~§5 표), Vercel `sellery-app` 은 2026-09-21 삭제됨(롤백은 `sellery-shop` 이전 배포 Promote — docs/deploy.md §3.6).
- `apps/shop/vercel.json` 리라이트: `/influencer/*` → `sellery-influencer`(**`apps/influencer` 인플루언서 콘솔 1~2단계** — 가입 · 이메일 인증 · 로그인 · 홈 · 내 정보 · 채널 인증 · SSR · `(demo)` 그룹은 dev/`PUBLIC_DEMO=1` 만), `/brand/*` → `sellery-brand`(**`apps/brand` 브랜드 콘솔 1~5단계** — 입점 신청(가입) · 이메일 인증 · 로그인 · 홈 · 상품 · 처리 대기 · 캠페인/스레드/초대 · 주문/발주/운송장 · 고객 문의 · 실시간 매출 · 정산 · 내 정보/등급 · SSR · `requireBrand()`; 남은 브랜드 데모(`/brand/demo` · `/brand/camps` `/dm` `/gallery` `/shop` `/c` `/s`)는 `(demo)` 그룹으로 dev/`PUBLIC_DEMO=1` 만 — Production `PUBLIC_DEMO` 정리 예정), `/admin/*` → `sellery-admin`(**`apps/admin` 관리자 콘솔 — 로그인 `requireAdmin()`(`profiles.role='admin'`) · 홈 · "정산·돈" 화면 = 실서비스(`(console)/(money)/settle` 정산 실행/상세 · `/settle/payouts` 지급·이체 파일·원천징수 자료 · `/orders` 주문/환불 · `/payments` 결제 정합성 · `/cs` 문의 열람 — 0020 · docs/admin-console-plan.md "정산·돈" PR-A/B) · 파트너 관리(인플루언서/브랜드 정지·채널 인증·상품 검수)는 Soyunnlee 진행 중(지금은 `partner-admin.mjs`) · 남은 데모(`/admin/demo` `/products` `/influencers` `/brands` `/match` `/revenue` `/c` `/s`)는 `(demo)` 그룹으로 dev/`PUBLIC_DEMO=1` 만 · `noindex` · `/admin/robots.txt` disallow). 배포·운영 정본은 [docs/deploy.md](docs/deploy.md)(외부 서비스 대시보드 §5 · DB §6 · 운영 §8 포함). 설계는 [docs/app-plan.md](docs/app-plan.md) · [docs/inf-console-plan.md](docs/inf-console-plan.md) · [docs/monorepo-migration.md](docs/monorepo-migration.md).
- **인플루언서 콘솔 1~5단계 완료(2026-09-21, PR #19~#30 — 상품 갤러리 · 샘플 요청/구매 결제 · 캠페인 · 매출 · 정산 자료) · 브랜드 콘솔 1~5단계 완료(2026-09-22, 0014~0019 — 가입/로그인 · 상품 · 샘플 승인/발송 · 일정 확정 · 스레드 · 초대 · 주문/발주/운송장 · 고객 문의 · 실시간 매출 · 정산 · 내 정보/등급).** 남은 것 = 두 콘솔의 6단계(🥬 · 데이터 열람 · 셀러리 샵 — 규제 검토 뒤, inf §5.8 · brand §6) · **관리자 콘솔**(`apps/admin` — 정산·돈 화면은 2026-09-22 실서비스(0020 · docs/admin-console-plan.md "정산·돈" §6); 파트너 관리(상품 검수 · 채널 인증 큐 · 정지/복구)는 진행 중 — 그때까지 `packages/db/scripts/partner-admin.mjs` 스크립트) · Preview/Production 의 `PUBLIC_DEMO` 정리. 계획 [docs/brand-console-plan.md](docs/brand-console-plan.md) · [docs/inf-console-plan.md](docs/inf-console-plan.md).
- **관리자 "아웃리치" 탭(2026-10-22 · 0055 · `/admin/outreach`)** — MYR 제조의뢰 제안 대상 인스타 크리에이터 후보 큐(수동/CSV 수집 · 적합 점수 · DM 초안 · 상태·이력). **자동 DM 발송은 하지 않는다**(메타 약관·정보통신망법) — 운영자가 초안을 복사해 직접 보낸다. 2단계 그래프 API 수집 · 3단계 답장 자동 응답은 docs/admin-console-plan.md "아웃리치". 참고: 서비스 브랜드명은 **Make Your Recipe(MYR)** 로 바뀜(2026-10-22, 화면 전면 교체는 별도 결정).
- **기능 완료 → 실판매 준비**(토스 라이브 키 · 시드 데이터 정리 · 알림/CS 운영 결정 · 비밀 회전 · 리허설)는 [docs/launch-checklist.md](docs/launch-checklist.md).
- **거래 메일(2026-09-22 · 대표 결정 "이메일")** — 주문 확인(고객+브랜드) · 배송 시작 · 환불 완료 · 문의 답변/접수를 앱 서버가 **Resend HTTP API** 로 보냅니다(`packages/db/src/mail` 템플릿 · `server/mail-events.server.ts` 훅 · 발신 `noreply@sellery.life`). 환경변수 `RESEND_API_KEY`(shop · brand 필수 · admin 선택 — **Vercel 에 아직 넣지 않았으면 병합 직후 넣을 것**, 없으면 조용히 비활성) — docs/deploy.md §1.2 · §5.7 · docs/emails/README.md. 알림톡·SMS 는 없습니다.
- **MYR 샵(`apps/myr-shop` · 2026-10-29)** — Make Your Recipe 고객 샵. 설계·단계는 [docs/myr.md](docs/myr.md)(앱 4개 `myr` `myr-shop` `myr-influencer` `myr-admin` · 상품이 판매 단위 · 셀러리 코드는 복사만, import 금지). 상품 표 `myr_products`(0056) + 공개 RPC `myr_home_products` · `myr_product_card`, 시드 투입은 `packages/db/scripts/myr-products.mjs`(`import` · `list` · `delete` · `creators`) · 검수는 운영 콘솔(0130). 카카오 로그인·세션(S3 · 2026-10-29) · **계정 장바구니·찜(S4a · 2026-10-30 · 0057 `myr_cart_items` `myr_likes` · `/api/cart` `/api/likes` · 비회원은 브라우저, 로그인 때 합침 · Vercel `myr-shop` 에 `SUPABASE_SERVICE_ROLE_KEY` 필요)** · **결제·주문(S4/S5 · 2026-10-30 · 0058 `myr_checkouts` `myr_checkout_items` `myr_orders` `myr_order_items` · 결제 1건 = 주문 1건 · 줄 N개 · 가상계좌 `WAITING_DEPOSIT` · `/api/checkout` `/api/payments/confirm` `/api/payments/webhook` `/api/cron/reconcile` · 토스 결제위젯 · 비회원 주문 + 조회 토큰 · 셀러리 결제 코드는 `apps/myr-shop/src/lib/server/{toss,checkout-sync}.ts` 로 복사)** · **MYR 공용 패키지 `packages/myr-core`(`@sellery/myr-core` · 2026-11-04) — 환불 · 문의 · 발송 · 메일 · 토스 · 순수 규칙을 세 앱(샵 · 인플루언서 · 운영 콘솔)이 같이 쓴다. 앱은 `$lib/server/env.ts` 에서 `configureMyrCore` 로 키를 주입하고 `$lib/server/*` 재수출로 쓴다 · 셀러리 패키지 import 금지(check-boundaries (f)(g)) — packages/myr-core/README.md**. **주문 조회(S6-1 · 2026-11-02 · 0060 `myr_app_my_orders` `myr_app_order_view` · `/my` 서버 주문 · `/orders/[code]` · 비회원 `/orders/lookup` → `/orders/g/[code]`)**. **환불(S6-2 · 2026-11-02 · 0061 `myr_app_refund_precheck/record` · 줄×수량 부분 환불 · 토스 부분 취소 · `/api/payments/cancel` · 환불 신청 페이지 `/orders/[code]/refund` `RefundPage` · 제품별 상세 0067 · 사진 0068(버킷 `myr-refunds`) · **발송 처리(운영 콘솔 주문 상세 [송장 입력] · [송장 정정] · [배송 완료] · 0134 · 고객 배송 시작 메일 · 허용은 버튼과 같은 `myr_admin_order_can` — 운영 스크립트 `myr-ops.mjs` 와 샵 `/api/ops/*` 는 지웠다(0134 · 0144) · 주문 읽기 0133 · 배송 완료 예외 기준 `myr_line_deliver_overdue`)** · **교환 · 환불 운영(운영 콘솔 `/cs` · 0142 이벗 회수 자동 · 0143 회수 완료 · 환불 다시 · 대행 승인 · 0144 교환 재발송 — 평일 11시 이벗 교환 발주(`ordGbn=2`) · 18시 재발송 운송장 · 배송 완료(택배사 91 · 발송 10일)로 교환 완료 · 예외 [송장 직접 입력] · 교환 발송은 요청 칸 `reship_*` · 0145 주문 상세 [예외 환불] — 남은 줄 전부 · 사유 필수 · 진행 중인 교환 · 환불 요청이 있으면 잠김)** · **제조금액 원장(운영 콘솔 `/settle` · `/settle/ledger/<상품>` · 읽기 0146 — 탭 · 검색 · 차수 · 상계 이력 · 메뉴 배지 · 홈 칩 / 쓰기 0147 — [제조금액 입력] · [제조 차수 추가] · [정정] · 보류 확정 · 보증금은 입력과 동시에 보관 중 · 스크립트 `myr-settle.mjs` 의 원장 명령은 `mfg-void` 만 남김)** · 주문 상세 환불 진행 상태 타임라인 0066)**. **거래 메일(S6-3 · 2026-11-02 · `lib/mail` + `lib/server/mail-events.ts` · 주문 확인/입금 안내/환불 · 셀러는 자기 줄만 · `MAIL_FROM`)** · **고객 문의(S7 · 2026-11-02 · 0063~0065 `myr_cs_*` · 상품 페이지·주문 상세의 문의 시트 `CsSheet`(접수 화면은 이것 하나) · 스레드 `/cs/[code]` · 마이 "내 문의" · 셀러에게 바로 · 답변 화면은 `myr-influencer`)**. 다음 = 인플루언서 콘솔(M5) — **`apps/myr-influencer` UI 단계(2026-11-03 · Claude Design "MYR Influencer Admin" · "… PC" 시안을 목 데이터로 · 모바일 + PC(`lg` 1024px~ 상단 내비 · 1240px 그리드 · CS 처리/예시 sticky 패널) · 홈 · 교환/환불 CS · 내 제품 · 8단계 상품 등록 · `npm run dev:myr-influencer` 포트 5179)** · **크리에이터 로그인(2026-11-04 · 이메일+비밀번호 · `sellers.user_id` 게이트 `@sellery/myr-core/server/seller` · 계정은 `packages/db/scripts/myr-creators.mjs` · 콘솔 화면 데이터는 아직 목 — docs/myr.md §4.2.1 2번)** · **가입은 초대 링크로만(결정 14 · 공개 `/signup` 없음) — 로그인 · 초대 가입(2026-11-04 · `/login` 로그인 유지 · `/invite/[token]` 초대장 → 가입 폼 → 완료/만료 · **0070 `myr_invites` · 가입 RPC `myr_app_invite_accept` · 핸들 중복/예약어는 칸을 벗어날 때 서버 확인 · 발급은 `packages/db/scripts/myr-invites.mjs`(콘솔 `/api/ops/invites` · `CRON_SECRET`)** · §4.2.1 10번)**. **내 제품 · 상품 등록 · 수정 심사(4번 · 2026-11-05 · 0071~0074)** — 상태 draft · pending · listed · paused · rejected · ended · 새 상품 저장(임시저장 · 심사 요청 · 사진 `myr-products` 버킷) · **판매 중 상품 수정은 수정본(`myr_product_revisions`)으로 재심사 — 승인 전까지 샵은 지금 내용** · 반려는 섹션별 운영팀 의견(`reject_items`) → 크리에이터 "심사 결과" · "반려 내용 고치기". 검수는 운영 콘솔 상품 화면(0130 · 승인 · 반려 · 일시중지 · 다시 판매 · 판매 종료 · 수정본 · 재고 수정 · 이벗 상품코드 입력/지우기 — 승인 때 이벗 상품코드 또는 처음 재고 + 제조금액 원장 1차 · 버튼과 RPC 허용은 `myr_admin_product_can` 하나 · 이벗 주문 등록은 늘 우리 상품코드 · 처리 이력은 운영 처리 기록 표 `myr_admin_actions`(0132 · 운영자 표시값은 DB `myr_admin_actor` 하나)) — 운영 콘솔 화면 구성(디자인 요청서)은 docs/myr-admin-screens.md · 만들 때 필요한 것(RPC · 새로 만들 것 · 대체 스크립트 · 열린 결정)은 docs/myr-admin-plan.md. 운영 리허설 2026-11-02 통과(회원·비회원 결제 · 토스 테스트 키). **크리에이터 지급 = 토스페이먼츠 지급대행(2026-11-18 결정)** — 0121 준비(대표자 휴대폰 `settle_phone`(셀러리 0042 칸) · 토스페이먼츠 제3자 제공 동의 · 개인사업자/법인 `myr_biz_kind` · 토스 카드 상태 `myr_toss_card_state` · 저장 뒤 토스에 할 일 `toss_action` · 상태 적기 `myr_app_seller_toss_sync` — 0124 에서 `myr_app_seller_toss_record` · `_status` 로 바꿈). 가입 · 내 정보 토스 본인인증 화면은 지급대행 키가 있는 환경에서 실제 토스(0124). 토스 호출 모듈은 `@sellery/myr-core` `toss-payouts-client`(2026-11-19 · 셀러리 복사). **파트너팀 톡(0125 · 2026-11-20)** — 크리에이터 콘솔 상단 메신저 아이콘 → `/messages`(크리에이터 ↔ 운영 대화방 · 크리에이터마다 하나 · 실시간 아님 · [문의] 버튼은 메일 대신 여기로) · 운영 답변은 운영 콘솔 `/talk`(0131 · 답할 차례 · 기다린 시간 · 배지 · 스크립트 `myr-talk.mjs` 는 지웠다). **셀러 등록 연결(0124 · 2026-11-19)** — 토스 셀러 등록 · 수정 · 다시 등록(`server/toss-sellers` · 모든 환경 테스트 키 실제 호출 · 가짜 토스 삭제) · 웹훅 `myr-shop` `/api/payouts/webhook`(seller.changed · id 재조회) · 토스 본인인증 전에는 크리에이터가 직접 고치면 바로 반영(운영 확인 없음 · 상태 `toss` 토스 인증 대기 → 본인인증을 마치면 트리거가 확인 완료) · **본인인증을 마친 뒤의 정보 변경은 운영 승인 때 토스에 한 번**(확인 중에는 고칠 수 없음)(`sellers.myr_toss_todo` → 운영 콘솔 크리에이터 상세 [확인 완료] `/api/creators/[id]/settle` · 공용 `approveSettleInfo` · 반영 전엔 확인 완료 안 됨 `TOSS_PENDING` · 확인 · 다시 입력 요청은 운영 처리 기록 0136 — 토스 인증 대기를 운영이 확인하는 건 지급대행 테스트 키일 때만). **자동 이체(0127 · 2026-11-24 — 수동 이체를 걷어내고 토스 지급대행만 · 시범운영은 테스트 키라 돈이 나가지 않는다)** — 샵 크론 `/api/cron/payouts`(평일 13:05 · 영업일 08~15시) · `/api/cron/payouts-check`(매시간) · 웹훅 `payout.changed` · 흐름 `@sellery/myr-core` `payout-run` · 판정 `myr_payout_toss_outcome` · `myr_payout_toss_fail_kind` · 운영 `myr-settle.mjs retry` · `paid`(예외). **지급 판정(0122 · 2026-11-19)** — 지급 방식 `platform_settings.myr_payout`(0127 부터 toss 만) · 토스로 지급 가능 `myr_toss_ready` · 보류 이유 `toss_auth`(크리에이터 정산 상세 "지급까지 할 일" ③ 토스 본인인증 · 정산 탭 배너 — 0126 정보 응답 `payout_toss`) · 영업일(공휴일 표 `myr_holidays` — 특일 정보 API 동기화(0123 · 샵 크론 `/api/cron/holidays` · `DATA_GO_KR_SERVICE_KEY`) + 운영 입력(manual)) · 다음 지급 시각 `myr_payout_next_run` · 공유 잔액 가드 + 하루 한도 `myr_payout_guard` · 계좌 8~14자리 `myr_account_ok`. **시범운영은 `peerkeamf5`(의사 CRM 상점)의 테스트 키만** · 접근 정책 국가(한국) 허용 · 서울 리전 유지 — 작업 순서 docs/myr.md 7-7.
- Supabase 스키마는 `supabase/migrations/0001~0021` 이 클라우드 프로젝트 `sellery` 에 적용돼 있습니다(0007 service_role 권한 · 0008 체크아웃/결제 · 0009 가상계좌 판정 수정 · 0010 파트너 가입 · 0011 샘플 견적/무상 요청/수령 확인 · 0012 샘플 결제 · 0013 매출·정산 · 0014 브랜드 가입 `create_brand_from_signup` · 0015 브랜드 상품/캠페인/샘플 처리 · 0016 일정/스레드/초대 · 0017 초대 게이트 · 0018 스케줄러/주문/운송장/CS · 0019 브랜드 매출/정산/등급/프로필 · 0020 관리자 정산 실행/지급/이체 파일/주문·결제·문의 열람 — docs/admin-console-plan.md "정산·돈" · 0021 비회원 구매 · … · 0049 택배 자동 추적 — 스마트택배 API 로 샘플 수령 자동 전이 · 주문 `delivered_at` · 추적 스냅샷, docs/deploy.md §5.8). 새 변경은 새 번호로(0022~ 는 관리자 파트너 관리).

## 스택 · 구조 (2026-09-18 SvelteKit 모노레포로 전환)

**SvelteKit 2 · Svelte 5(runes) · TypeScript · Tailwind v4 · npm workspaces.** 이전의 바닐라 JS 한 페이지(`index.html` + `js/00~90`)는 이 커밋에서 제거됐고, 기능·정책·디자인은 그대로 이식됐습니다.

```
apps/shop apps/influencer apps/brand apps/admin   SvelteKit 앱 4개 · SPA(ssr=false) · shop 은 base '' (도메인 루트) · 나머지 /influencer /brand /admin
  svelte.config.js · vercel.json · src/hooks.server.ts   @sveltejs/adapter-vercel(nodejs22.x · env.dir '../..' = 루트 .env.local) · 리전 icn1 (shop 의 vercel.json 은 /influencer /brand /admin → 각 프로젝트 rewrites)
                              · Supabase SSR hooks(locals.supabase · safeGetSession — PUBLIC_SUPABASE_URL/ANON_KEY 가 비면 null 로 통과) — docs/monorepo-migration.md §1 · §2
  src/routes/+layout.ts       ssr=false · load() 에서 S.role 지정 (렌더 밖에서)
  src/routes/+layout.svelte   AppShell 에 탭·우측 슬롯·페르소나 전달
  src/routes/<화면>/+page.svelte   화면 하나 = 폴더 하나 (c/[cid] 캠페인 스레드 · s/[cid] 판매 상세)
packages/core/src   프레임워크 무관 로직 — constants.ts(정책 숫자 · LS 키) · seed.ts · state.svelte.ts(S=$state · D_ · save)
                    · ui.svelte.ts(toast · modal · go) · helpers.ts(읽기 전용 계산) · actions.ts(상태 변경 전부) · storage.ts(localStorage · supabase.ts 는 스텁)
                    ※ SSR 앱(shop · influencer 콘솔)은 constants · util · icons · types 만 import — 데모 상태(state.svelte · actions · seed · storage)는 brand · admin 전용 (docs/monorepo-migration.md §0-4 · §3.3)
packages/db/src     @sellery/db — web/src/lib 의 데이터 계층 이식: 순수(auth · campaign · linkctx · order-status · dates · text · carriers · legal · company · console-paths · partner/signup-rules)
                    · browser.ts(createBrowserSupabase) · server/*.server.ts(config(configureDb) · admin · auth · linkctx · customers · campaign · orders · partner/{seller,signup,slack}) · database.types.ts(gen:types) · scripts/*.mjs · src/test(vitest)
packages/payments/src  @sellery/payments — money · checkout-rules(순수) · server/{config(configurePayments),toss,checkout-sync}.server.ts (토스 API · 세션↔결제 동기화)
scripts/check-boundaries.mjs   패키지 경계 검사(CI) — 서버 전용 모듈(`*/server/*` · `$lib/server`) 을 브라우저 도달 파일이 import 하면 실패 · shop/influencer 의 `@sellery/core` 데모 import 는 경고(S2/S5 에서 error)
packages/ui/src     css/theme.css(Tailwind + @theme 토큰 + css/legacy/{base,skin}.css 를 layer 로) · components/ · modals/(ModalHost) · views/(CampaignDetail · Store · Shop · Sales · DM · LoginPage)
apps/shop/static/   앱 4개 공용 이미지·파비콘·email/celery.png — 프로덕션은 shop 이 /assets/ /favicon.svg /email/ 로 서빙, 개발은 scripts/vite-root-assets.mjs 가 4 앱 dev 서버에 서빙 (원본 _src/ 는 git 제외)
docs/  supabase/    정책 문서 · Supabase 스키마 (그대로)
.env.example        4 앱 공용 환경변수 이름 표 → .env.local (PUBLIC_* 는 $env/static/public — 이름이 없으면 check·build 실패, CI 는 더미)
```

- 앱 4개가 **같은 origin** 에 배포되므로 localStorage 데모 데이터를 공유합니다 (개발 서버는 포트가 달라 앱별로 분리됨 — README "로컬 개발" 포트 표).
- **상태 변경은 `packages/core/src/actions.ts` 에서만.** `$derived`·컴포넌트 init·helper 안에서 `S`/`D_()` 를 쓰면 `state_unsafe_mutation` 으로 앱이 빈 화면이 됩니다. 초기화가 필요한 배열(`D_().cs` 등)도 액션 안에서 만듭니다. 역할 지정은 `+layout.ts` `load()`, 부트 시 자동 제안(`autoTick`)은 `onMount`.
- 화면 링크는 앱 기준(`/camps`)으로 쓰고 `AppShell`·`go.*` 가 base 를 붙입니다. 직접 `<a href>` 를 쓰면 `$app/paths` 의 `base` 를 앞에.
- 파일 수정은 해당 화면의 `+page.svelte` 하나만 열면 됩니다. 앵커 문자열 충돌 걱정은 사라졌습니다.

## 저장소 · 배포

- GitHub: `weglow-dev/sellery` (glo와 같은 조직 · 2026-09-15 에 `weglow-glo` → `weglow-dev` 로 이름 변경, 옛 이름은 리다이렉트되지 않음). `main`은 보호됨 — PR 필수, CI `프로토타입 점검` 통과, 리뷰 코멘트 해결, 관리자도 예외 없음.
- 배포: **Vercel** 프로젝트 4개 (team `weglow-team`) — `sellery-shop`(Root Directory `apps/shop` · 도메인 `sellery.life` · `www`) · `sellery-influencer` · `sellery-brand` · `sellery-admin`(각 `apps/<앱>` · "Include source files outside of the Root Directory" ON · Node 22 · `@sveltejs/adapter-vercel`). `apps/shop/vercel.json` rewrites 가 `/influencer/*`(→ `sellery-influencer` 콘솔) · `/brand/*` `/admin/*`(→ 데모 프로젝트) 를 프록시 → 브라우저 오리진 하나 · 세션 쿠키 공유. GitHub 앱 연동 → `main` 병합 = 프로덕션, PR = 앱별 미리보기 URL 댓글. **정본 docs/deploy.md**(프로젝트 표 · 환경변수 이름 · 리라이트 표 · 도메인 전환 기록 · 외부 서비스 · DB · 운영 스크립트 · Vercel 주의) · 단계 기록은 docs/monorepo-migration.md §7(S1~S5 완료).
- CI: `.github/workflows/ci.yml` → `npm ci` · `npm run check`(앱 4개 svelte-check) · `npm run build`(4 앱 `.vercel/output`) — job env 에 더미 `PUBLIC_SUPABASE_URL` `PUBLIC_SUPABASE_ANON_KEY`(`$env/static/public` 은 이름이 없으면 실패). 로컬에서도 같은 명령 — `.env.local` 에 같은 이름(`.env.example` 복사).
- Claude 봇: `.github/workflows/claude.yml` (glo와 같은 구성 + 셀러리용 안내문). Secrets `ANTHROPIC_API_KEY` + 조직 Claude GitHub 앱에 저장소 추가 필요.
- 이 파일(CLAUDE.md)은 **커밋되는 팀 공용 메모**입니다. 개인 메모는 `CLAUDE.local.md`(gitignore). 줄바꿈은 `.gitattributes`가 모든 텍스트 파일을 LF로 강제합니다(Windows 포함).
- 로컬: `npm install` → `npm run dev:shop|influencer|brand|admin` (5176 · 5173 · 5174 · 5175, 각 base 경로로 접속).

## 기여

브랜치 → `npm run check` → PR(템플릿 체크리스트) → CI 초록 + 리뷰 코멘트 해결 → squash 병합(`gh pr merge --squash --delete-branch`).
브랜치 접두사 `fix/` `feat/` `copy/` `design/` `docs/` `policy/`. 커밋 메시지는 한글 한 줄, 파일명이 아니라 화면·기능 이름으로.
이슈 템플릿 5종 bug · copy-change · design-change · policy-change · task (`.github/ISSUE_TEMPLATE/`) — 수수료·등급 등 정책 숫자 변경은 policy-change. 상세는 CONTRIBUTING.md · docs/editing-guide.md(비개발자용).

### 백엔드 변경 원칙 (2026-10-29 · `packages/db` `packages/payments` `apps/*/src/lib/server` `apps/*/routes/api` `supabase/migrations` 를 건드릴 때)

1. **같은 업무 판정·계산은 코드에 한 곳만 둔다** — 정산 완료 여부 · 순매출 · 수수료 · 등급 · 환불 가능 여부 같은 판정은 `@sellery/db`·`@sellery/payments` 의 기존 함수(또는 그 RPC)를 호출한다. 새 화면·필터·알림·CSV 를 만들 때 그 판정을 다시 쓰지 않는다. **SQL 로 같은 계산을 다시 써야 하면 멈추고 보고한다**(출처가 둘이 되면 화면마다 결과가 달라진다).
   **화면에 보여 주는 숫자도 같은 판정이다**(2026-11-11) — 예상 환불 금액 · 장바구니 배송비 · 정산 미리보기 · 공구가 미리보기 · 버튼 표시 조건(환불 가능 여부) 같은 "표시용" 값도 서버 함수를 부르고, TS/Svelte 로 같은 공식을 다시 쓰지 않는다. 실제 처리와 화면이 **같은 서버 함수 하나**를 부르게 만든다(예: MYR `refundQuote` 를 실제 환불 `refundItems` 와 신청 화면 `/api/refunds/quote` 가 같이 쓴다 · 0092 `myr_app_cart_quote` 를 체크아웃과 장바구니가 같이 쓴다). "표시용 거울 — 바꾸면 둘 다" 같은 주석으로 대신하지 않는다(원칙 2).
   **한 줄짜리 식도 판정이다**(2026-11-11 · 0097~0099) — `수량 − 환불 수량` · `금액 − 환불` · `단가 × 수량` · 상태 묶음(`in ('PAID','PARTIAL_REFUNDED')` 등) · 품절 · 한도 숫자도 처음 쓸 때 이름 붙은 DB 함수로 만들고(MYR: `myr_line_left` · `myr_line_live` · `myr_line_net` · `myr_line_amount` · `myr_order_status_paid/alive/open` · `myr_claim_status_open` · `myr_product_visible` · `myr_product_sold_out` · `myr_groupbuy_pct_ok` · `myr_product_price_max` …), 다음 함수 · 화면은 그 함수(또는 그 값이 실린 응답)를 쓴다. **MYR 은 검사가 막는다** — DB 함수끼리는 pgTAP `supabase/tests/myr_single_source.test.sql` 맨 아래 표(식 · 주인 함수 — 주인 밖에서 식이 나오면 실패 · `npm run test:db`), 화면 · 서버 TS 는 `scripts/check-boundaries.mjs` (h) `MYR_MIRROR_RULES`(CI). 새 판정을 만들면 두 곳에 식과 주인 함수를 같이 적는다.
   **예외 — 입력 형식 규칙** — 전화번호 · 핸들 · 주문번호 형식 · 필수 칸 · 글자 수 · 숫자인지 · 기간 앞뒤(종료가 시작 뒤)처럼 "입력이 말이 되는가"만 보는 검사는 화면(순수 TS)과 서버에 둘 다 둔다(화면은 빨리 알려 주고 서버가 최종 판정). 금액 · 수량 한도 · 자격 · 상태 판정은 예외가 아니다 — 한도 숫자가 필요하면 서버 응답(거절 응답의 `max` · `min` 등)에서 받는다.
2. **두 함수에 같은 인자를 맞춰 넘겨야 결과가 맞는 구조는 만들지 않는다** — 그 값(예: "정산 예정일 무시" 플래그)은 객체 하나가 소유하고, 소비하는 쪽은 그 객체에서 읽는다. 어긋나면 예외를 던지게 하고, 문서의 경고 문구로 대신하지 않는다.
3. **돈·판정 로직을 바꾸기 전에 사용처 표를 먼저 보고한다** — "이 판정을 쓰는 곳 전부"를 화면 · 기준 · 호출 코드 세 칸으로 모아 PR 본문에 적는다. 사용처마다 결과가 같은지 테스트 케이스(정상 · 부분 · 전액환불 · 0원)로 확인한다.
4. **계산 결과가 바뀌면 안 되는 변경은 "계산 결과 불변" 을 PR 에 명시하고 근거를 적는다** — 테스트, 또는 같은 입력의 전후 비교.
5. **성능은 쿼리 수만 보지 않는다** — 루프 안에서 전체 컬렉션을 다시 훑는 순회(N×M)를 본다. 전체 순회·배치 경로(CSV 내보내기 · 크론 · 정산 실행)를 바꿨으면 운영 규모 시드로 전후 시간·메모리를 재서 PR 에 적는다.
6. **권한은 서버 세션에서만 정한다** — actor(고객·인플루언서·브랜드·관리자)와 그 ID 는 요청 본문·쿼리에서 받지 않는다. service role 은 RLS 를 통과하므로 RPC 의 권한 검사가 마지막 방어선이다: `security definer` 함수는 본문에서 권한을 검사하고, anon·authenticated 의 EXECUTE 를 회수한다(0007 · 0052 와 같은 방식).
7. **백엔드를 바꾸면 테스트를 같이 쓰고 돌린다**(2026-10-29) — 규칙·계산·매핑은 `$env`·`$app`·DB 를 import 하지 않는 순수 모듈로 떼어 vitest(`npm test` · `packages/*/src/test` · `apps/*/src/test`), 마이그레이션의 RPC·권한·상태 전이는 pgTAP(`npm run test:db` · `supabase/tests/*.test.sql` · 로컬 Supabase 에서 트랜잭션 롤백)으로. 새 `security definer` RPC 는 **anon·authenticated EXECUTE 없음** 과 **거부 코드(`{ ok:false, code }`) 전부**를 pgTAP 으로 고정한다. 둘 다 돌린 결과를 PR 본문에 적는다. 절차·패턴은 docs/testing.md.

1~6 은 CI 가 다 검사하지 못한다 — MYR 의 "같은 식 다시 쓰기"(원칙 1)만 위 두 검사가 막고, 나머지는 사람이 본다(7 의 vitest · pgTAP 은 CI 가 돌린다). PR 템플릿 "백엔드를 건드렸다면" 칸을 비워 두지 말 것.

## 핵심 정책 (숫자는 코드 상수가 정답 · 사람용 설명은 docs/)

상수는 모두 `packages/core/src/constants.ts` 에 있습니다.

**정산 (2026-10-12 · 0053)** `SELLER_PLAT_RATE 3%` · `BRAND_PLAT_RATE 3%` · `PAY_FEE_RATE 5%` (`PLAT_RATE 11%` = 합) · `PG_RATE 1.9%`(셀러리 비용) · `WHT 3.3%` · `CLEAR_DAYS 21`
브랜드가 정한 요율은 전부 인플루언서 몫. 브랜드 지급 = 확정 매출 − 인플 수수료 − 플랫폼 이용 3% − 결제 5% (+ 등급·추천 할인) · 인플 지급 = 수수료(+보너스) − 원천징수 − 플랫폼 이용 3%(기준 = 매출 − 본인 샘플 구매) · 셀러리 순수익 = 11% − 보너스·할인 − VAT − PG. 판매 종료 D+21 지급. 세 요율은 `platform_settings` `seller_platform_rate` `brand_platform_rate` `payment_fee_rate`. → docs/settlement-policy.md §1~§2 (§3 이하는 옛 모델 기록)

**등급** 인플루언서 스타터~블랙 7단계, 최근 3개월 확정 매출 기준 (`GRADES`). 등급 보너스는 **브랜드사가 제안한 수수료율에 더해지는 값**입니다.
(제안 20% → 골드 21%, 블랙 23%) "3%를 받는다"가 아니라 "수수료율 +3%p". **노출 범위(2026-10-12)**: 고객은 인플루언서·브랜드 등급을 못 본다(0052 · anon 컬럼 권한 회수) · 인플루언서끼리는 익명(랭킹 ○○○ · 일정 폼 ○○○) · 브랜드는 인플루언서 등급을 본다. → docs/grade-policy.md §5.4

**판매 기간** 같은 상품이라도 기간은 기본 공유 — 누구나 오픈 가능.
단 **플래티넘 이상**(`PRIORITY_TIER`)이 확정한 기간에는 플래티넘 이상만 진입할 수 있습니다 (`periodBlock()`, helpers.ts).
과거의 "기간 완전 독점"은 폐기됐습니다. 상품 독점권은 별개 기능 — 상품별 기준 등급(`exGradeOf`, 브랜드가 등록 폼에서 골드~블랙 중 선택, 자격 판정은 `exEligible`). 다이아 전용이 아니며 시드에도 플래티넘 기준 상품(p4)이 있습니다. → docs/period-policy.md

**샘플** 상품별 무상 기준 등급 이상 · 상품당 무상 1회(`hadFreeSample`) — **두 조건뿐**(등급별 월 한도 1/2/5회는 2026-10-08 대표 결정으로 폐지 · 0047 · `sampleQuota` 삭제). 하나라도 미달이면 유상 구매 — 현금, 또는 🥬 우선 + 잔액 현금(`sampleSplit`, 1🥬=₩20,000 `SAMPLE_CEL_WON`; 현금/🥬 택일이 아님). 브랜드 직접 제안은 상품당 1회 미차감. → docs/sample-policy.md

**셀러리 포인트** 확정 매출 ₩500만당 1🥬 (`CELERY_PER`), 1🥬 ≈ ₩20,000 상당. 데이터 열람 가격은 `DATA_PRICE`. → docs/points-policy.md

**링크 유입 보호** 인플루언서 판매링크(`/s/<cid>` — shop 앱, 도메인 루트)로 들어온 고객에게는 같은 카테고리 상품을 노출하지 않습니다.
홈으로 이동하거나 새로고침해도 유지됩니다 (`custVisible()`, `S.linkCtx`, 캠페인 종료 +7일에 해제).

**고객 CS** 고객 문의는 관리자를 거치지 않고 **브랜드사로 바로** 갑니다 (브랜드 센터 "고객 문의" 탭). 관리자는 주문·CS 화면에서 열람만 합니다.

**비회원 구매** (2026-09-22 · 0021) 고객은 카카오 로그인 없이도 삽니다 — `/checkout` 이 미로그인이면 [카카오로 로그인하고 구매] / [비회원으로 구매] 선택. 비회원은 주문자 이름·연락처(·이메일)를 받아 `customers` 비회원 행(`guest`, 체크아웃당 1행)을 만들고, 이후 **주문번호 + 연락처**(`/orders/lookup`, IP 30분 5회)로 조회 → `/orders/g/<code>`(회원 상세와 같은 `OrderDetail`) 에서 환불·문의. 조회 토큰은 HttpOnly 쿠키 `slry_guest_<code>`(90일), DB 에는 sha256 해시만(`packages/db/src/guest-order.ts` · docs/app-plan.md §6.1 · §7).

## 데이터 (localStorage)

- 시드 키 `LS = 'sellery-proto-v30'` (`constants.ts`) — **데이터 구조를 바꾸면 번호를 올려야** 기존 방문자 화면이 안 깨집니다.
- 세션 `sellery-session` · 고객 `sellery-cust` · 장바구니 `sellery-cart` · 링크 유입 `slry-linkctx`.
- 초기화: `/admin/` 대시보드의 [데이터 초기화] 버튼(`act.reset`). 앱바에는 없습니다.

## 타이포그래피 — 건드릴 때 주의

- 본문 `IBM Plex Sans KR`은 **700이 최대**. `font-weight:800`을 쓰면 가짜 굵기가 적용돼 글자가 뭉갭니다.
- `font-synthesis:none` 유지 (합성 굵기 차단 · `packages/ui/src/css/legacy/base.css`, theme.css 에서 layer 로 로드)
- `-webkit-font-smoothing:antialiased` **넣지 마세요** — 윈도우 서브픽셀 렌더링이 꺼져서 흐려집니다
  - 예외: MYR 크리에이터 콘솔(`apps/myr-influencer` · Pretendard · 어두운 배경)은 시안대로 `antialiased` 를 씁니다(2026-11-13) — 없으면 맥에서 시안보다 굵어 보입니다
- 한글은 `word-break:keep-all` — 없으면 표에서 "바인허/브"처럼 어절 중간에서 잘립니다
- Tailwind 유틸리티는 새 마크업에서 자유롭게 쓰되, 색·여백 토큰은 `theme.css` 의 `@theme`/`:root` 값을 씁니다.

## 로고

셀러리 마크는 **위치 로고일 때만 왼쪽으로 -14° 기울입니다** (앱바 `Wordmark`, 허브, 로그인 워드마크).
본문 안에 포인트로 들어가는 마크는 똑바로 세웁니다.

## 데모 계정 (`/influencer/demo-login` · `/brand/demo-login` — (demo) 그룹 · dev/`PUBLIC_DEMO=1` 만; 실서비스 콘솔 로그인 `/influencer/login` · `/brand/login` 은 Supabase 계정 — 개발용은 `dev-seller.mjs` · `dev-brand.mjs`)

인플루언서 8명: 지유 jiyu@ · 혜린 hyerin@ · 민지 minji@ · 서아 seoa@ · 로라 lola@ · 하늘 haneul@ · 소민 somin@ · 유나 yuna@ (`@sellery.demo`) · 브랜드: 바인허브 `partner@vyneherb.co` · 글로헬스 `official@weglow.biz` · 관리자 `admin@sellery.co.kr`.
비밀번호는 **8자 이상이면 아무거나**(데모 버튼은 `sellery2026` 자동 입력). 로그인 탭(인플루언서/브랜드)과 계정 역할이 맞아야 하고, 관리자는 어느 탭에서든 됩니다. 구글 로그인은 데모 계정 선택 팝업(`GOOGLE_CLIENT_ID` 자리표시자).
고객 카카오 로그인은 `KAKAO_JS_KEY` 가 비어 있으면 데모 계정 선택 모달(`KAKAO_DEMO`), 키가 들어오면 SDK v2 `authorize()` → 콜백(옛 `api/auth/kakao.js` 자리는 S1 에서 삭제 — 실로그인은 S3 의 Supabase OAuth `/auth/callback`).

## 아직 안 붙은 것

실결제(PG) · 실인증 · 서버 · 앱↔DB 연동. Supabase 스키마는 **설계·클라우드 적용 완료(2026-09-15)**: `supabase/migrations/0001~0006` + `seed.sql`, 프로젝트 `sellery`(ref `ocxppeuoiysnkwwujvko`, Seoul, Pro/Micro), anon 접근 검증 완료. 앱 쪽 연결 지점은 `packages/core/src/storage.ts` 의 `Storage` 인터페이스(`createSupabaseStore()` 스텁). 이후 스키마 변경은 새 번호 마이그레이션 추가 → 병합 → 로그인·링크된 PC에서 `npx supabase db push --linked`(시드는 `--include-seed`). 자세한 절차는 docs/data-model.md §8.
외부 판매 예상 매출(`estExternal`)은 가계산입니다. 제안서의 "테스트 기한 14일"은 `TEST_DAYS` 상수이고 기한 경과 처리는 없습니다.
