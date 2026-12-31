# MYR 운영 콘솔(`apps/myr-admin`) 개발 메모

2026-11-12 정리. 화면 구성(무엇이 보이고 무엇을 누르는지)은 **[docs/myr-admin-screens.md](myr-admin-screens.md)** — Claude Design 에 올리는 디자인 요청서다.
이 문서는 그 화면을 **만들 때** 필요한 것 — 이미 있는 RPC · 새로 만들 것 · 대체되는 스크립트 · 열린 결정 · 운영 전 체크 — 을 모았다. 절 제목의 "screens §N" 이 화면 구성 문서의 절이다. 처음 계획은 [docs/myr.md §4.3](myr.md), 진행은 docs/myr.md 작업 순서.

**만드는 시점: 인플루언서 콘솔을 마친 뒤**(2026-11-09 대표 결정) — 그 전까지는 아래 "지금 대신하는 것" 의 스크립트로 운영한다.

## 0. 공통

- 앱: `apps/myr-admin`(화면은 목 데이터 · Vercel `myr-admin` 2026-12-01) · 게이트 `profiles.role='admin'` — **로그인 완료(2026-12-01)**: `hooks.server.ts`(세션 없으면 `/login?next=`) · `lib/server/operator.ts` `requireOperator`(`app_role()` 을 세션 클라이언트로 · 요청당 1회 · RPC 에는 `op.userId` 를 넘긴다) · API 는 `apiOperator`(401 · 403 JSON) · 화면은 `(console)` 그룹(아직 `ssr=false` — 화면을 서버 데이터로 바꾸면 지운다 · 그때 데이터를 주는 page load · action 이 각자 `requireOperator`). 계정은 `myradmin@weglow.biz` 하나(docs/deploy.md 운영 콘솔 절) · noindex.
- 권한: 운영자 id 는 서버 세션에서만 정한다(백엔드 원칙 6). RPC 는 service role 만 쓰고, 처리한 사람은 운영자 user id(uuid)로 넘긴다 — 기록에 남는 표시값 `admin:<user id>`(없으면 `script`)는 DB `myr_admin_actor`(0132) 하나가 만든다(TS 에서 만들지 않는다 · check-boundaries (h)).
- **운영 처리 기록(2026-12-02 · 0132)** — 표 `myr_admin_actions`(대상 종류 `product` · `order` · `seller` · `claim` · 대상 id · 동작 · 내용 jsonb · 운영자 · 시각 · service_role 만 · 지우거나 고치지 않는다). 쓰기 RPC 가 **성공한 경로에서만** 같은 트랜잭션으로 `myr_admin_log` 한 줄(거절은 기록하지 않는다). 화면 "처리 이력"은 대상별 읽기 함수(상품 `myr_admin_product_log` — 운영 기록 + 크리에이터 심사 요청 시각)가 오래된 것부터 주고, 글자는 콘솔 순수 모듈이 만든다. 주문 · 크리에이터 · 교환/환불 단계는 이 표에 동작을 더해 쓴다. 0132 이전 처리는 기록이 없다.
- 판정 · 계산은 화면에서 다시 하지 않는다(백엔드 원칙 1) — 금액 · 상태 · 버튼 표시 조건은 아래 RPC 응답 필드를 그대로 쓴다. 크리에이터 콘솔과 같은 판정은 같은 함수를 부른다.
- 셀러리 코드는 복사만(결정 11) — 셀러리 어드민(`apps/admin`)의 패턴을 참고하되 import 하지 않는다. MYR 앱끼리 화면 컴포넌트는 복사하거나 `@sellery/myr-core` 로 옮긴다.
- 민감 정보(연락처 · 계좌 원문 · 사업자번호 원문 · 수취인) 열람은 기록을 남긴다(`sensitive_access_log` 패턴).

### 0-1. 우선순위 · 지금 대신하는 것

| 우선 | 화면(screens.md) | 지금 대신하는 것 | 이유 |
|---|---|---|---|
| **1** | 로그인 · 홈(§2 · §3) | — | 게이트 |
| **1** | 상품 검수(§4) | **콘솔(2026-12-01 · 0129 읽기 · 0130 쓰기)** — 스크립트 `review` · `revisions` · `review-revision` 은 지웠다 · 원장 없는 상품 제조금액 입력은 아직 | 크리에이터가 심사 요청을 시작하면 매일 쓴다 · 반려 의견을 터미널로 쓰기 어렵다 |
| **1** | 크리에이터 초대(§5-1) | **보내기는 콘솔(2026-12-01)** · 목록 · 취소는 아직 `myr-invites.mjs list` · `revoke` | 가입이 초대로만 된다(결정 14) |
| 2 | 주문 · 송장 · 배송 완료 예외(§6) | **콘솔(2026-12-02 · 0133 읽기 · 0134 쓰기)** — 스크립트 `myr-ops.mjs orders` · `ship` · `ship-csv` · `deliver` · `undelivered` 와 샵 `/api/ops/ship` · `/api/ops/deliver` 는 지웠다 · 이벗 발주 · 송장 수집 실패 표시는 0138 · **예외 환불(2026-12-30 · 0145 · 7d)** | 이벗 자동 연동 전까지 발송 처리 · 배송 완료가 찍혀야 정산된다 |
| 2 | 문의(§7-1) | **콘솔(2026-12-04 · 0140)** — 목록 · 상세 · 대행 답변 | 크리에이터 미응답 대비 · **정지된 크리에이터의 문의 · 교환 · 환불은 운영이 답한다**(0137 정지 창 안내 — CS 단계에서 운영 답변 · 처리가 붙어야 실제로 된다) |
| 2 | 파트너팀 톡(§7-2) | **콘솔(2026-12-01 · 0131)** — 스크립트 `myr-talk.mjs` 는 지웠다 | 크리에이터 [문의]가 메일 대신 여기로 온다(0125) · 답장이 터미널에서만 된다 |
| 2 | 크리에이터 관리 · 사업자 정보(§5-2 · §5-3) | **콘솔(2026-12-02 · 0135 읽기 · 0136 확인 완료 · 다시 입력 요청 · 0137 정지 · 복구)** — 스크립트 `myr-creators.mjs settle-*` · `suspend` · `reactivate` 와 크리에이터 콘솔 `/api/ops/settle` 은 지웠다 · 계정 연결은 아직 `account` | 계정 연결 · 정지 · 정산에 필요한 사업자 정보 확인 |
| 2 | 교환 · 환불 운영(§8) | **이벗 회수 신청 · 회수 운송장은 자동(2026-12-04 · 0142 · 7a)** · **화면 · 회수 확인 · 환불 다시 · 운영 대행 승인(2026-12-29 · 0143 · 7b)** · **교환 발주 · 재발송 운송장 · 배송 완료로 교환 완료 · [송장 직접 입력](2026-12-30 · 0144 · 7c — 스크립트 `myr-ops.mjs` 와 샵 `/api/ops/claims` · `/api/ops/prepare` 는 지웠다)** · **예외 환불(2026-12-30 · 0145 · 7d — 주문 상세)** | 회수 확인이 있어야 환불이 나간다 |
| 2 | 판매 상태(§4-4) | **콘솔(0130)** — 일시중지 · 다시 판매(resume) · 판매 종료 · 재고 수정 | 판매 상태는 운영만 바꾼다 |
| 2 | 제조 원장(§10-1) | **콘솔(2026-12-31 · 읽기 0146 · 8a — 목록 · 상세 · 메뉴 배지 · 홈 칩 · 상품 관리 [원장 열기] / 쓰기 0147 · 8b — [제조금액 입력] · [제조 차수 추가] · [정정] · 보류 확정 · 운영 처리 기록)** · 스크립트 `pending` · `mfg` · `mfg-add` · `mfg-deposit` · `mfg-fix` · `confirm-held` 는 지웠다 · 화면에 없는 무효만 `myr-settle.mjs mfg-void` | 원장 없는 상품은 정산이 보류된다 — 매월 1일 전에 채워야 한다 |
| 2 | 지급(§11) | 자동 이체(0127 · 샵 크론) · `myr-settle.mjs retry` · `paid`(예외) · `unpaid` · `hold` · `release` | 평소 지급은 자동 이체라 운영 할 일이 없다 — 운영 조치 필요 · 결과 확인 필요 같은 예외만 토스 대시보드에서 확인하고 `retry`(다시 보내기) · `paid`(예외 기록)로 마무리 · 보류 · 해제 · 계좌 원문은 다루지 않는다(0127) |
| 2 | 세금계산서 수취 확인(§12) | `myr-settle.mjs invoices` · `invoice-ok` · `invoice-return` | 확인해야 지급 가능이 된다(0104) · 터미널에 사업자등록번호 원문이 보인다 |
| 3 | 월 정산(§10-2 · §10-3) | `myr-settle.mjs report` · `run`(크론 실패 때) | 매월 1일 13:00 크론이 계산 · 확정 |
| 3 | 공구 링크(§9) | 없음 | 운영 확인 |
| 4 | 발주 · 배송 · 반품 · 재고 · 설정 | — | 이벗 확정(§9-14) 뒤 |

## 1. 홈(screens §3) — 숫자 출처

| 카드 | 출처 |
|---|---|
| 신규 · 수정 심사 대기 · 가장 오래 기다린 것 | 상품 목록 RPC(새 · §4) 카운트 |
| 재고 0 판매 중 · 품절 | 같은 RPC |
| 이벗 발주 실패 | `myr_app_admin_order_counts` `ebut_fail`(0138 · 발주 · 송장 수집 실패 주문 수 — 판정 `myr_order_ebut_fail`) — 발송 대기 목록 `myr_app_admin_ship_pending`(0069)은 0134 에서 지웠다 |
| 배송 완료 기록 없는 출고 줄 | `myr_app_admin_order_counts`(0133 · 배송 완료 예외 주문 수 · 가장 오래된 발송 날 수) — 홈 칩은 전체 탭으로 연다(일부 줄만 보낸 주문은 결제 완료 탭에 있다) |
| 답변 없는 문의(24시간) | 새 RPC |
| 파트너팀 톡 답할 차례 · 가장 오래 기다린 시간 | `myr_app_admin_partner_threads(true)` 길이 · 응답 `last_message_at`(0125) |
| 새 초대 요청 | `myr_app_admin_invite_list('requested')`(0070) |
| 교환 · 환불 단계별 | ~~`myr_app_admin_claims`(0078)~~ → 0144 에서 지움 · 콘솔 목록 `myr_app_admin_claim_list`(0143) |
| 정산 정보 확인 대기 | `myr_app_admin_creator_counts` `settle_wait`(0135 · 원문 목록 `myr_app_admin_settle_infos` 는 0136 에서 지웠다) |
| 제조금액 미입력 판매 중 상품 · 보류된 정산 | `myr_app_admin_ledger_counts`(0146 · 홈 칩 · 메뉴 배지) · 보류된 정산은 `myr_settlement_held_of`(`myr_mfg_pending` 은 0147 에서 지웠다) |
| 지급 가능 N · 금액 합 | 보낼 지급 건 `myr_payout_send_list`(0127 · 요청 시간에만) — 홈은 카운트 전용 RPC 를 새로(`myr_payout_to_pay` 는 0127 에서 지웠다) |
| 지급 보류 N(이유별) · 지급일 지난 지급 대기 | 지급 목록 읽기 RPC(새 · §11) |
| 세금계산서 확인 대기 · 기한 지남 | `myr_tax_invoice_list(null, 'submitted')`(0104) · 기한 지남은 응답 `overdue` — 홈은 카운트 전용 RPC 를 새로(사업자등록번호 원문이 실린다) |

## 2. 상품 검수(screens §4)

- 목록: **새** `myr_app_admin_products(status, seller, q, limit)` — 크리에이터 콘솔 `myr_app_seller_products`(0071) 행 모양 + `seller` · `revision`(열린 수정본 기준은 `myr_product_open_revision` 하나).
- 신규 심사: `myr_app_admin_review_product(id, 'approve'|'reject', reason, admin, items)` · 의견 상한은 `myr_reject_items`(최대 10개 · 300자) · 섹션 번호는 `lib/product-review.ts` `STEP_SECTION`.
- 수정 심사: `myr_app_admin_review_revision(id, 'approve'|'reject', reason, admin, items)` · 바뀐 섹션은 크리에이터 콘솔 `changedSections`(`lib/product-edit.ts` `SECTION_KEYS`)와 **같은 함수** — `@sellery/myr-core` 로 옮겨 같이 쓴다(운영 스크립트 `revisions` 의 키 단위 비교도 섹션 단위로 맞춘다). 상품이 그사이 판매 종료면 수정본은 canceled(0074) · 반려 · 삭제면 `WRONG_STATUS` · `NOT_FOUND`.
- 판매 상태: `review_product` pause · approve(재개) · end(0082 · 0083) — 운영만 · 열린 수정본 취소.

| 새로 만들 것 | 이유 |
|---|---|
| `myr_app_admin_products(...)` 목록 RPC | 목록 · 탭 카운트 · 크리에이터 필터 |
| `myr_app_admin_product(code)` 상세 RPC — 상품 + 열린 수정본 + 수정 · 반려 이력 | 신규 · 수정 심사 화면 한 번에 |
| 재고 저장 — `review_product` 에 `p_stock` 또는 `myr_app_admin_set_stock(id, stock)` | 승인 때 재고 필수(결정 13 · 지금은 SQL) |
| `changedSections` 를 `@sellery/myr-core` 로 | 크리에이터 "변경됨" 과 운영 "바뀐 섹션" 이 같은 판정 |
| 샵 상세 섹션 컴포넌트 복사(myr-shop `/p/[code]`) | 미리보기를 샵과 같은 모양으로 |
| ~~반려 · 승인 알림 메일~~ — 결정(2026-11-13): 메일 없음 · 크리에이터 콘솔 "심사 결과"에서만 | — |
| ~~운영 판매 종료~~ — 0082 `end` | 판매 종료는 운영만 |

- 없어지는 것: `myr-products.mjs` 의 `review` · `revisions` · `review-revision`(0130 에서 지움) · `list`(`import` · `creators` 는 시드용으로 남길지 그때).
- **쓰기 완료(2026-12-01 · 0130)** — 승인 · 반려(섹션 의견) · 일시중지 · 다시 판매 · 판매 종료 · 수정본 반영 승인/반려 · 재고 수정이 콘솔 버튼에서 서버로.
    - 버튼 표시(콘솔 `console.can`)와 RPC 허용이 같은 함수 `myr_admin_product_can`(review · pause · resume · stock · end) — 그전 승인 RPC 는 상태를 보지 않아 반려된 상품을 바로 승인하거나 판매 중 상품을 반려할 수 있었다(지금은 `WRONG_STATUS`). 다시 판매는 `approve` 대신 `resume`.
    - 승인 `myr_app_admin_review_product(…, p_stock, p_ebut_code, p_mfg_amount)` — 이벗 상품코드를 주면 처음 재고 생략 · 비우면 처음 재고 필수(`STOCK_REQUIRED`) · 재고 한도 `myr_product_stock_max`(99,999 · 거절 `BAD_STOCK` + `max`) · 이벗 코드 형식 `myr_ebut_code_ok`(`BAD_EBUT_CODE`) · 제조금액 필수(`MFG_REQUIRED` — 원장 없이 판매 중이 되면 정산 보류) · 원장 1차를 같은 트랜잭션에서 `myr_mfg_add`(거절이면 승인도 안 됨 · `BAD_AMOUNT`). `p_reviewer` = 세션 운영자 id.
    - ⚠ 이벗 재고 연동 전이라 **이벗 상품코드만으로 승인한 상품은 재고 0 → 샵에서 품절**이고 재고 수정도 잠긴다(`myr_product_stock_locked`). 연동 전에는 처음 재고로 승인하는 게 안전하다(승인 창 안내 문구). 잘못 넣었으면 상품 관리 [이벗 상품코드]에서 비우고 저장하면 지워지고 [재고 수정]이 다시 열린다.
    - 재고 수정 `myr_app_admin_set_stock(id, n)` — 남은 재고를 n 으로(입고 수 = 판매 수량 + n · `myr_product_stock_for_left` · 승인 처음 재고도 같은 함수) · 이벗 코드가 있으면 `STOCK_LOCKED`.
    - 화면 · API: `/api/products/[id]/review` · `/revision` · `/stock` · `/ebut`(운영자 세션 · `apiOperator`) · 입력 형식 · 거절 문구는 `apps/myr-admin/src/lib/product-actions.ts`(순수 · vitest).
    - 이벗 상품코드 입력 · 수정 · 지우기 `myr_app_admin_set_ebut_code(id, code)` — 판매 중 · 일시중지(재고 수정과 같은 `can.stock`) · 비우면 지움 → 재고 수정 잠금 풀림 · 거절 `BAD_EBUT_CODE` · `NO_CHANGE`.
    - **처리 이력(2026-12-02 · 0132)** — 승인(처음 재고 · 이벗 코드 · 제조금액) · 반려(의견 수 · 사유) · 일시중지 · 다시 판매 · 판매 종료 · 수정본 승인/반려 · 재고(전후) · 이벗 코드(전후)를 `myr_admin_actions` 에 기록 · 상세 응답 `log`(크리에이터 심사 요청 · 반려 뒤 다시 요청 · 수정본 요청 시각과 함께) · 재고 · 이벗 코드 RPC 는 `p_admin`(운영자 user id)을 더 받는다. 크리에이터 요청은 상품 `submitted_at`(마지막 요청 하나 — 그 앞 요청은 덮여 보이지 않는다) · 수정본마다 `submitted_at` 에서.
    - 아직: 원장 없는 상품 [제조금액 입력](§10-1).
- **읽기 완료(2026-12-01 · 0129)** — 목록 · 상품 관리 · 신규 심사 · 수정 심사가 실데이터. 쓰기(승인 · 반려 · 일시중지 · 다시 판매 · 판매 종료 · 재고 · 이벗 코드 · 제조금액 입력)는 다음 단계라 버튼은 "다음 단계에서 연결돼요" 안내만.
    - RPC: `myr_app_admin_products(tab)` · `myr_app_admin_product(id)` · `myr_app_admin_product_counts()`(홈 · 메뉴 배지 — 콘솔 레이아웃이 읽어 목 숫자 대신) — 주소는 상품 id(`/products/<uuid>`).
    - 판정은 `myr_admin_product_console`(탭 · 탭 숫자 · 줄 종류 · 기다린 날 · 버튼 · 재고 잠금 · 원장 칸) · `myr_days_since`(지난 날 수) · `myr_product_was_approved`(승인된 적 있는 상품 — 원장 필요 · 재고 표시 · `myr_mfg_pending` 도 이것으로) — 화면 글자는 `apps/myr-admin/src/lib/product-view.ts`. 갚은 비율은 기존 `myr_mfg_repaid_pct`.
    - 바뀐 섹션 `changedSections` → `@sellery/myr-core/product-sections` `changedPayloadSections`(크리에이터 콘솔도 이것을 부른다).
    - 크리에이터 콘솔과 같이 쓰는 판정(0129): 판매 중 품절 `myr_product_sold_out_live`(운영 `console.sold_out_live` · 크리에이터 `console.soldOutLive` — 화면 `isSoldOut` 이 상태로 판정하던 것을 대신) · 심사 N일차 `myr_review_day`(크리에이터 상품 응답 `review_day` — 화면 `reviewDay` 가 날짜로 세던 것을 대신 · 한국 날짜 기준이라 자정 넘은 제출은 하루 일찍 2일차가 된다) · 반려 의견 대체 `rejectItemsOf` · 빈 줄 규칙 `comparablePayload`(둘 다 `@sellery/myr-core`). check-boundaries (h)에 같은 식 4줄(지난 날 수 · 승인된 적 있는 상품 · 판매 중 품절 · 이벗 코드 정리).
    - 아직 없는 것: ~~처리 이력~~(0132 에서 채움) · **연락처**(열람 기록을 붙일 때) · ~~상품 관리 [원장 열기]~~(0146 에서 연결 — `/settle/ledger/<상품>`) · 크리에이터 상세의 상품 표(크리에이터 화면이 아직 목이라 목 상품으로 링크된다).

## 3. 크리에이터(screens §5)

- 초대: `myr_app_admin_invite_create` · `myr_app_admin_invite_list(state, limit)` · `myr_app_admin_invite_revoke`(0070) · 메일은 크리에이터 콘솔 `/api/ops/invites` 와 같은 템플릿.
- **[초대 보내기] 완료(2026-12-01)** — 크리에이터 화면 머리 버튼 → `POST /api/invites`(운영자 세션 `apiOperator`) → `@sellery/myr-core/server/invite` `issueInvite`(크리에이터 콘솔 운영 API 와 같은 함수) · 링크는 크리에이터 콘솔 주소(`PUBLIC_MYR_INFLUENCER_URL` · 없으면 개발 localhost:5179 · 배포 myr-influencer.vercel.app) · `invited_by` = 세션 운영자 이메일 · 보낸 사람 `INVITER`("MYR 파트너팀") · 만료일 표시 `inviteValidity` — 둘 다 `@sellery/myr-core/invite-rules` 로 옮겨 두 콘솔이 같이 쓴다. 같은 이메일로 기다리는 초대가 있으면 서버(0070)대로 새 링크로 다시 보내고 이전 링크를 취소한다(창 안내 "전에 보낸 링크는 이제 쓸 수 없어요").
- 남은 것: 목록 탭(대기 · 가입 완료 · 만료 · 취소 · 요청됨) · 줄 동작([다시 보내기] · [취소]) · 홈 "새 초대 요청" 카드 — 시안이 아직 없다(screens §5-1 "운영에 필요해지면 붙인다"). 그때까지 `myr-invites.mjs list` · `revoke` 와 크리에이터 콘솔 `/api/ops/invites` 를 남긴다.
- **목록 · 상세 읽기 완료(2026-12-02 · 0135 · 작업 순서 5a)** — 목록(탭 전체 · 대기 · 정지 · 상태 칩 · 채널 · 상품 수 · 가입일) · 상세(기본 정보 · 사업자 · 정산 정보 · 토스 지급대행 · 상품 · 활동) · 홈 칩 · 메뉴 배지가 실데이터. 버튼은 서버 `can` 대로 보인다(확인 · 다시 입력 요청은 0136 · 정지 · 복구는 0137).
    - MYR 크리에이터 = `myr_seller_is_creator`(MYR 상품이 있거나 · 초대로 가입했거나 · MYR 사업자 정보를 낸 적이 있다) — `sellers` 는 셀러리와 같이 쓰는 표라 셀러리 인플루언서를 뺀다.
    - 판정: 대기 `myr_admin_creator_waiting`(정지가 아니고 확인 전이거나 토스로 지급 가능 전 `myr_toss_ready`) · 버튼 `myr_admin_creator_can`(5b · 5c RPC 허용도 이것으로) · 사업자 정보는 크리에이터 콘솔과 같은 응답 `myr_settle_info_json`(가림 · 토스 상태 · 크리에이터가 할 일 · 보류 이유) · 상품은 0129 상품 행.
    - 원문 [보기] — 연락처 · 사업자등록번호 · 정산 계좌를 한 칸씩 `myr_app_admin_creator_reveal` · 운영 처리 기록(0132 seller) `view_phone` · `view_biz_no` · `view_account` · 처리 이력에 보인다.
    - 상세 "지급 이력"은 지급 단계(9)에서 · [추가 인증 안내 보내기] · [계정 연결]은 빼 두었다(정해지면).
- **확인 완료 · 다시 입력 요청 완료(2026-12-02 · 0136 · 작업 순서 5b)** — 상세 [확인 완료] · [다시 입력 요청](사유 300자) 창 → `POST /api/creators/[id]/settle`(운영자 세션 · 화면에 띄운 제출 시각 `at`).
    - 확인 완료는 공용 `approveSettleInfo`(승인 때 토스에 반영할 할 일이 있으면 토스에 한 번 반영 뒤 확인 · 실패하면 확인 중 그대로 `TOSS_FAILED`) · 다시 입력 요청은 공용 `adminCheckSettleInfo`.
    - 허용 = 버튼(`myr_admin_creator_can`): 확인 완료는 확인 대기 · **토스 인증 대기는 지급대행 키가 테스트 키일 때만**(`p_toss_test` · 서버 환경값 `tossPayoutsTestMode` — 라이브 키로 바꾸면 버튼 · RPC 둘 다 저절로 꺼진다) · 다시 입력 요청은 확인 대기 · 확인 완료. 아니면 `NOT_PENDING`.
    - 운영 처리 기록(0132 seller) `settle_verify`(결과 상태) · `settle_reject`(사유) — 처리 이력은 운영 기록 한 줄(같은 시각의 자동 줄 `settle_checked` 를 뺀다). 크리에이터가 다시 저장해 확인 시각 · 사유가 비워져도 운영 기록으로 이전 반려가 남는다(0136 이전 스크립트 반려는 남지 않는다).
    - 토스 인증 대기 판정은 이름 붙은 함수 `myr_settle_toss_waiting`(상태 toss) 하나 — `myr_settle_toss_done` 도 이것을 쓴다.
    - "지급 건 N건이 지급 가능으로" 같은 결과 줄은 지급 단계(9)에서.
- **정지 · 복구 완료(2026-12-02 · 0137 · 작업 순서 5c)** — 상세 [정지](사유 300자 · 운영만 봄 · 한 번 더 확인 [정말 정지하기]) · [복구](사유 없음 · 시안대로) 창 → `POST /api/creators/[id]/stop`(운영자 세션) → `myr_app_admin_creator_stop`.
    - 허용 = 버튼(`myr_admin_creator_can` stop · restore · 아니면 `WRONG_STATUS`) · MYR 크리에이터가 아니면 `NOT_FOUND`(`sellers` 를 같이 쓰는 셀러리 인플루언서의 `active` 를 바꾸지 않는다).
    - 효과는 새 판정 없이 `sellers.active` 하나 — 샵 노출 · 장바구니 · 결제(`myr_product_visible`) · 크리에이터 콘솔 `/suspended`(`sellerContext`) · 운영 콘솔 정지 탭.
    - **정지 중에는 [확인 완료] · [다시 입력 요청]이 없다**(2026-12-02 결정 A — 홈 "확인 대기" 숫자 · 대기 탭이 정지를 빼므로 버튼 · RPC 허용 `myr_admin_creator_can` 도 맞춘다 · 확인 대기인 채 정지한 크리에이터의 지급은 복구 → 확인 뒤에 풀린다).
    - 정지 중 CS 는 운영이 답한다(창 안내 그대로 · 2026-12-02 확인) — 배송은 지금 주문 상세 [송장 입력]으로 되고, 고객 문의 답변 · 교환 · 환불 처리는 CS 단계(작업 순서 6 · 7)에서 붙는다. 그 전에는 문의 답변 화면이 없고 교환 · 환불은 `myr-ops.mjs` 스크립트(0143 · 0144 에서 콘솔로 옮기고 스크립트는 지웠다).
    - **정지해도 정산 · 지급은 그대로 나간다**(2026-12-02 결정 — 번 돈 · 막을 땐 지급 단계의 지급 보류) · 이미 들어온 주문의 발송 · 환불도 그대로(운영이 챙긴다).
    - 운영 처리 기록(0132 seller) `stop`(사유) · `restore` · 상세 머리 아래 정지 안내(언제 · 운영 · 사유 — `myr_admin_creator_stop_info` · 0137 이전 스크립트 정지는 "처리 기록이 없어요").
    - 정지 판정은 `myr_seller_stopped` 하나(리뷰 2026-12-02) — `active` 를 직접 읽던 곳을 바꿨다: DB `myr_app_seller_save_product`(0137 다시 정의) · 크리에이터 콘솔 게이트 `sellerContext` · 비밀번호 재설정 · 스크립트 `myr-creators.mjs` · `myr-products.mjs`(TS 는 PostgREST 계산 칸 `stopped:myr_seller_stopped`). 검사: pgTAP 정지 규칙이 `and s.active` 모양도 · check-boundaries (h) 가 `seller.active` · `sellers` select 의 `active` 를 막는다.
    - 알려 둔 것: 같은 `sellers` 행이 셀러리 인플루언서이기도 하면 셀러리 콘솔도 같이 막힌다(같은 `active` · 셀러리 코드는 지울 예정이라 따로 막지 않는다).
- 사업자 · 정산 정보: `myr_app_admin_settle_info_check`(0085 · 0136 다시 정의 · 원문 목록 `myr_app_admin_settle_infos` 는 0136 에서 지웠다 — 원문은 [보기] + 열람 기록으로만) — 화면에 띄운 값의 제출 시각을 같이 보낸다(그사이 바뀌면 `STALE`). 확인 · 반려하면 트리거(`sellers_myr_payout_refresh` · 0102)가 그 크리에이터 지급 건을 다시 정한다.
- 지급 이력: 지급 목록 읽기 RPC(§11 새) 를 크리에이터로 거른 것 + `myr_payout_logs`.
- 새로 만들 것: 크리에이터 목록 · 상세 · 정지 RPC(셀러리 0022~ 파트너 관리 패턴) · 계정 연결(`myr-creators.mjs account` 대체).
- 없어지는 것: `myr-invites.mjs` · 크리에이터 콘솔 `/api/ops/invites`(콘솔 간 `CRON_SECRET` 호출이 필요 없어진다 · **목록 · 취소 화면이 생긴 뒤**) · ~~`myr-creators.mjs` 의 `settle-*`~~(0136 에서 지웠다).

## 4. 주문 · 송장(screens §6)

- **읽기 완료(2026-12-02 · 0133 · 작업 순서 4-1a)** — 목록(탭 · 검색 · 줄 칩) · 상세(송장 상자 · 예외 안내 · 수취인 · 결제 · 처리 이력) · 홈 칩이 실데이터. 쓰기 버튼은 서버 `can` 대로 보이고 누르면 "다음 단계에서 연결돼요"(4-1b).
    - RPC: `myr_app_admin_orders(tab, q)`(탭 숫자는 검색과 관계없이 전체 · 검색은 주문번호 · 주문자 · 상품 · 크리에이터 이름/핸들 · 서버에서) · `myr_app_admin_order(code)`(주소는 주문번호 · 줄은 고객 화면과 같은 `myr_order_item_json` + 운영 칸 → 공용 `shipBoxes`) · `myr_app_admin_order_counts()` · `myr_app_admin_order_recipient(code, admin)`(수취인 원문 [보기] — 0132 운영 처리 기록에 `recipient_view` · 처리 이력에 "수취인 정보 열람").
    - 판정: 탭 `myr_admin_order_tab`(배송 준비 중은 결제 완료 · 부분 환불은 배송 상태 탭 · 입금 기한 지나 취소는 전체 탭만) · 버튼 `myr_admin_order_can`(4-1b 쓰기 RPC 허용도 이것으로) · 예외 `myr_line_deliver_overdue`(직접 입력 송장 발송 5일째 `myr_deliver_manual_days` · 이벗 송장은 자동 완료 기준 `myr_line_auto_delivered` 를 **하루 더** 넘겨도 배송 중 — 18시 수집이 하루 한 번이라) · 이벗 줄 `myr_line_ebut` · 발송 날 수 `myr_days_since` · 가림 `myr_mask_name` · `myr_mask_phone`(0116 교환/환불 응답 안의 같은 식을 꺼냄) · `myr_mask_address`. 0088 `myr_app_admin_undelivered` 는 같은 예외 기준으로 · `p_days` 인자 없앰.
    - 크리에이터가 여럿인 주문은 줄에 "민지 외 1명" · 상세 줄마다 크리에이터. 처리 이력 = 입금 대기 · 결제 · 이벗 발주 · 송장(이벗 수집/직접 입력) · 배송 완료 · 교환/환불 요청 · 환불 + 운영 처리 기록.
    - 성능(원칙 5 · 주문 5만 건 · 줄 6.7만 개 시드 · 롤백): 목록 한 번 0.54~0.64초(탭 판정은 주문마다 한 번 · `myr_admin_order_tab_of` — 처음 짠 것은 40초) · 상세 3ms · 홈 숫자 0.08초(배송 중 줄이 있는 주문만). 주문이 훨씬 많아지면 주문 배송 상태를 칸으로 저장하는 것을 본다.
- **쓰기 완료(2026-12-02 · 0134 · 작업 순서 4-1b)** — 상세 [송장 입력] · [송장 정정] · [배송 완료] 창 → `/api/orders/[code]/ship` · `/deliver`(운영자 세션) → 공용 `shipOrder` · `deliverOrder`(배송 시작 메일).
    - 허용 = 버튼과 같은 `myr_admin_order_can`(송장 입력 · 정정 · 배송 완료 — 그전에는 배송 완료 주문도 정정됐다) · 운영 처리 기록(0132) `ship` · `fix_ship`(이전 송장) · `deliver`(배송일 · 줄 수) — 처리 이력에서는 같은 일을 자동 줄과 겹치지 않게 운영 기록 한 줄로.
    - 배송 준비 중(이벗 발주된) 주문에도 [송장 입력] — 창 안내 "이벗에 이미 발주된 주문이에요 · 이벗 송장이 오면 그 송장으로 바뀌어요"(18시 수집이 덮어쓴다 · 2026-12-02 결정).
    - 배송 완료일 `myr_deliver_date_ok` — 발송일(배송 중 줄의 가장 이른 발송 `myr_order_first_shipped_at` · 한국 날짜) 이후 · 오늘 이전(그전에는 결제일 이후) · 거절 응답에 발송 시각 · 기록 시각은 고른 날 정오와 마지막 발송 시각 중 늦은 것.
    - 지운 것: `myr_app_admin_ship_pending` · `myr_app_admin_undelivered` · 스크립트 `orders` · `ship` · `ship-csv` · `deliver` · `undelivered`(+ plan 함수 · 테스트) · 샵 `/api/ops/ship` · `/api/ops/deliver` · 목 `mock/orders.svelte.ts`. ~~`prepare` · `claims` 와 `MYR_SHOP_URL` 은 교환 · 환불 단계까지 남는다~~ → 0144 에서 지웠다(§6).
    - [송장 입력]과 [송장 정정]은 서버에 방식(`p_mode` ship · fix)을 보낸다 — 입력은 아직 안 보낸 줄만(이미 나간 다른 상자 송장은 그대로 · 주문 칸은 비었을 때만) · 응답 · 배송 시작 메일은 넣은 송장. 0120 은 주문 칸 송장이 있으면 다른 상자 줄까지 덮어썼다(리뷰 재현 · pgTAP 고정).
    - [송장 정정]은 고칠 상자를 고른다(배송 중인 상자만 — 상세 줄 `in_transit` · 이미 받은 상자는 빠지고 서버도 `BOX_DELIVERED` · 하나면 "고칠 송장" 한 줄) — 고른 상자의 송장(`p_from`)을 단 줄만 바뀌고, 그사이 18시 이벗 수집이 그 송장을 바꿨으면 `STALE_BOX`("그사이 이 송장이 바뀌었어요 · 새로고침해 주세요" · 메일 · 기록 없음). 주문 칸(대표 송장)은 판단에 쓰지 않는다 — 고친 상자를 가리켰거나 어느 줄에도 없으면 따라 바뀐다. 주문 칸 기준이던 때는 이벗 수집 뒤 줄과 어긋나 0줄을 고치고도 성공 · 없는 송장으로 메일이 갔다(리뷰 재현 · pgTAP 고정).
    - 한계(2026-12-02 · 그대로 둠): [배송 완료]는 그 주문의 배송 중 상자 전부를 한 날짜로 기록한다 — 상자마다 발송일이 다르면 기록 시각이 마지막 발송 시각으로 밀려 고른 날보다 늦어질 수 있다(달 경계면 정산 달이 바뀐다). 상자별 기록은 필요해지면 그때.
    - 이벗 발주 · 송장 수집 실패는 0138(아래).
- **예외 환불 완료(2026-12-30 · 0145 · 작업 순서 7d)** — 주문 상세 [예외 환불](빨강 옅게 · PC 패널 맨 아래 · 모바일 "관리" 칸) → 창(사유 필수 · 빨간 안내 "교환 · 환불 요청 없이 운영이 바로 환불해요" · 한 번 더 확인 "정말 환불할까요? 결제 수단으로 ₩…이 바로 환불돼요") → `/api/orders/[code]/refund`(운영자 세션).
    - 대상 = 결제 완료 · 배송 중 · 배송 완료 주문에 남은 수량이 있을 때(`myr_admin_order_refund_state` ok — 버튼(상세 응답 `refund.state`)과 RPC 허용이 같은 함수 · 목록 줄의 `can` 에는 넣지 않는다: 목록은 쓰지 않고 줄마다 조회만 는다). 남은 줄 전부를 환불한다 — 줄 · 수량은 고르지 않는다(시안 창에는 사유만).
    - **진행 중인 교환 · 환불 요청(처리 대기 · 진행 중)이 있으면 막는다(2026-12-30 결정)** — 버튼이 잠기고 "요청 보기" 링크(`/cs/<요청>`) · 서버도 `CLAIM_OPEN`. 운영은 교환 · 환불 화면에서 대행 승인 · 반려(0143)로 처리한다. 예전 방침 "경고하고 같이 닫는다"는 버렸다 — 같이 닫으면 이미 신청된 이벗 회수 · 교환 재발송이 남고, 그대로 두면 요청 흐름이 다시 환불하다 3번 실패한다.
    - 돈은 기존 `refundItems` 하나(actor admin · 줄 비움 = 남은 줄 전부 · 다 환불되면 배송비 포함 · 차감 없음). 창의 금액은 상세 응답 `refund.amount` = 같은 `myr_app_refund_precheck` 의 `refund_amount`.
    - 사유 필수 · 200자(`myr_refund_reason_max` — 환불 기록 `myr_app_refund_record` 가 사유를 자르는 길이도 이 함수(0120 의 숫자 200을 옮김 · 결과 같음) · `refundItems` 와 화면은 `REASON_MAX` · 토스 호출 모듈 `tossCancel` 의 200은 토스 API 한도라 따로 둔다) · 한 줄로 정리(`parseExceptionRefundReason`) — 토스 취소 사유 · DB `refund_reason` · 고객 · 크리에이터 환불 메일에 그대로(크리에이터 알림은 환불 메일).
    - 운영 처리 기록 `exception_refund`(실제 돌려준 금액 · 사유 · 운영자) — 처리 이력에서는 같은 금액 · 사유의 토스 취소 줄을 빼고 "예외 환불 · ₩… · 사유" 한 줄.
    - **이벗에 이미 발주된 줄(배송 준비 중)은 환불해도 이벗 주문이 취소되지 않는다** — 이벗에 주문 취소 API 가 없다(바인허브 확인 2026-12-30: 쓰는 API 는 `ordercreatem` · `orderstatus` · `exprtakeback` · `exprtbcancel` · `exprtbstatus` · 재고뿐이고, 관리자 환불은 배송준비중 줄도 이벗 호출 없이 환불한다). 막지 않고 알린다(물류 사고 때 쓰는 버튼이라):
        - 그런 줄 수 = `myr_order_ebut_waiting`(이벗 발주됨 `myr_line_ebut` + 배송 준비 중 `myr_line_preparing` — 이미 배송 중 · 환불된 줄은 세지 않는다). 상세 응답 `refund.ebut_waiting` · 확인 RPC 통과 응답 `ebut_waiting`(환불 직전 값).
        - 0보다 클 때만: 창에 주황 안내 "이벗에 이미 발주된 상품이 N건 있어요 · 환불해도 이벗 주문은 취소되지 않으니 이벗 관리자에서 따로 취소해 주세요" · 성공 알림 끝에 "이벗 관리자에서 발주 N건을 취소해 주세요" · 처리 이력 "… · 이벗 발주된 줄 N건".
        - 운영이 이벗 관리자에서 취소하지 않으면 물건이 나가고, 환불된 줄은 18시 송장 수집 대상이 아니라 우리 쪽에 송장이 남지 않는다. 이벗에 주문 취소 API 가 생기면(이벗 쪽 확인 필요) 자동 취소로 바꾼다.
    - 확인 RPC `myr_app_admin_order_refund_check`(거부 NOT_FOUND · REASON_REQUIRED · BAD_REASON + max · CLAIM_OPEN + 요청 코드 · WRONG_STATUS) → `refundItems` → `myr_app_admin_order_refund_log`. 확인과 환불 사이에 고객이 요청을 여는 틈은 남는다(그대로 둠 · 드묾).

- 송장: `myr_app_admin_ship`(0069) + 배송 시작 메일(`ship.ts` 를 콘솔로 복사) · ~~CSV 형식은 스크립트 `ship-csv` 와 같다~~ — 송장 일괄 입력 화면은 시안 2026-11-26 에서 빠졌다(screens §6-3).
- 배송 완료 예외: 0088 목록 · `myr_app_admin_deliver`(실제 배송일 · 그 주문의 배송중 줄 전부) — ~~자동으로 찍지 않는다(분실 · 반송도 완료가 되므로 · 2026-11-10 결정)~~ → 아래 2026-11-26 결정.
- **배송 완료 판정(2026-11-26 결정 · 바인허브와 같게)** — 매일 18시 송장 수집(`runEbutShipSync`)에서 줄마다:
    - 이벗 응답에 택배사 배송 완료(`exprStatus` '91')가 오면 → 배송 완료.
    - 응답에 완료가 없어도 배송 중으로 발송(`shipped_at`) 10일이 지나면 → 배송 완료(0118 `myr_line_auto_delivered`). 바인허브 `OrderStatusToDeliveringOrDelivered` 와 같은 기준이다(91 또는 배송중 10일).
    - 분실 · 반송도 10일 뒤 완료로 잡힐 수 있다 — 바인허브와 같은 방식으로 받아들인다(2026-11-10 "자동으로 찍지 않는다"를 바꿈).
    - 서버는 지금 이 동작이다(0077 · 0118) — 바꿀 코드는 없다.
    - **수동 기록은 남긴다** — 자동 판정은 이벗에 발주된 줄(`ebut_registered_at` 있음)이 이벗 응답에 올 때만 돈다. 운영이 [송장 입력]으로 직접 넣은 줄 · 이벗 응답에 안 오는 줄(취소 · 삭제 · 송장 없음) · 크론이 안 도는 동안(키 없음 · 장애)은 자동으로 끝나지 않으므로 운영이 택배 조회로 확인하고 `myr_app_admin_deliver` 로 기록한다. 배송 완료 창 안내 문구는 screens §6-4.
    - **콘솔 배송 완료 예외(UI 2026-11-26)** — 하위 화면을 없앴다 — 시안 2026-11-26 부터 주문 목록 줄의 빨간 칩 · 상세 머리 칩 · 송장 칸 위 안내로 보이고, 홈 처리할 일 칩 "배송 완료 예외"는 배송 중 탭을 연다(배송 중 탭 안 필터도 없앰). 기준을 줄 종류로 나눈다: 직접 입력 송장 = 발송 5일째부터 · 이벗 송장 = 10일이 지나도 배송 중일 때만. 서버 0088 `myr_app_admin_undelivered`(지금 모든 줄 5일 · 응답에 `ebut` 있음)의 기준을 이렇게 바꾸는 마이그레이션이 필요하다(기능 단계 · 백엔드).
- 수취인 · 결제 열람은 기록.
- **이벗 발주 · 송장 수집 실패 완료(2026-12-02 · 0138 · 작업 순서 14)** — 11시 발주 · 18시 송장 수집 크론이 주문마다 3번 다 실패하면 실패 기록 `myr_ebut_fails`(종류 prepare · sync · 줄 · 이유 · 시도 수)를 남긴다(`myr_app_ebut_fail_record`).
    - 판정 하나 `myr_order_ebut_fail` — 가장 최근 기록부터 아직 실패한 줄(`myr_ebut_fail_line_open` — 발주: 아직 발주할 줄 `myr_line_prepare_due` · 송장 수집: 아직 배송준비중)이 남은 기록. 홈 "이벗 발주 실패"(시안 이름 · 두 종류를 같이 셈 · 결제 완료 탭으로) · 주문 메뉴 배지 · 목록 줄 칩 · 상세 머리 칩 · 송장 칸 위 빨간 상자(시안 세 줄 · 이유 · 줄마다 상품코드 [복사]) · 처리 이력이 이것을 쓴다.
    - 따로 "해결" 처리가 없다 — 다음 발주 성공 · 다음 송장 수집 조회 성공(송장이 아직 없어도 · 줄 칸 `ebut_checked_at` · `myr_line_ebut_checked_since` — 리뷰 2026-12-04) · [송장 입력] · 환불이면 저절로 풀린다. 배송 중 줄의 송장 수집 실패는 표시하지 않는다(배송 완료 예외가 잡는다).
    - 홈 숫자는 아직 안 나간 줄(`myr_ship_status_unshipped`)이 있고 기록이 있는 주문만 판정한다(리뷰 2026-12-04 — 기록은 지우지 않아 "기록이 있었던 주문"은 계속 늘기 때문 · 지난 실패 10만 건 + 지금 실패 30건에서 1.2~1.4초 → 2~3ms · 결과 같음).
    - 알림(메일 · 슬랙) 없음(2026-12-02 결정). 이유는 오류 종류만(HTTP · status not ok · 시간 초과 · 일부 줄 거절 — 이벗 응답 본문 · 받는 사람 정보는 남기지 않는다).
    - 크론 흐름은 순수 모듈 `@sellery/myr-core/ebut-run`(가짜 이벗 응답으로 vitest — 바인허브 `Http::fake` 와 같은 방식 · 가짜 서버 없음) · 서버 연결 `server/fulfillment`.
    - 송장 수집 실패 상자 문구는 시안이 없어 발주 실패 모양을 따랐다.
    - **이벗 연동을 켤 때(작업 순서 8) 확인할 것(리뷰 2026-12-04 · 0077 부터 있던 흐름 · 바인허브 `OrderStatusToPreparing` 도 같다)** — 이벗이 등록에 성공했는데 바로 뒤 배송준비중 전환(DB)이 실패하거나 응답이 시간 초과되면, 같은 실행 안 · 다음 11시에 같은 줄을 다시 등록한다. ① 이벗이 같은 주문번호(줄 id)를 거절하는지 · 등록된 줄을 고칠 수 있는지 ② 크론이 동시에 두 번 돌 때(바인허브는 `lockForUpdate` 로 막는다 · MYR 은 잠금 없음). 거절하지 않으면 "보내기 전 시도 · 내용 기록 → 다시 보낼 때 이벗 조회 먼저"를 더한다(2026-12-04 결정 — 지금은 바인허브와 같은 수준으로 둔다).
- 없어지는 것: ~~샵 `/api/ops/ship` · `/api/ops/deliver` · 스크립트 발송 명령~~(0134 에서 지움) · ~~남은 `myr-ops.mjs`(`prepare` · `claims` …)와 `.env.example` 의 `MYR_SHOP_URL` 은 교환 · 환불 단계에서~~ → 0144 에서 지웠다(§6).

## 5. 문의(screens §7)

### 고객 문의(screens §7-1)

- 대행 답변: `sender='seller'` · `actor_role='admin'` — 고객에게는 크리에이터 이름으로.
- **완료(2026-12-04 · 0140 · 작업 순서 6)** — CS 관리 > 고객 문의 목록(탭 문의 · 교환 · 환불(승인 전 요청) · N시간 넘은 미답변 · 답변 완료(+ 반려 요청) · 검색 · 요약) · 상세(대화 · 문의 정보 · 대행 답변) · 메뉴 · 하위 화면 배지가 실데이터(`myr_app_admin_inquiries` · `myr_app_admin_inquiry` · `myr_app_admin_cs_counts`).
    - 정해 둔 것(2026-12-04): 48시간 = 교환 · 환불 답변 기한과 같은 설정 하나(`myr_answer_window` · `platform_settings` `myr_claim_answer` 2일 · 화면 글자도 서버 `answer_hours`) · 대행 답변 한도 = 문의 답변 한도 하나(`myr_cs_body_max` 2000자 · 시안 500자 대신) · **답변은 한 번** — 크리에이터 · 운영 모두 답변 대기일 때만(`myr_app_cs_reply` 가 `ANSWERED` 로 거절 · 고객이 다시 물으면 다시 답변 대기).
    - 숫자 RPC 는 답변 대기 문의 · 기다리는 요청만 읽는다(부분 인덱스 `myr_cs_conversations_open_idx` · 기존 `myr_refund_requests_open_idx` · 리뷰 2026-12-04 — 지난 문의 20만 · 요청 5만 건에서 약 450ms → 약 2ms · 결과 같음). 콘솔 레이아웃은 첫 진입 · 새로고침에만 부르고, 고객 문의 목록 · 상세를 열 때 다시 읽는다.
    - 판정: 48시간 넘은 미답변 `myr_cs_overdue` · 요청 기한 지남 `myr_claim_overdue`(요청 기한 칸 `myr_claim_due_json` 도 같은 함수) · 반려 `myr_claim_rejected`. 고객 이름은 가림(`myr_mask_name`).
    - 대행 답변은 크리에이터 답변과 같은 공용 함수 줄기(`answerAdminCs` — 같은 RPC · 같은 고객 답변 메일) · 운영자는 메시지 `actor_user_id`(세션).
    - 요청 줄을 누르면 교환 · 환불 상세로 — 교환 · 환불 운영 단계 전까지는 목 화면이라 "찾을 수 없어요"로 보인다. CS 메뉴 배지의 환불 실패 · 회수 숫자도 그 단계까지 목.

### 파트너팀 톡(screens §7-2 · 0125)

| 화면 동작 | RPC | 거절 코드 · 응답 |
|---|---|---|
| 대화방 목록 · 답할 차례 탭 | `myr_app_admin_partner_threads(p_waiting_only, p_now)` | `[{seller_id, handle, name, seller{id, name, handle, avatar_url, platform}, last_sender, last_preview, last_message_at, waiting, wait_mins, unread}]` — 답할 차례 먼저 · 최근 순 · 메시지 없는 방은 안 나옴(0131 · seller · wait_mins 추가) |
| 대화 열기(운영 읽음) | `myr_app_admin_partner_talk(p_seller, p_mark_read, p_now)` | `NOT_FOUND` · `{seller, messages[{id, sender, body, created_at}], unread, waiting, wait_mins, last_sender}` — 최근 300개 · 메시지가 없는 크리에이터도 연다(0131) |
| 탭 숫자 · 홈 · 메뉴 배지 | `myr_app_admin_partner_counts(p_now)` | `{waiting, total, oldest_wait_mins}` — 목록 RPC 결과를 센다(0131) |
| 답장 | `myr_app_admin_partner_reply(p_seller, p_body, p_admin)` | `NOT_FOUND` · `BAD_BODY{max}`(`myr_partner_body_max`) · `{message}` |

- 판정은 DB 함수가 한다: 답할 차례 `myr_partner_waiting` · 운영 안 읽음 `myr_partner_admin_unread` · 본문 형식 `myr_partner_body_ok`. 화면은 응답 `waiting` · `unread` 를 그대로 쓴다.
- `p_admin` 은 서버 세션의 운영자 user id(지금 스크립트는 `null`).
- 읽음 표시는 방 하나에 운영 공용 `admin_read_at` 하나다(운영자별 읽음 없음).
- 새로 만들 것:

| 새로 만들 것 | 이유 |
|---|---|
| ~~운영용 메시지 JSON(`admin_user_id` → 운영자 이름)~~ — 필요 없음(2026-12-01 · 말풍선은 "MYR 운영팀") | 운영끼리 누가 답했는지 표시 — 지금 `myr_partner_message_json` 은 크리에이터와 같은 모양이라 운영자가 없다(크리에이터에게는 계속 숨긴다) |
| ~~홈 · 메뉴 배지 카운트 RPC(답할 차례 수 · 가장 오래 기다린 시각)~~ — 0131 `myr_app_admin_partner_counts` | 목록 RPC 를 홈에서 통째로 읽지 않게 |
| 크리에이터 상세 [파트너팀 톡 열기] | `myr_app_admin_partner_talk(seller)` 로 메시지 없는 크리에이터에게도 먼저 답장할 수 있다(방은 답장 때 생긴다) |

- 없어지는 것: `packages/db/scripts/myr-talk.mjs` — **0131 에서 지움**.
- **완료(2026-12-01 · 0131)** — 운영 콘솔 `/talk` 목록 · 대화 · 답장 · 홈/메뉴 배지가 실데이터.
    - 기다린 시간은 서버 `wait_mins`(`myr_partner_wait_mins` — 답할 차례일 때만 · 지난 분 `myr_minutes_since`) · 화면은 "N분째 · N시간째 · N일째" 글자만.
    - 운영자 이름 JSON 은 만들지 않았다 — 운영 콘솔은 계정 하나로 쓰고 말풍선은 "MYR 운영팀"(2026-12-01 결정). `admin_user_id` 에는 세션 운영자 id 가 남는다.
    - 화면 글자 · 말풍선 묶음은 `apps/myr-admin/src/lib/talk-view.ts`(순수 · 시각은 Asia/Seoul) · 답장 API `/api/talk/[seller]`.
    - 아직: 크리에이터 상세 [파트너팀 톡 열기]는 크리에이터 화면이 목이라 목 id 로 열린다(크리에이터 화면을 실데이터로 바꿀 때 같이).

## 6. 교환 · 환불(screens §8)

- **콘솔(2026-12-29 · 0143 · 작업 순서 7b)** — 목록(`/cs` · 탭 교환 · 환불 · 회수 확인 필요 · 완료 · 전체 · 검색 · 요약) · 상세(`/cs/<요청>` · 단계 · 물류 대행사 처리 · 타임라인 · 운영 기록) · [승인] [반려](운영 대행) · [택배 조회] [회수 완료] · [회수 다시 신청] · [환불 다시] 실데이터.
    - 지금 상태 `myr_admin_claim_phase`(waiting · pickup · pickup_failed · collect · refund · refund_failed · reship · progress · done · rejected) · 탭 `myr_admin_claim_tabs` · 속한 곳 `myr_admin_claim_home_tab` · 검색 `myr_admin_claim_hit` · 줄 `myr_admin_claim_row` · 목록 `myr_app_admin_claim_list` · 상세 `myr_app_admin_claim`(요청 · 메시지 한도 · 운영 기록) · CS 숫자 `myr_app_admin_cs_counts` 에 회수 확인 필요(그중 환불) · 회수 신청 실패 · 환불 실패.
    - 회수 방법 `myr_claim_pickup_route`(ebut · manual — 회수가 끝난 뒤에도 남는다 · 응답 `pickup.route`) · 회수 상태 `pickup.state`(회수 단계에만) — 화면은 회수가 어디까지 왔는지를 칸(접수 시각 · 운송장)으로 다시 가르지 않는다(check-boundaries (h) 참/거짓 검사까지).
    - 회수 확인 필요(탭 · 배지 · 홈 칩) `myr_claim_collect_ready`(회수 운송장이 나왔거나 직접 회수 주문).
    - **운송장 없이 [회수 완료](2026-12-29 결정)** — 운송장이 나오면 [회수 완료]가 켜지는 건 그대로. 회수 신청이 계속 실패하거나 · 고객이 직접 택배로 보냈거나 · 운송장이 끝내 안 나올 때를 위해 회수 신청 실패 · 운송장 대기 상태에 **[운송장 없이 회수 완료]**(한 번 더 확인 · "물건을 받은 걸 확인했을 때만")를 둔다 — 교환(회수 후 재발송)이 빠져나갈 길이 없던 문제.
        - 판정 `myr_claim_collect_mode`(ready · no_tracking · null) — 상세 응답 `collect_mode` 와 회수 완료 RPC 거절이 같은 함수. 회수 확인 필요 탭에는 넣지 않는다(운송장이 나온 것만).
        - 이벗에 신청을 보내는 중(10분 잠금 `myr_claim_pickup_busy` — 0142 `myr_claim_pickup_startable` 도 이 함수를 쓴다)이면 `BUSY` · 확인(`p_no_tracking`) 없이는 지금처럼 `NO_TRACKING` · `PICKUP_FAILED`.
        - 운영 기록 collected `{"no_tracking": true}` · 타임라인 "회수 완료(운영 확인 · 운송장 없이)".
    - 승인 · 반려 본문은 내부 함수 `myr_claim_decide_apply` 하나 — 크리에이터 `myr_app_claim_decide` 와 운영 `myr_app_admin_claim_decide` 가 같이 부른다 · 처리한 쪽 칸 `decided_role`(seller · admin) · 크리에이터 콘솔 처리 내역에 "운영팀이 처리"(고객 샵에는 표시하지 않는다 — 고객 메일도 크리에이터 처리와 같다).
    - 운영 대행 승인 뒤: 회수 없는 환불은 콘솔이 바로 환불 · 이벗 줄의 회수는 바로 이벗 회수 신청 · 이벗 아닌 줄은 운영이 직접 회수(크리에이터 승인은 그대로 샵 크론).
    - 승인하면 일어나는 일 `myr_claim_approve_next`(refund · pickup · manual · reship) — 승인 응답 `next` · `refund_now` · `pickup_now` 와 승인 창 두 번째 확인 문구(상세 응답 `option_next`) · 승인 뒤 토스트가 같은 함수. 화면이 회수 필요 · 환불 여부를 조합해 다시 고르지 않는다.
    - **환불 실패(2026-12-29 결정)** — 실패할 때마다 `refund_fail_count` +1 · 이유 · 시각(`myr_app_claim_refund_fail`) · 성공하면 0으로(`myr_app_claim_refunded`). 연속 3번(`myr_claim_refund_tries`) 실패면 환불 실패(`myr_claim_refund_failed`) — 샵 크론(`myr_app_claims_refund_due`)이 멈추고 운영 [환불 다시]만.
    - 메시지 한도 300자(`myr_claim_message_max` · 2026-12-29 결정 · 크리에이터 · 운영 같이 · 화면 `CLAIM_MESSAGE_MAX` 는 입력 형식 거울 · 서버 거절 `BAD_MESSAGE` 의 `max`).
    - 운영 처리 기록(`myr_admin_actions` claim): approve(처리 방법) · reject · collected · refund(금액) · refund_fail(이유) · pickup(접수 코드) · pickup_fail(이유 — 대행 승인 직후 · [회수 다시 신청]의 이벗 회수 결과 · `myr_app_claim_pickup_record` 가 `p_admin` 을 받는다) — 운영 콘솔에서 한 것만(크론 결과는 요청 칸에만 · 타임라인은 그 시각에 운영 기록이 있으면 "운영").
- **교환 재발송(2026-12-30 · 0144 · 작업 순서 7c — 아래 5 · 6번)** — 교환 발송은 **요청 칸**(`reship_ebut_at` · `reship_failed_at` · `reship_fail_reason` · `reship_delivered_at` + 기존 `reship_courier` · `reship_tracking_no` · `reshipped_at`)에 남긴다. 0원 교환 주문 줄은 만들지 않는다(정산 · 매출 · 환불 계산을 건드리지 않게 · 이벗 줄 번호 = 요청 id).
    - 교환 발송 상태 `myr_claim_reship_state`(due 발주 예정 · failed 발주 실패 · registered 이벗 발주됨 · shipping 배송 중 — 재발송 단계에만) · 방법 `myr_claim_reship_route`(ebut · manual — 완료 뒤에도 남는다) · 발주할 차례 `myr_claim_reship_pending`(due · failed) · 18시 조회할 것 `myr_claim_reship_ebut_open` · [송장 직접 입력] 허용 `myr_claim_reship_typable`(발주 전이거나 직접 입력한 송장 고치기) · 다음 발주 시각 `myr_prepare_next_run`(평일 11시 — 발주 크론 일정과 같게 · 공휴일은 보지 않는다).
    - **11시 발주**: 발주 크론이 일반 줄 다음에 `myr_app_claim_reship_begin`(결제 · 11시 마감과 관계없이 · 회수 확인 뒤 또는 회수 없는 재발송 승인 뒤 · **고르는 순간 10분 잠금** `reship_started_at` · `myr_claim_reship_busy` — 잠금 시간은 회수 신청 잠금 `myr_claim_pickup_busy` 와 같은 `myr_ebut_lock_wait`) → 이벗 `ordGbn=2` · 결제일 없음 → 성공 `myr_app_claim_reship_registered`(응답 `ids`) · 3번 실패 `myr_app_claim_reship_fail`(이유 · 다음 평일 11시에 다시 — 주문 실패 기록 `myr_ebut_fails` 에는 넣지 않는다) — 기록이 잠금을 푼다.
    - **두 번 나가지 않게(2026-12-30)**: 크론이 이벗에 등록하는 사이 [송장 직접 입력]이 들어오면 이벗도 받고 직접 입력도 남아 새 제품이 두 번 나간다 → 잠긴 동안 직접 입력은 `RESHIP_BUSY`(0142 회수 신청 10분 잠금과 같은 방식 · 크론이 겹쳐 돌아도 한 번). 그래도 이벗이 받은 요청을 기록하지 못하면(기록 응답 `ids` 에 없음) 크론이 요청번호를 `CRITICAL` 로그로 남긴다 — 운영이 이벗 관리자에서 확인.
    - **18시 재발송 운송장 · 배송 완료**: 송장 수집 크론이 `myr_app_claim_reship_sync_candidates` → 이벗 조회 → `myr_app_claim_reship_ship`(새 송장이면 고객 메일 "교환 상품이 출발했어요" · 택배사 '91' 이면 배송 완료) → 끝에 `myr_app_claim_reship_auto_deliver`(발송 10일 `myr_claim_reship_auto_delivered` · 직접 입력 송장도). 배송 완료 = 교환 완료(`reship_delivered_at` → `myr_refund_request_finish`) — 재발송 단계는 `needs_reship and reship_delivered_at is null`(예전엔 송장이 붙으면 완료). 기다리는 날 수는 `myr_auto_deliver_wait`(10일 — 일반 줄 `myr_line_auto_delivered` 도 이 함수 · 결과 불변).
    - **[송장 직접 입력]**(상세 회색 버튼 · 2026-12-30 결정 — 시안 §8 의 "없앰" 대신 §8-2 예외 버튼대로) — `myr_app_admin_claim_reship(code, courier, tracking, p_admin)`: 이벗 발주 전(발주 예정 · 실패)만 · 이벗 발주 뒤 `EBUT_REGISTERED` · 재발송 차례가 아니면 `NOT_READY` · 같은 송장 `already` · 저장하면 배송 중(바로 완료하지 않는다 — 발송 10일 뒤 자동 완료) · 직접 입력한 송장은 [송장 정정]으로 고친다 · 운영 처리 기록 reship. [배송 완료] 버튼은 없다.
    - **재고**: 교환 상품도 실제로 하나 더 나간다 — `myr_product_reship_qty`(이벗 상품은 아직 안 나간 교환만 · 재고를 손으로 넣는 상품은 승인된 교환 전부) 를 `myr_product_left` · `myr_product_stock_for_left` 에 더한다. 0144 이전에 끝난 교환도 들어간다 — 예전에 [재고 수정]으로 이미 줄였다면 한 번 더 빠지지만, push 전 운영 DB 교환 · 환불 요청 0건(직접 재고 상품 교환 0건 · 2026-12-30 확인)이라 그대로 간다. 앞으로는 교환 상품을 보낼 때 [재고 수정]으로 따로 줄이지 않는다.
    - 화면: 지금 상태에 교환 발주 실패 `reship_failed`(빨강 · 교환 탭 · CS 배지 · 홈 칩 · `myr_app_admin_cs_counts.reship_failed` → claims_todo · urgent) · 줄 응답 `reship`(상태 · 방법 · 송장 · 다음 발주 시각) · 상세 `reship_typable` · 요청 응답 `reship` · 물류 칸 "발송 예약 → 이벗 발주됨 → 배송 중 → 배송 완료" · 고객 한 줄(`claimStepText`)은 배송 중 "새 제품이 출발했어요 · 송장" · 완료 "새 제품이 도착했어요" · 처리 내역에 "배송 완료" 줄.
    - 지운 것: 스크립트 `myr-ops.mjs`(남은 `prepare` · `claims` · `collected` · `reship-claim` · `claim-refund`) · 표 · CSV 출력(`lib/myr-ops-plan.mjs` → 인자 파싱만 `lib/myr-script-args.mjs`) · 샵 `/api/ops/claims` · `/api/ops/prepare` · 공용 `prepareManually` · `adminClaims` · RPC `myr_app_admin_claims` · `.env.example` 의 `MYR_SHOP_URL`.
- 목록: ~~`myr_app_admin_claims(open_only)`(0078)~~ → 콘솔 `myr_app_admin_claim_list`(0143) · 단계는 `myr_refund_request_step`.
- 회수 확인 `myr_app_admin_claim_collected` → 바로 환불 · 교환 발송은 크론(0144) · [송장 직접 입력] `myr_app_admin_claim_reship` + 고객 메일 · 환불 다시(크론 10분과 같은 것).
- 운영 승인 · 반려(2026-11-13 결정 — 기한과 관계없이 언제든): 크리에이터용 `myr_app_claim_decide` 는 `p_user` 가 그 상품의 크리에이터여야 한다.
    - 새로 만들 것: `myr_app_admin_claim_decide(code, decision, resolution, message, actor)` — 판정은 같은 함수(`myr_refund_request_options` · `myr_claim_option_blocked` · `myr_claim_option_deduction` · `myr_claim_resolution_refunds` · `myr_claim_resolution_collects` · 0105)를 부르고, 권한 검사 · `decided_by`(운영 표시)만 다르게. 승인 · 반려 본문을 내부 함수 하나로 빼서 둘이 같이 부르게 하는 쪽이 좋다(같은 상태 전이를 두 번 쓰지 않는다).
    - 고객 메일은 크리에이터 처리와 같은 `notifyClaimDecided` · 바로 환불이면 샵 크론이 환불(아래).
    - ~~요청 표에 "운영이 처리" 표시 칸이 필요한지~~ → 0143 `decided_role` · 크리에이터 콘솔 처리 내역에 보인다.
- ~~환불 실행은 샵 서버만~~ → 운영 콘솔에도 `TOSS_SECRET_KEY`(2026-12-04 결정 · 열린 결정 10 · 0143 에서 붙임) — [회수 완료] · [환불 다시] · 대행 승인 바로 환불이 같은 `refundItems` 를 부른다.
- ~~없어지는 것: `myr-ops.mjs` 의 `claims` · `collected` · `reship-claim` · `claim-refund` · 샵 `/api/ops/claims`~~ → 0144 에서 지웠다.
- **만들어야 할 것 — 처리 방법 · 이벗 회수 · 교환 발주(2026-11-26 · UI 는 screens §8 에 먼저 반영 · myr.md E4)**. 처리 방법이 흐름을 정한다 — 회수가 필요하면 회수 → [회수 완료(운영 확인)] → 환불/교환 발송, 회수 없는 재발송은 승인과 동시에 교환 발송(운영 할 일 없음), 회수 없는 환불은 샵 크론이 바로 환불. 흐름은 바인허브와 같다(`weglow-biz/vyneherb` 확인 — 아래 "바인허브" 칸). 지금 MYR 은 회수 신청 · 교환 재발송을 운영이 손으로 한다.
    0. **운영 대행 승인(`myr_app_admin_claim_decide` · 위)과 선택지 응답** — 콘솔 승인 창은 크리에이터 콘솔과 같은 서버 선택지를 받는다: 요청 응답에 처리 방법마다 이름 · 설명 · 회수 필요(`myr_claim_resolution_collects`) · 환불 여부(`myr_claim_resolution_refunds`) · 돌려줄 금액(`refundQuote` · 차감 `myr_claim_option_deduction` · 막힘 `myr_claim_option_blocked`)을 싣는다. 콘솔은 판정을 다시 쓰지 않는다(목도 요청마다 이 값을 들고 있다 · check-boundaries (h)).
        - 승인 뒤 갈 곳도 같은 값으로: 회수 필요 → 1번(회수 신청) · 회수 없는 재발송 → 5번(승인 때 교환 주문 줄) · 회수 없는 환불 → 지금처럼 샵 크론 환불(`retryClaimRefunds`).
        - **문구 맞추기**: `재발송 + 회수`(reship_collect) 설명이 크리에이터 콘솔에는 "새 제품 출고 · 잘못 간 제품은 기사 방문 회수"(동시)로 되어 있는데, 서버 단계(`myr_refund_request_step` — 회수 → 환불 → 재발송)는 회수 확인 뒤 재발송이다. 2026-11-26 흐름(회수 확인 뒤 출고 — 안 돌려받고 새 제품이 나가는 위험을 막는다)에 맞춰 크리에이터 콘솔 설명을 "잘못 간 제품을 회수해 확인한 뒤 새 제품 출고"로 바꾼다 — 0143 에서 바꿈(`resolutionOption`).
    1. **승인 때 이벗 회수 자동 신청** — 크리에이터 승인(`decideClaim`) · 운영 대행 승인(`myr_app_admin_claim_decide` · 위)에서 회수가 필요한 처리 방법(`myr_claim_resolution_collects`)이면 이벗 `exprtakeback`(원 송장 `invcExprNo` · `invcExprMc` 73) → 회수 접수 코드(`rpickCode`) 저장.
        - **진행(2026-12-04 · 0142 · 작업 순서 7a — 1 · 2 · 4 의 서버)**: 요청 칸 `pickup_*`(접수 · 접수 코드 · 실패 · 회수 운송장 · 신청 중 잠금) · 회수 상태 `myr_claim_pickup_state`(manual · due · requested · tracking · failed — 원 줄이 이벗 발송이 아니면 manual = 운영이 직접 회수) · 신청 시작 `myr_app_claim_pickup_begin`(같은 묶음 · 같은 원 송장은 한 번 · 10분 잠금 `myr_claim_pickup_startable`) · 결과 `myr_app_claim_pickup_record` · 회수 운송장 `myr_app_claim_pickup_sync_candidates` · `myr_app_claim_pickup_tracking` · 응답 `pickup`. 샵 크론 `/api/cron/ebut-pickup`(5분 · 크리에이터 승인 뒤 신청 · 실패는 다시 시도하지 않는다) · `/api/cron/ebut-pickup-sync`(매일 10시) · 흐름 `@sellery/myr-core` `ebut-pickup-run`(가짜 이벗 vitest). 운영 대행 승인 직후 · [회수 다시 신청]은 요청 코드로 바로 신청(`requestClaimPickup` — 접수 전(신청할 차례 · 실패)만 · 거부 `NOT_PENDING` · `BUSY`) — 부르는 화면은 7b.
        - 요청 표에 칸: 회수 상태(신청됨 · 운송장 나옴 · 실패) · 회수 접수 코드 · 회수 신청 시각 · 실패 이유 · 회수 택배사 · 회수 운송장 · 운송장 받은 시각.
        - 실패해도 승인은 그대로 두고 "회수 신청 실패"로 남긴다(바인허브는 "신청" 상태로 되돌림) — 콘솔 [회수 다시 신청].
        - 이벗 호출은 샵 서버 한 곳(결정 12) — 크리에이터 콘솔 승인은 샵 운영 API 를 부르거나 승인 뒤 샵 크론이 신청(정할 것).
    2. **[회수 다시 신청]** — 회수 신청이 실패한 요청만 · 같은 `exprtakeback`. 요청 표에 실패 시각 · 이유를 남긴다(콘솔은 "이벗 회수 신청이 실패했어요(시각)" · 이유는 타임라인).
        - 이벗 `exprtakeback` 의 실제 실패 코드 · 메시지는 이벗 확인 필요(바인허브 코드는 예외를 잡아 "신청" 상태로 되돌리기만 하고 이유를 나누지 않는다).
        - 원 송장이 이벗 발송이 아닌 주문(운영 [송장 입력] · 이벗 연동 전)의 회수는 지금은 없는 경우로 본다(2026-11-26) — 생기면 그때 정한다.
    3. **회수 취소** — 요청을 되돌릴 때 이벗 `exprtbcancel`(`rpickCode`). 콘솔 버튼 위치는 그때.
    4. **회수 운송장 받기 · 도착은 운영 확인(2026-11-26 결정 — 바인허브와 같게)**
        - **회수 운송장**: 매일 오전 10시 · 회수 신청됨이고 운송장이 없는 요청만 이벗 `exprtbstatus`(원 송장 `invcExprNo` · `invcExprMc` 73) → 응답 `data[0].invcExprNo` 저장(바인허브 `AssignPickupReturnNumber` 그대로). 요청 표에 회수 택배사 · 회수 운송장 · 받은 시각.
        - **도착은 시스템이 판정하지 않는다** — 운영이 회수 운송장으로 택배 조회를 해서 회수가 끝난 걸 확인하고 콘솔 **[회수 완료(운영 확인)]**를 누른다(= 지금 `myr_app_admin_claim_collected` · 회수 운송장이 있어야 누를 수 있게 서버도 검사). 바인허브도 도착을 추적하지 않고 운영이 [검수]를 누른다.
        - 확인한 것(2026-11-26): 이벗 `exprtbstatus` 응답에 회수 도착 코드가 오는지는 MYR · 바인허브 코드 · 문서에 근거 없음 · 셀러리 스마트택배 키(Vercel `sellery-shop` `SWEETTRACKER_API_KEY`)는 **종료된 키**(code 101 "키 정보를 찾을수 없습니다") — 셀러리 택배 자동 추적(0049)도 지금 동작하지 않을 가능성이 높다(셀러리 쪽 확인 필요).
        - 나중에 자동으로 바꾸려면: 이벗이 도착 상태를 주는지 확인하거나 스마트택배 키를 갱신해 회수 운송장을 추적(택배사 배송 완료 = 물류센터 도착 · 셀러리 `packages/db/src/tracking/sweettracker.ts` 를 `@sellery/myr-core` 로 복사) — 그때 콘솔 "이벗 처리 · 회수" 단계에 "물류센터 도착(자동)"을 더한다.
    5. **교환 발주 — 결제 없이 이벗이 자동 발송 · 송장도 자동(2026-11-26 결정)**
        - **진행(2026-12-30 · 0144 · 7c)** — 위 "교환 재발송" 절. 교환 주문 줄 대신 요청 칸에 남긴다(아래 "교환 주문 줄 만들기"는 설계 때 기록).
        - **교환 주문 줄 만들기**: [회수 완료(운영 확인)] 때 교환이면(회수 없는 "새 제품 재발송" · "교환으로 전환"이면 승인 때) 원 주문 줄을 가리키는 교환 주문 줄을 만든다 — 상품 · 옵션 · 수량은 원 줄 그대로 · **금액 0 · 결제 없음** · 정산 · 매출 · 재고 계산에서 뺄지 넣을지 정한다(재고는 실제로 하나 더 나가므로 넣는 쪽이 맞다). 바인허브는 교환용 하위 주문(`origin_id`)에 줄을 만든다.
        - **11시 발주**: 발주 크론(`runEbutPrepare`)이 교환 주문 줄을 **결제 · 11시 마감 기준과 관계없이** 이벗 `ordercreatem` 에 **`ordGbn=2`**(교환)로 등록 → 줄 배송준비중(바인허브 `OrderStatusToPreparing` — `origin_id` 있으면 `ordGbn` 2 · 교환 주문은 결제와 관계없이 처리). 실패 3번 재시도 · 실패 기록은 일반 발주와 같은 곳(§4 이벗 발주 실패).
        - **18시 재발송 운송장 · 배송 완료로 교환 완료(2026-11-26 결정)**: 송장 수집 크론(`runEbutShipSync`)이 일반 줄과 똑같이 송장을 받아 교환 주문 줄에 붙이고 배송중 → 고객 메일 "교환 상품이 출발했어요"(지금 `notifyClaimReshipped` 문구) · 요청에 재발송 운송장 기록. **요청 완료는 새 제품 배송 완료** — 같은 크론의 택배사 `exprStatus` '91' 또는 발송 10일(0118 `myr_line_auto_delivered`)로 교환 주문 줄이 배송 완료되면 요청도 완료(바인허브도 교환 상품 배송 완료 뒤 [교환 완료]) — 예전 "송장이 붙으면 완료"를 바꿈.
        - 바인허브는 교환 상품이 배송 완료된 뒤 운영이 [교환 완료]를 누른다 — MYR 은 배송 완료가 찍히면 자동 완료(운영 손 없음).
        - 콘솔: 재발송 · 자동 발송(단계) 상세 "교환 발송" 칸(교환 주문 · 이벗 발주 예정/배송준비중 · 송장) · 목록 "11월 18일(수) 오전 11시 교환 발송" / "이벗 발주됨 · 송장 대기"(screens §8).
        - 회수 없는 재발송(파손 · 누액 "새 제품 재발송" · "교환으로 전환")은 **승인 때** 교환 주문 줄을 만든다 — 회수 확인 단계가 없다.
    6. **[송장 직접 입력](예외)** — 이벗이 아닌 곳에서 보낸 교환 · 이벗 재발송 예약을 취소하고 송장 저장 · 고객 메일(지금 `myr_app_admin_claim_reship` 을 예외 경로로) · ~~완료는 그 송장의 배송 완료(택배 조회 또는 운영 확인 — 정할 것)~~ → **발송 10일 뒤 자동 완료(2026-12-30 결정 · 0144)**.
    7. **건수 · 판정** — 회수 신청 실패 수(홈 빨강 칩 · CS 배지 빨강) · 재발송 · 자동 발송(단계)은 운영 할 일에서 뺀다 · 이름 붙은 DB 함수로(백엔드 원칙 1 · pgTAP `_rules` · check-boundaries (h)).
    9. **고객 문의 답변은 한 번(2026-11-27)** — 지금 `myr_app_cs_reply`(0063)는 종료(CLOSED)만 거절하고 답변 완료(ANSWERED) 뒤에도 크리에이터 · 운영 답변을 받아 고객 메일이 또 나간다. 크리에이터 콘솔은 화면에서만 한 번으로 막는다 → 답변 완료 뒤 seller · admin 답변을 거절하는 규칙(거절 코드 예: `ALREADY_ANSWERED` · pgTAP)을 넣는다. 운영 콘솔은 답변 대기 문의에만 대행 답변 · [종료] 버튼은 시안에서 없앴다(서버 `myr_app_cs_close` 는 남아 있음 · 부르는 곳 없음).
    8. **크리에이터 콘솔** — 요청 상세에 회수 상태(이벗 회수 접수 · 회수 운송장)와 교환 발송(발주 예정 · 송장)을 보여 줄지 · 운영 대행 처리 표시("운영팀이 처리")는 위 "운영 승인 · 반려"와 같이.
    - **바인허브(참고)** — 고객 신청은 "신청" 상태만 → 운영이 어드민 [회수신청](또는 대리 등록 때 회수 신청)으로 `exprtakeback` → 매일 10시 회수 운송장 자동 → 운영 [검수] 통과/불통과 → 반품은 운영 [주문취소/반품처리](토스 취소) · 교환은 운영 [교환 승인] → 11시 발주가 `ordGbn=2` 로 자동 → 배송 완료 뒤 운영 [교환 완료]. MYR 은 승인 때 회수 신청을 자동으로 하고, [회수 완료(운영 확인)] 하나가 검수 + 환불(또는 교환 발주 예약)을 같이 한다.

## 7. 공구 링크(screens §9)

- 데이터: `myr_groupbuys`(0086 · 종료 = `closed_at`) · 실적은 `myr_groupbuy_seller_json` 과 같은 기준(`myr_sales_lines` 공구 줄).
- 새로 만들 것: 운영 목록 RPC · 강제 종료 RPC(크리에이터 종료 함수와 따로 · 누가 종료했는지) · 할인율 한도 1~70% 는 0086 이 막는다.
- 화면 위치(2026-11-27 · 시안): 상품 메뉴 안 하위 화면(`/products/groupbuys`) + 공구 링크 상세(`/products/groupbuys/<공구>`) → 운영 목록 RPC 외에 **공구 상세 RPC**(판매 수량 · 판매 금액 · 공구 정보 · 링크 주소 · 버튼 표시 조건)와 상품 목록 응답의 공구 칩 값(진행 중 할인율)이 필요하다. 링크 주소는 서버가 샵 주소(`PUBLIC_MYR_SHOP_URL`) + `/g/<code>` 로 보낸다(크리에이터 콘솔 공구 화면과 같은 값). 시안의 강제 종료 창에는 사유 칸이 없다 — 사유를 남기고 크리에이터에게 알릴지(파트너팀 톡 · 크리에이터 공구 화면)는 열린 결정.

## 8. 정산(screens §10)

- 계산 · 확정은 크론(매월 1일 13:00 · `myr_settlement_run`) — 화면에 [확정] 없음. 수동 실행은 크론 실패 때만(이미 있으면 already · 끝난 달만 · 순서).
- 제조 원장: ~~`myr_mfg_pending` · `myr_mfg_ledger`~~(0147 에서 지움 — 화면이 대신한다) · `myr_mfg_add` · `myr_mfg_deposit` · `myr_mfg_fix`(USED · shortfall · deposit_diff) · `myr_mfg_void`(USED · REFUNDED) · 보류 확정 `myr_settlement_confirm_held`(확정해도 돈은 다음 회차 지급 건 · 0101).
- **제조금액 원장 읽기 완료(2026-12-31 · 0146 · 작업 순서 8a)** — 목록 `/settle`(탭 상환 중 · 상환 완료 · 제조금액 없음 · 전체 · 검색 `?q=` 서버 · 제조금액 없음 탭 주황 띠 · 머리 "다음 정산 …· D-n") · 상세 `/settle/ledger/<상품>`(요약 4칸 · 상계 막대 · 제조 차수 표 · 상계 이력 · 오른쪽 패널) · 정산 메뉴 배지 · 홈 칩 "제조금액 미입력" · 상품 관리 [원장 열기]가 실데이터. 쓰기 버튼([제조금액 입력] · [제조 차수 추가] · [정정])은 8b(0147 · 아래)에서 붙었다.
    - RPC(service_role 만): `myr_app_admin_ledgers(tab, q, now)`(거부 `BAD_TAB` · 탭 숫자는 검색과 관계없이 전체 · 정렬 = 제조금액 없음 → 상환 중(남은 금액 큰 순) → 상환 완료) · `myr_app_admin_ledger(product_id, now)`(거부 `NOT_FOUND` · 줄 + 차수 + 상계 이력 + 보증금 비율 + 다음 정산) · `myr_app_admin_ledger_counts()`(제조금액 없음 건수 — 배지 · 홈 칩).
    - 판정 한 곳: 원장 화면 대상 `myr_product_ledger_shown`(판매 중 · 일시중지 · 원장 있는 판매 종료 — 0147 에서 보류된 정산이 남은 판매 종료까지 넓힘 · 상품 관리 `show_ledger` 도 이것) · 상환 상태 `myr_mfg_repay_state`(none · repay · done) · 탭 `myr_admin_ledger_state` · 차수 상태 `myr_mfg_batch_state`(void · refunded · held · unpaid) · 보류된 정산 `myr_settlement_held_of`(정산월 · 정산금 합 — `myr_mfg_pending` 도 이것) · 상계 이력 `myr_mfg_offsets` · 원장 요약 `myr_admin_ledger_summary`(상품 상세 원장 칸 · 목록 · 상세가 같이) · 다음 정산 `myr_admin_settle_next`(크리에이터 정산 미리보기와 같은 `myr_settlement_next` — 0146 에서 이 함수가 정산 시각 `settle_at` 까지 돌려준다 · `myr_settlement_settle_at` 을 부르는 곳은 여기 하나). 화면 글자는 `apps/myr-admin/src/lib/ledger-view.ts`.
    - 다시 정의(계산 결과 불변): `myr_admin_product_console`(0130 · show_ledger 식 → 함수) · `myr_mfg_pending`(0129 · 보류 묶음 → `myr_settlement_held_of`) · `myr_app_admin_product`(0132 · 원장 칸 → `myr_admin_ledger_summary`) · `myr_app_seller_settlements_of_user`(0116 · 크리에이터 정산 탭 원장 카드 `paid_off` → `myr_mfg_repay_state(p.id) = 'done'` — "다 갚음" 판정의 주인이 하나) · `myr_settlement_next`(0106 · 돌려주는 칸에 `settle_at` 추가 — drop → create) · `myr_settlement_preview`(0116 · `settle_at` 을 그 값으로).
    - 시안과 다른 한 가지: 시안은 보증금 입금 확인 단계가 없다(입력하면 바로 보관 중). DB 에는 스크립트 `mfg-add` 로 만든 "입금 확인 전" 차수가 있을 수 있어, 그런 차수는 환급 칸에 "입금 전"으로 보인다(8b · 0147 부터 입력과 동시에 보관 중으로 기록해 새로 생기지 않는다).
- **제조금액 원장 쓰기 완료(2026-12-31 · 0147 · 작업 순서 8b)** — [제조금액 입력](원장 없는 상품 · 원장 목록 줄 · 상품 관리) · [제조 차수 추가] · [정정](원장 상세)이 실제 저장. 보류된 정산이 있으면 입력 창 버튼이 "보류 확정"이고 같은 트랜잭션에서 확정한다. 처리는 운영 처리 기록(`mfg_add` · `mfg_fix` · `mfg_note`)에 남고 상품 관리 "처리 이력"에 같이 나온다.
    - RPC(service_role 만 · 처리한 운영자는 세션): `myr_app_admin_ledger_add(product_id, amount, note, admin)`(거부 `NOT_FOUND` · `WRONG_STATUS` · `BAD_AMOUNT`(+`min` · `max`) · `BAD_NOTE`(+`max`) → `{ first, seq, amount, deposit, remaining, held:{confirmed,payout}|null }`) · `myr_app_admin_ledger_fix(product_id, seq, amount, note, admin)`(거부 위 넷 + `ALREADY_VOIDED` · `REFUNDED` · `USED`(+`shortfall`) · `SAME` → 금액을 바꿨으면 `kind:'amount'`(`from_seq` · `seq` · `before` · `amount` · `deposit` · `deposit_diff` · `remaining`) · 메모만 바꿨으면 `kind:'note'`). 상세 `myr_app_admin_ledger` 응답에 `can`(add · fix) · `form`(다음 차수 · 원장 없음 여부 · 보류된 정산 · 금액 · 메모 한도 · 보증금 비율 · 다음 정산) · 차수마다 `can_fix`.
    - API: `POST /api/ledgers/[id]/add` · `POST /api/ledgers/[id]/fix` · `GET /api/ledgers/[id]`(입력 창을 열 때 읽는 값 — 원장 목록 · 상품 관리에서). 화면 글자 · 입력 형식은 `lib/ledger-actions.ts` · `lib/ledger-view.ts` `amountModalView` · 창은 `LedgerAmountModal` · `LedgerFixModal`.
    - 판정 한 곳: 금액 범위 `myr_mfg_amount_ok`(₩10,000 ~ ₩5억 · `myr_mfg_amount_min` · `_max` · 상품 승인도 같이) · 메모 한도 `myr_mfg_note_ok`(40자) · 다음 차수 `myr_mfg_next_seq` · 정정을 막는 이유 `myr_mfg_batch_fix_block`(무효 · 보증금 환급) · 정정할 수 있는 차수 `myr_mfg_batch_fixable`(차수 칩 `can_fix` 와 RPC 허용이 같이) · 원장을 쓸 수 있는 상품 `myr_admin_ledger_writable`(삭제되지 않은 원장 화면 대상 — 두 쓰기 RPC 의 `WRONG_STATUS` 검사와 버튼이 같이) · 버튼 `myr_admin_ledger_can`(add = writable · fix = writable + 정정할 수 있는 차수) · 입력 창 값 `myr_admin_ledger_form` · 차수 넣기 + 보증금 보관 중 `myr_admin_mfg_add`(원장 화면과 상품 승인의 원장 1차가 같이).
    - 원장 화면 대상을 넓혔다: `myr_product_ledger_shown` = 판매 중 · 일시중지 · 판매 종료 중 **원장이 있거나 보류된 정산이 있는** 상품(0146 은 "원장 있는 판매 종료"만). 원장 없이 판매 종료됐는데 보류 줄이 남은 상품은 제조금액을 넣어야 보류가 풀리는데, 스크립트(`mfg-add` → `confirm-held`)를 지웠으므로 화면에 나와야 한다 — "제조금액 없음" 탭 · 메뉴 배지 · 홈 칩 · 상품 관리 원장 칸([제조금액 입력])에 같이 나온다. 원장도 보류도 없는 판매 종료 상품은 전처럼 대상이 아니다.
    - 보류 확정 안내 문구: 시안은 "보류된 ○월분 정산금 ₩…은 다음 정산에서 지급돼요"지만 실제로는 방금 넣은 제조금액이 그 정산금에서 먼저 상계된다(정산금 ₩120,000 · 제조금액 ₩400,000 → 지급 ₩0 · 남은 제조금액 ₩280,000). 창은 "…이 확정돼요 · 제조금액을 먼저 상계하고 남은 금액을 다음 정산에서 지급해요"로 안내하고(지급액을 화면에서 계산하지 않는다), 금액은 저장 응답 `held.payout` 으로 알린다.
    - 보증금: 입력과 동시에 "보관 중"(시안 — 입금 확인 단계 없음). 상품 승인의 원장 1차도 같은 함수라 바로 보관 중이 된다(전에는 "입금 전"으로 남았다). 보증금 금액은 화면에서 계산하지 않는다 — 입력 창은 비율만 안내하고, 금액은 저장 응답으로 알린다(상품 승인 창과 같은 방식).
    - 정정: 금액을 바꾸면 잘못된 차수는 지우지 않고 무효로 남기고(무효 사유 "N차로 정정") 새 차수를 넣는다(`myr_mfg_fix` — 사유 인자를 메모로 바꿔 다시 만들었다 · 새 차수 메모는 적은 그대로 · 보증금 보관 상태는 옮긴다). 금액이 같고 메모만 다르면 그 차수의 메모만 고친다. 이미 상계한 금액보다 작게는 못 고친다(`USED` · 모자란 금액 안내). 보증금 차액(`deposit_diff`)은 완료 문구로 알려 주고 운영이 따로 받거나 돌려준다.
    - 다시 정의: `myr_product_ledger_shown`(0146 · 위 대상 넓힘) · `myr_mfg_add`(0099 · 다음 차수 식 → `myr_mfg_next_seq` · 결과 같음) · `myr_app_admin_review_product`(0132 · 원장 1차를 `myr_admin_mfg_add` 로 — 보증금 보관 중) · `myr_app_admin_ledger`(0146 · `can` · `form` · `can_fix` 추가). 지움: `myr_mfg_pending` · `myr_mfg_ledger`(스크립트 전용 읽기).
    - 스크립트 정리: `myr-settle.mjs` 의 `pending` · `mfg` · `mfg-add` · `mfg-deposit` · `mfg-fix` · `confirm-held` 를 지웠다. 화면에 없는 무효는 `mfg-void` 로 남는다.
    - 금액 범위는 운영 콘솔에서 제조금액을 넣는 길 전부에 걸린다: 차수 넣기 `myr_admin_mfg_add`(원장 화면 [제조금액 입력] · [제조 차수 추가] + **상품 승인의 원장 1차**) · 정정 `myr_app_admin_ledger_fix`. 상품 승인도 ₩10,000 미만 · ₩5억 초과는 `BAD_AMOUNT`(+`min` · `max`)로 거절하고 아무것도 바꾸지 않는다(전에는 0 이상이면 받았다). 거절 문구는 `amountRangeMessage`(`lib/product-actions.ts`) 하나.
    - 알아 둘 것: "제조금액 없음(0원)"을 명시하던 스크립트 길(`mfg-add <code> 0`)은 없어졌다 — 정산 모델의 `myr_mfg_add` 는 0 을 받지만 콘솔에서 부를 길이 없다. 스크립트로 만든 "입금 확인 전" 차수가 남아 있으면 입금 확인을 할 화면이 없다(운영 DB 에는 차수가 아직 없다 · 2026-12-31 확인).
    - 목 정리(0147): `SettleAmountModal` · settle 목의 원장 쓰기 흉내(`amountModal` · `createLedger` · `addRound` · `confirmDeposit` · `fixAmount` · `voidRound` …) · 상품 목의 `addLedger` · `ledgerHint` · `fixHint` · `MFG_MIN` 을 지웠다.
    - 목 정리(0146): `lib/mock/settle.svelte.ts` 의 원장 목록 · 상세 흉내 · `lib/mock/products.svelte.ts` 의 원장 상세 흉내를 지웠다(월 정산 화면이 쓰는 부분은 그대로) · `check-boundaries` 의 settle 목 예외 3개도 지웠다. `SettleAmountModal`(제조금액 입력 창)은 8b 에서 `LedgerAmountModal` 로 바꿨다.
- 회차: `myr_settlement_report`(줄 · 지급 건 · 합계 · 0103 에서 지급 완료 칸) · 줄 구분은 크리에이터 정산 탭과 같은 `myr_settlement_card_rows`.
- 새로 만들 것: 회차 줄 단위 읽기 RPC(줄 펼쳐 보기 — 지금 보고는 줄 수만).

## 9. 지급(screens §11) — 0101 ~ 0103

| 화면 동작 | RPC |
|---|---|
| 지급 대기(자동 이체 대상) · 금액 | `myr_payout_payable` · `myr_payout_sendable` · `myr_payout_amount` · 크론 `myr_payout_send_list`(0127) |
| 자동 이체(0127) | 시작 `myr_payout_send_begin`(가드 · 참조 번호 · 멱등 키) · 결과 `myr_payout_send_result` · 매시간 `myr_payout_check_list` · 다시 보내기 `myr_payout_send_retry`(`NOTE_REQUIRED` · `NOT_FAILED` · `ALREADY_PAID`) · 판정 `myr_payout_toss_outcome` · `myr_payout_toss_fail_kind` · `myr_payout_send_window` · `myr_payout_unknown` · `myr_payout_account_fixed` |
| 상태 문구 · 보류 이유 | `myr_payout_status_label` · `myr_payout_hold_label` · `myr_payout_auto_state` |
| 보류 이유 전부(운영 보류 맨 앞) | `myr_payout_hold_reasons`(자동 이유 목록 · 첫 번째가 `myr_payout_hold_reason`) · `myr_payout_holds_json`(`[{code, label}]` — `myr_settlement_report` · 크리에이터 정산 탭 응답 `holds`) (0104) |
| 지급 완료 기록 | `myr_payout_mark_paid(month, handle, amount, paid_on, note, actor)` — 거절 `NOT_FOUND` · `ALREADY_PAID`(paid_on) · `NOT_PAYABLE`(status · hold_label) · `AMOUNT_MISMATCH`(amount) · `BAD_DATE` · `FUTURE_DATE` · `BEFORE_RUN`(run_on) |
| 지급 완료 취소 | `myr_payout_unmark_paid` — `REASON_REQUIRED` · `NOT_PAID` · `PAID_BY_TOSS`(토스가 완료한 건 — 취소하면 다음 자동 이체에 다시 나가 두 번 지급 · 0127 · 운영 예외 기록만 취소할 수 있다) |
| 운영 보류 · 해제 | `myr_payout_hold` · `myr_payout_release` — `NOTE_REQUIRED` · `ALREADY_PAID` · `ALREADY_HELD` · `NOTHING_TO_PAY` · `NOT_MANUAL` |
| 지급 때 계좌 · 이력 | `paid_bank`(가린 값 · `myr_payout_bank_snapshot`) · `myr_payout_logs` |

| 새로 만들 것 | 이유 |
|---|---|
| 화면용 지급 목록 읽기 RPC(가린 계좌 · 탭 카운트 · 크리에이터 필터 · 줄마다 `holds` = `myr_payout_holds_json`) | `myr_payout_to_pay`(0127 에서 지움)는 계좌 원문을 돌려줬다(스크립트용) · 보류 이유가 여러 개일 수 있다 |
| 계좌 원문 열람 RPC(열람 기록) | 원문은 `sellers.bank_info` 에만 · 이체용 내려받기는 없다(0127 — 수동 이체 없음) |
| 일괄 지급 완료 RPC(같은 이체일 · 줄별 결과 · 일부 실패해도 나머지 기록) | 여러 줄 선택 기록 |
| 지급 건 상세 읽기 RPC(담긴 줄 · 이력) | 지급 건 상세 |
| 홈 카운트 RPC(지급 가능 · 보류 이유별 · 지급일 지난 지급 대기) | 홈 카드 |
| 월/핸들 대신 id 로 부르는 래퍼(지금 RPC 는 정산월 · 핸들) | 화면은 지급 건 id 를 가진다 |

- 없어지는 것: `myr-settle.mjs` 의 `retry` · `paid` · `unpaid` · `hold` · `release`(`to-pay` 는 0127 에서 이미 지웠다)(`report` 는 회차 상세로) — 세금계산서 명령은 §10.

## 10. 세금계산서(screens §12) — 작업 순서 7-4 · 0104

- 금액 · 날짜(2026-11-12 세무 답변): 합계 = 상계 뒤 금액(보증금 환급 제외) · 세액 = 합계 ÷ 11 버림 · 공급가액 = 나머지 · 작성일자 = 정산월 말일 · 발행 기한 = 다음 달 10일 — docs/myr.md §9-6.
- 있는 RPC(service_role · 정산월 · 핸들):

| RPC | 거절 코드 | 화면 |
|---|---|---|
| `myr_tax_invoice_list(month?, status?)` — 필요한 지급 건 · 상태 · 합계 · 공급가액 · 세액 · 작성일자 · 기한 · 기한 지남 · 승인번호 · 요청 사유 · 상호 · 사업자등록번호 원문 | — | 세금계산서 목록 |
| `myr_tax_invoice_accept(month, handle, actor)` → 지급 건 상태 · 지급 가능 | `NOT_FOUND` · `ALREADY_PAID` · `ALREADY_ACCEPTED` · `NOT_SUBMITTED` · `AMOUNT_CHANGED`(낸 합계 · 지금 합계) | [수취 확인] |
| `myr_tax_invoice_return(month, handle, note, actor)` | `NOT_FOUND` · `REASON_REQUIRED` · `ALREADY_PAID` · `NOT_SUBMITTED` | [다시 제출 요청] |
| `myr_app_seller_tax_invoice_submit(user, month, no)`(크리에이터 콘솔) | `NOT_FOUND` · `NOT_NEEDED` · `ALREADY_PAID` · `ALREADY_ACCEPTED` · `BAD_NO` · `DUPLICATE_NO` | 참고 |

- 응답 하나(`myr_payout_invoice_json`)를 정산 탭 · 목록 · 회차 보고가 같이 쓴다 — 화면은 금액 · 날짜 · 기한 지남 · 버튼 조건을 다시 계산하지 않는다.
- 어드민 때 새로 만들 것: id 로 부르는 래퍼 · 홈 카운트(확인 대기 · 기한 지남) · 일괄 확인.
- 대체 스크립트: `myr-settle.mjs invoices` · `invoice-ok` · `invoice-return`.
- 역발행이 되면 표 · 흐름이 바뀐다(MYR 발행 · 크리에이터 승인).

## 11. 열린 결정

1. **디자인 시안** — Claude Design 요청서는 docs/myr-admin-screens.md(시안에서 열어 둘 것은 그 문서 §13).
2. **자주 쓰는 반려 의견 문구** — 운영팀 표준 문구(표시 · 광고 기준). 설정 화면 또는 코드 상수.
3. ~~**재고 입력 위치**~~ — 결정(2026-12-01 · 0130): 처음 재고 · 제조금액은 승인 RPC 에 묶고, 이후 재고는 [재고 수정](`myr_app_admin_set_stock`).
4. ~~운영자 강제 판매 종료~~ — 결정(2026-11-09 · 0082): 판매 종료는 운영만.
5. ~~심사 결과 알림~~ — 결정(2026-11-13): 메일 없음 · 크리에이터 콘솔에서만.
6. **수정본 이력 보관** — 반영 · 반려된 수정본을 언제까지 둘지.
7. ~~정산 확정 방식~~ — 결정(2026-11-10): 매월 1일 13:00 크론 자동 확정 · 원장 없는 상품만 보류.
8. ~~재생산~~ — 결정(2026-11-09): 원장에 차수로 쌓는다.
9. **지급 방식** — 결정(2026-11-13): **자동 이체 · 영업일 오후 1시(정산 크론 바로 뒤) · 세금계산서까지 확인된 지급 건부터**. 지급대행 결정(2026-11-18): **토스페이먼츠 지급대행 v2** — 바로지급은 영업일 08~15시만 · 재원은 판매 정산대금(`GET /v2/balances` 지급 가능 안에서만 보냄 · 충전 없음) · 크리에이터마다 토스 셀러 등록 · 본인인증(`POST /v2/sellers` · 웹훅 `seller.changed` · 인증 전이면 지급 보류) · 결과 웹훅 `payout.changed` + 매시간 단건 조회 `GET /v2/payouts/{id}` · 멱등 키 · 요청당 100건 · JWE 암호화(docs/myr-admin-screens.md §5-3 · §11). 남은 것: 토스 실패 코드 → 네 종류 표 · 확인 간격. 본인인증 위치 — 결정(2026-11-18): 크리에이터가 사업자 · 정산 정보를 저장할 때 토스 셀러 등록 → 가입 화면(시안 "MYR Influencer Signup" 토스 단계) · 내 정보에서 인증 · 대표자 휴대폰은 따로 받음 · 법인은 사업자번호로 자동 구분(0121 · docs/myr-admin-screens.md §5-3). 연동 작업 순서는 docs/myr.md "토스 지급대행 작업 순서". 화면 값은 0111(`transfer_*` · 지급 예정 시각 · 크리에이터 상태 문구) — 실패 종류 retry · account · ops · check(크리에이터에게는 운영 쪽 원인을 ops "확인 중"으로). 연동 전까지는 운영이 같은 규칙으로 직접 이체하고 `paid` 로 기록(0103).
10. **교환 · 환불 운영 처리** — ~~대행 조건~~ 결정(2026-11-13): 운영은 처리 대기 요청을 기한과 관계없이 언제든 승인 · 반려(§6). **결정(2026-12-04): 운영 콘솔(Vercel `myr-admin`)에도 `TOSS_SECRET_KEY` 를 넣는다** — [회수 완료] · [환불 다시] · 예외 환불이 `refundItems` 한 함수를 바로 부르고 운영자는 세션에서 정한다(운영 콘솔에는 이미 지급대행 키가 있다). 이벗 회수 신청 = 크리에이터 승인 뒤는 샵 크론(5분) · 운영 대행 승인 · [회수 다시 신청]은 콘솔에서 바로(계정 키 셋) · 교환 주문은 요청 행에 칸(0원 주문 줄을 만들지 않는다) · 같은 묶음 · 같은 원 송장은 회수 한 번 · 회수 취소(`exprtbcancel`)는 시안에 버튼이 없어 이번에 만들지 않는다 · 교환 발주 3번 실패는 주문의 이벗 발주 실패와 같은 표시 · 예외 환불은 진행 중 요청이 있으면 경고하고 같이 닫는다 · 교환 완료 = 새 제품 배송 완료(일반 주문과 같은 `myr_line_auto_delivered` 기준 — 91 또는 발송 10일).
11. ~~공구가 한도~~ — 결정(2026-11-10): 1~70%(0086).
12. **세금계산서** — 역발행 가능 여부(운영 확인 중). ~~발행 금액 · 작성일자~~ — 결정(2026-11-12): 상계 뒤 금액이 합계(보증금 환급 제외) · 작성일자 정산월 말일 · 기한 다음 달 10일(0104).
13. ~~지급 완료 알림~~ — 결정(2026-11-13): 메일 없음 · 크리에이터 콘솔 정산 탭의 "지급 완료" 칩 · 이체한 날만.
14. **지급 완료 취소 권한** — 아무 운영자나 · 기록한 사람 · 관리자만. 잘못 보낸 송금의 회수 절차.
15. **지급 지연 기준** — 지급일에서 며칠 지나면 홈 경고 · 오래된 보류(예: 사업자 정보 3개월 미입력) 안내.
16. **이벗 상품코드 두 개(2026-11-25 이벗 확인)** — 이벗 주문 등록은 **우리 상품코드**(`myr_products.code`)를 그대로 받고, **재고 조회는 이벗 쪽 상품코드**가 필요하다.
    - 지금 0077 발주 함수는 `ebut_goods_code` 가 있으면 그 값을 주문 등록에 보낸다(`coalesce(ebut_goods_code, code)`) — 이 칸에 재고용 이벗 코드를 넣으면 주문 등록이 실패할 수 있다. **주문 등록은 항상 `code` · `ebut_goods_code` 는 재고 조회 전용** — **0130 에서 바꿨다**(`myr_app_admin_prepare_candidates` goods_code = code).
    - 운영 입력: 승인 창에서 이벗 상품코드(선택)를 넣으면 처음 재고 없이 승인 — 재고는 이벗에서 · 비우면 재고를 임의로 직접 넣고, 상품 관리 상세페이지 "이벗 상품코드" 줄에서 등록하면 이벗 연동 재고로 바뀐다(UI 2026-11-25 · screens §4-2 · §4-4). 서버: **0130 에서 승인 RPC 가 이벗 코드 또는 처음 재고 중 하나를 받는다**(이벗 재고 연동 전에는 이벗 코드만으로 승인하면 품절로 보인다).
    - 상품코드는 샵 주소(`/p/<code>`)이자 이벗 주문 코드라 **승인 뒤에는 바꾸지 못하게** 한다.
    - 이벗 발주 실패 원인 판정 · 기록(§4) — 콘솔은 실패한 주문의 줄마다 상품코드를 보여 주고 이벗 관리자에서 그 코드로 찾게 한다. 홈 처리할 일 칩 "이벗 발주 실패"(빨강 → 결제 완료 탭) · 주문 목록 줄 빨간 칩 · 상세 머리 칩과 안내 · 주문 메뉴 배지(실패 수)가 같은 실패 판정 하나를 쓴다(시안 2026-11-26 — "이벗 발주 실패" 탭은 없앰)(UI 2026-11-26 · screens §3 · §6-1).
    - 운영 송장 입력: 송장은 평소 18시 이벗 수집으로 들어오고, 주문 상세(전체 화면 · 시안 2026-11-26) [송장 입력]은 운영이 직접 등록하는 예외 경로다(창 버튼 [송장 저장] · 처리 이력 "송장 입력" · screens §6-2). 서버는 지금 운송장 함수(0069 재정의 · 0077)를 그대로 쓴다.
    - 옵션(맛 · 용량)마다 이벗 상품이 따로면 옵션별 코드가 필요하다(지금은 상품코드 하나 + 옵션 이름을 상품명 뒤에 붙여 보냄) — 이벗에 확인.
    - **재고 연동 방식(2026-11-25 방향 · 바인허브 기준)** — 판매 재고를 이벗 재고에서 계산한다.
        - 공식: **판매 가능 재고 = 이벗 재고 − (결제 완료 수량 + 배송준비중 수량)**. 바인허브 "물류보관 재고"(`EbutStockService` · `.kiro/steering/stock-inventory.md`) = 이벗 `stockstatus` 의 `boptcodeQty` − 진행 중 출고 수량(`requested` · `preparing`)과 같은 기준이다.
            - 결제 완료(`PAID` · 아직 이벗에 안 넘김) = 바인허브 `requested` · 배송준비중(`PREPARING` · 이벗에 넘김 · 출고 전) = 바인허브 `preparing` — 둘 다 뺀다.
            - 배송중 · 배송 완료는 빼지 않는다(출고 때 이벗 재고에서 이미 빠짐).
            - 줄 수량은 환불 · 취소를 뺀 남은 수량(`myr_line_left`)으로 센다. 입금 대기(가상계좌)도 뺀다 — 직접 재고의 판매 수량과 같은 판정 `myr_line_holds_stock`(살아 있는 주문 + 남은 수량 · 2026-12-04 리뷰로 맞춤).
        - **캐시는 이벗 재고 숫자만** — 이벗 `stockstatus` 를 5분 캐시로 가져온다(바인허브 `ebut_stock_data` 와 같음). **빼는 수량은 판정하는 그 순간 DB 에서 바로 센다**. 계산 결과 전체를 5분 캐시하면 그 사이 결제가 안 빠져 재고 0 인데 계속 팔린다 — 금지.
        - 왜 안전한가: 우리 주문 때문에 이벗 재고가 바뀌는 건 출고 때뿐이고, 그 사이 새 결제는 DB 에서 실시간으로 빠진다. 11시 발주로 결제 완료 → 배송준비중이 돼도 둘 다 빼는 대상이라 값이 그대로다(11시 공백 없음).
        - **품절**: 지금처럼 재고가 0 이하면 자동 품절(`myr_product_sold_out` 자리) + 운영이 직접 켜고 끄는 품절도 둔다. 자동 품절 판정 · 샵 표시 · 결제 거절(`SOLD_OUT`)이 **같은 서버 함수 하나**(판매 가능 재고)를 쓴다(백엔드 원칙 1).
        - 어긋나는 경우(대부분 안전한 쪽):
            - 물류센터가 낮에 출고했는데 18시 송장 수집 전 — 이벗 재고는 줄었고 우리 줄은 아직 배송준비중이라 두 번 빠진다 → 실제보다 **적게** 보인다(남은 게 적으면 품절이 일찍 걸릴 수 있음 · 18시 수집 뒤 맞춰짐).
            - 이벗 쪽에서만 줄어든 경우(파손 · 다른 판매처 출고) — 다음 갱신(최대 5분)까지 실제보다 **많게** 보인다 · 유일한 초과 판매 가능 구간이라 드물고 짧다.
            - 이벗 조회 실패 — **마지막으로 성공한 값**을 쓴다. 0 · 빈 값으로 두면 전부 자동 품절이 된다.
            - 이벗 상품코드가 없는 상품 — 이벗 재고를 못 가져오니 운영이 넣은 재고를 쓴다(지금 방식).
        - **이벗에 확인할 것**: 이벗 재고가 **출고(송장) 때** 줄어드는지, **발주 등록 때** 줄어드는지. 등록 때 줄어든다면 배송준비중을 빼면 두 번 빠지므로(11시 뒤 하루 종일 적게 보임) 결제 완료만 뺀다.
        - 재고 부족 알림(바인허브 월 · 수 · 금 10:30 슬랙 · 알림톡)은 두지 않는다.
        - **완료(2026-12-04 · 0139 · 작업 순서 13)** — 샵 크론 `/api/cron/ebut-stock`(5분 · 바인허브 5분 캐시와 같은 역할 · 서버리스라 DB 표 `myr_ebut_stock`) · 판매 가능 재고 `myr_product_left` 한 곳만 바꿨다(이벗 코드가 있으면 이벗 재고 − 안 나간 수량 `myr_product_unshipped_qty` · 못 가져왔으면 0 — 품절 · 이유는 운영 콘솔 재고 칸 "이벗에 없는 코드" · "이벗 재고 확인 전" `myr_ebut_stock_state`).
            - 이벗 상품코드를 넣는 순간(상품 [이벗 상품코드] · 승인) 이벗에 한 번 물어본다(패키지 함수 `checkEbutStockCode` · 운영 콘솔은 재고 조회 키 셋만) — 있으면 "이벗 재고 N개를 가져왔어요" · 없으면 저장하지 않고 "이벗에 없는 상품코드예요 · 코드를 확인해 주세요" · 응답이 없으면 저장하고 "이벗 응답이 늦어지고 있어요 · 5분마다 다시 가져와요" · 키가 없으면 안내 없이 저장(2026-12-04 결정).
            - 운영이 직접 켜고 끄는 품절은 두지 않는다(시안 · 2026-12-04 — 판매를 멈출 땐 [일시중지]).
            - 재고 표는 `myr_ebut_stock` 하나(0141 · 2026-12-04) — 마지막 가져오기 표(`myr_ebut_stock_sync`)는 지웠다. 저장은 빈 목록을 받지 않고 통째로 바꾸므로 재고 표에 줄이 있으면 한 번이라도 가져온 것이다("이벗에 없는 코드" · "확인 전" 구분이 그대로).
        - 바뀌는 것(기능 단계): 지금 판매 재고 = 운영 입력 재고 − 팔린 수량(`myr_product_left` · 0096/0099). 이벗 재고 조회 · 5분 캐시(샵 서버 · 결정 12) · 판매 가능 재고 함수 · 운영 콘솔 재고 수정의 역할(이벗 코드가 없는 상품만)을 함께 정한다. pgTAP `_rules` · check-boundaries (h)에 새 식과 주인 함수를 적는다.

## 12. 운영 전 체크(콘솔과 별개)

- 마이그레이션은 병합 전에 `npx supabase db push --linked`.
- 운영 DB 의 테스트 계정 `*@myr.test` 삭제 또는 비밀번호 교체.
- 승인된 상품 재고 확인(재고 0 이면 샵에서 품절).
- 0101~0103 적용 뒤 `myr-settle.mjs report <최근 달>` 로 지급 건 상태 확인 — 사업자 정보 확인 전인 크리에이터는 지급 보류로 바뀐다(0102).
