// 패키지 경계 검사 — docs/monorepo-migration.md §3.3 (a)~(d). CI: `node scripts/check-boundaries.mjs` (루트 `npm run check:boundaries`).
//
// SvelteKit 은 `*.server.ts` 를 **앱 cwd 안**에서만 서버 전용으로 본다(`@sveltejs/kit/src/exports/vite/index.js` is_internal) —
// 워크스페이스 패키지의 `packages/*/src/server/*.server.ts` 는 검사 대상이 아니다. 이 스크립트가 그 빈틈을 메운다(`import "server-only"` 의 대체 3겹 중 하나).
//
//   (a) apps/*/src 의 브라우저 도달 파일(`.svelte` · `+page.ts` · `+layout.ts` · `src/lib/(server 밖)` 등 — `*.server.ts` · `+server.ts` · `hooks.server.ts` ·
//       `src/lib/server/**` 가 아닌 전부)이 `@sellery/db/server/*` · `@sellery/payments/server/*` · `$lib/server/*` · 상대 `*.server` 모듈을 import → 실패
//   (b) apps/shop · apps/influencer 의 `(demo)` 밖 파일(서버 파일 포함)이 `@sellery/core` 를 bare 로, 또는
//       `@sellery/core/{state.svelte,actions,seed,storage,ui.svelte,helpers}` 를 import → 실패.  admin(ssr=false 데모)은 허용.
//       shop 은 S2(SSR 전환), influencer 는 S5(콘솔 이식), brand 는 브랜드 콘솔 1단계부터 **error** — 데모 화면은 `routes/(demo)/**` 안에서만 허용(allowlist, 결정 C).
//   (c) packages/{db,payments}/src 의 `.server.ts` 가 아닌 파일이 `server/` 모듈을 import → 실패 (테스트 파일 포함 — 순수 규칙만 테스트한다)
//   (d) packages/ui/src/site/** 가 `@sellery/core` 를 bare 로 import → 실패 (폴더가 아직 없으면 건너뛴다)
//   (e) 서버 파일(`*.server.ts` · `+server.ts` · `src/lib/server/**`)이 `@sellery/db/browser` 를 import → 실패 (브라우저 클라이언트는 브라우저에서만)
//   (f) MYR 앱 · `@sellery/myr-core` 가 셀러리 패키지(`@sellery/{db,payments,core,ui}`)를 import → 실패 · (g) `@sellery/myr-core` 가 SvelteKit 별칭을 import → 실패
//   (h) MYR 코드(`apps/myr*/src` · `packages/myr-core/src` · 테스트 제외)가 **서버 판정 식을 다시 쓰면** 실패 — 백엔드 원칙 1 · 2(CLAUDE.md).
//       줄의 남은 수량 · 살아 있는 줄 · 금액 − 환불 · 단가 × 수량 · 주문/요청/상품 상태 묶음 · 요청 사유 규칙 · 품절 · 할인율 범위 · 판매가 상한은 DB 함수 하나가 정하고(0097~0099),
//       화면 · 서버 TS 는 그 값을 응답에서 읽는다. 아래 MYR_MIRROR_RULES 의 식이 나오면 "서버 값을 쓰라"는 안내와 함께 막는다.
//       DB 함수끼리 같은 식을 다시 쓰는 것은 pgTAP `supabase/tests/myr_single_source.test.sql` 이 막는다(짝).
//
// 의존성 0 · Node 22. 위반은 `파일:줄 — 사유` 로 출력, error 가 하나라도 있으면 exit 1.

import { readdirSync, readFileSync, statSync, existsSync } from "node:fs";
import { dirname, join, relative, resolve, sep } from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "..");

/** 규칙 (b) 의 강제 수준 — 앱별. 'error' 로 바꾸는 시점은 위 주석. */
const DEMO_RULE = {
  shop: "error", // S2(shop SSR 전환)에서 error 로 올림 — shop 은 @sellery/core/{constants,util,icons,types} 만
  influencer: "error", // S5(콘솔 이식)에서 error 로 올림 — 데모 상태는 routes/(demo)/** 에서만
  brand: "error", // 브랜드 콘솔 1단계(docs/brand-console-plan.md §2)에서 error 로 올림 — 데모 상태는 routes/(demo)/** 에서만
};

const DEMO_CORE_SUBPATHS = ["state.svelte", "actions", "seed", "storage", "ui.svelte", "helpers"];
const SKIP_DIRS = new Set(["node_modules", ".svelte-kit", ".vercel", "static", "build", "dist", ".git"]);
const SRC_EXT = /\.(ts|js|mjs|svelte)$/;

function walk(dir, out = []) {
  if (!existsSync(dir)) return out;
  for (const name of readdirSync(dir)) {
    if (SKIP_DIRS.has(name)) continue;
    const p = join(dir, name);
    const st = statSync(p);
    if (st.isDirectory()) walk(p, out);
    else if (SRC_EXT.test(name)) out.push(p);
  }
  return out;
}

/** import / export-from / dynamic import 의 specifier 와 줄 번호 */
function importsOf(file) {
  const text = readFileSync(file, "utf8");
  const out = [];
  const re =
    /(?:^|[^\w$.])(?:import|export)\s*(?:type\s+)?(?:[\w$*{}\s,]*?\s*from\s*)?["']([^"']+)["']|(?:^|[^\w$.])import\s*\(\s*["']([^"']+)["']\s*\)/gm;
  let m;
  while ((m = re.exec(text))) {
    const spec = m[1] ?? m[2];
    if (!spec) continue;
    const line = text.slice(0, m.index).split("\n").length;
    out.push({ spec, line });
  }
  return out;
}

const rel = (p) => relative(ROOT, p).split(sep).join("/");

const isServerFile = (r) =>
  /\.server\.(ts|js)$/.test(r) || /\/\+server\.(ts|js)$/.test(r) || /\/src\/lib\/server\//.test(r) || /\/src\/hooks\.server\.(ts|js)$/.test(r);

const isServerImport = (spec) =>
  spec.startsWith("@sellery/db/server/") ||
  spec.startsWith("@sellery/payments/server/") ||
  spec.startsWith("@sellery/myr-core/server/") ||
  spec.startsWith("$lib/server/") ||
  /^\.{1,2}\/.*\.server(\.(ts|js))?$/.test(spec);

const isDemoCoreImport = (spec) =>
  spec === "@sellery/core" || DEMO_CORE_SUBPATHS.some((s) => spec === `@sellery/core/${s}` || spec === `@sellery/core/${s}.ts`);

const isMyrApp = (app) => app === "myr" || app.startsWith("myr-");
const isSelleryPackageImport = (spec) => /^@sellery\/(db|payments|core|ui)(\/|$)/.test(spec);

const errors = [];
const warnings = [];
const report = (level, file, line, why) => (level === "error" ? errors : warnings).push(`${rel(file)}:${line} — ${why}`);

// ---------- apps/* ----------
const appsDir = join(ROOT, "apps");
for (const app of existsSync(appsDir) ? readdirSync(appsDir) : []) {
  const srcDir = join(appsDir, app, "src");
  for (const file of walk(srcDir)) {
    const r = rel(file);
    const server = isServerFile(r);
    const inDemoGroup = /\/routes\/\(demo\)\//.test(r);
    for (const { spec, line } of importsOf(file)) {
      // (a) 브라우저 도달 파일의 서버 모듈 import
      if (!server && isServerImport(spec)) {
        report("error", file, line, `(a) 브라우저 도달 파일이 서버 전용 모듈을 import: '${spec}' — +*.server.ts 또는 $lib/server 배럴에서만`);
      }
      // (f) MYR 앱의 셀러리 패키지 import
      if (isMyrApp(app) && isSelleryPackageImport(spec)) {
        report("error", file, line, `(f) MYR 앱이 셀러리 패키지를 import: '${spec}' — 필요한 코드는 @sellery/myr-core 로 복사한다(docs/myr.md 결정 11)`);
      }
      // (e) 서버 파일의 브라우저 클라이언트 import
      if (server && spec === "@sellery/db/browser") {
        report("error", file, line, `(e) 서버 파일이 '@sellery/db/browser' 를 import — 서버는 event.locals.supabase 를 쓴다`);
      }
      // (b) shop · influencer 의 데모 상태 import
      const level = DEMO_RULE[app];
      if (level && !inDemoGroup && isDemoCoreImport(spec)) {
        report(
          level,
          file,
          line,
          `(b) ${app} 이 @sellery/core 데모 상태를 import: '${spec}' — SSR 앱은 @sellery/core/{constants,util,icons,types} 만 (데모 화면은 routes/(demo)/** 안에서만)`,
        );
      }
    }
  }
}

// ---------- packages/db · packages/payments · packages/myr-core ----------
for (const pkg of ["db", "payments", "myr-core"]) {
  const srcDir = join(ROOT, "packages", pkg, "src");
  for (const file of walk(srcDir)) {
    const r = rel(file);
    if (/\.server\.ts$/.test(r)) continue;
    for (const { spec, line } of importsOf(file)) {
      const relServer = /^\.{1,2}\/(.*\/)?server\//.test(spec) || /^\.{1,2}\/.*\.server$/.test(spec);
      if (relServer || spec.startsWith("@sellery/db/server/") || spec.startsWith("@sellery/payments/server/") || spec.startsWith("@sellery/myr-core/server/")) {
        report("error", file, line, `(c) 순수 파일이 서버 모듈을 import: '${spec}' — 서버 의존은 *.server.ts 에만`);
      }
    }
  }
}

// ---------- packages/myr-core (f · g) — 서버 파일 포함 전부 ----------
for (const file of walk(join(ROOT, "packages", "myr-core", "src"))) {
  for (const { spec, line } of importsOf(file)) {
    if (isSelleryPackageImport(spec)) {
      report("error", file, line, `(f) @sellery/myr-core 가 셀러리 패키지를 import: '${spec}' — 복사만(docs/myr.md 결정 11)`);
    }
    if (/^\$(env|app|lib)(\/|$)/.test(spec)) {
      report("error", file, line, `(g) @sellery/myr-core 가 SvelteKit 별칭을 import: '${spec}' — 설정은 configureMyrCore 로 주입한다`);
    }
  }
}

// ---------- (h) MYR — 서버 판정 식을 화면 · TS 에서 다시 쓰지 않는다 ----------
// 식 하나 = 규칙 하나. allow 는 그 식이 "형식(서버가 보내는 값의 종류)"으로만 쓰이는 파일. 새 예외를 넣기 전에 서버 응답에 값을 더하는 쪽을 먼저 본다.
const MYR_MIRROR_RULES = [
  { re: /\bseller\??\.active\b|\.from\(['"]sellers['"]\)\.select\(['"][^'"]*(^|[\s,(])active\b/, why: "크리에이터 정지를 sellers.active 로 다시 판정 — 서버 판정 myr_seller_stopped 를 계산 칸(stopped:myr_seller_stopped)으로 읽는다" },
  { re: /\bqty\s*-\s*[\w.]*refunded_?[qQ]ty\b|\brefunded_?[qQ]ty\s*\+\s*[\w.]+\s*(>=|>|<=|<)\s*[\w.]*\bqty\b/, why: "줄의 남은 수량(수량 − 환불 수량 · 환불 수량 + n ≥ 수량 모양도)을 다시 계산 — 서버 값 leftQty(myr_line_left)를 쓴다" },
  { re: /['"]CANCELED['"]\s*&&[^\n]*\bleftQty\b|\bleftQty\s*(>|<=|===)\s*0\b/, why: "살아 있는 줄을 다시 판정 — 서버 값 live(myr_line_live)를 쓴다" },
  { re: /\b[aA]mount\s*-\s*[\w.]*refund_?[aA]mount\b|\brefund_?[aA]mount\s*\+[^;\n]*<=\s*[\w.]*\b[aA]mount\b/, why: "금액 − 환불(환불 + n ≤ 금액 모양도)을 다시 계산 — 서버 값(netAmount · amounts.net · myr_line_net · myr_order_net)을 쓴다" },
  { re: /\b[uU]nit_?[pP]rice\s*\*|\*\s*[\w.]*[uU]nit_?[pP]rice\b/, why: "단가 × 수량을 다시 계산 — 서버 값(줄 amount · leftAmount · 예상 금액 lines · myr_line_amount)을 쓴다" },
  { re: /\bgoods\s*\+\s*[\w.]*shippingBack\b|\bshippingBack\s*\+\s*[\w.]*goods\b/, why: "결제 금액(상품 + 배송비)을 다시 계산 — 서버 값 paid 를 쓴다" },
  { re: /['"]PAID['"]\s*(,|\|\|)[^\n]*['"]PARTIAL_REFUNDED['"]/, why: "주문 상태 묶음을 다시 씀 — 서버 값(alive · claimStatus) 또는 DB 함수(myr_order_status_*)를 쓴다" },
  {
    re: /===\s*['"]pending['"]\s*\|\|[^\n]*===\s*['"]progress['"]|\[\s*['"]pending['"]\s*,\s*['"]progress['"]\s*\]/,
    why: "열린 요청 상태 묶음을 다시 씀 — 서버 값 open(myr_claim_status_open)을 쓴다",
    allow: ["packages/myr-core/src/order-view.ts"], // OPEN_CLAIM_STATUSES — 서버가 보내는 값의 형식(타입 가드)
  },
  {
    re: /===\s*['"](listed|live)['"]\s*\|\|[^\n]*===\s*['"]paused['"]|===\s*['"]draft['"]\s*\|\|[^\n]*===\s*['"]rejected['"]/,
    why: "상품 상태 묶음을 다시 씀 — 서버 값 approved · editable(myr_product_status_*)을 쓴다",
    // 운영 콘솔 UI 단계의 서버 흉내(목) — 상품 판정 approved 한 줄. 기능 단계에서 RPC 로 바뀌면 이 파일과 예외를 지운다(원장 화면 쪽 예외는 0146 에서 지웠다)
    allow: ["apps/myr-admin/src/lib/mock/products.svelte.ts"],
  },
  {
    re: /(===|!==)\s*['"](단순 변심|파손 · 누액|오배송)['"]/,
    why: "요청 사유 규칙(요청 종류 · 사진 필수 · 기한 적용)을 다시 씀 — 서버 값 ClaimFormRules(myr_app_claim_form_rules)를 쓴다",
  },
  {
    re: /\brefunded_?[qQ]ty\s*>\s*0\b/,
    why: "줄에 환불이 있었는지 다시 판정 — 서버 값 hasRefund(myr_line_has_refund · lineHasRefund)를 쓴다",
  },
  {
    re: /\bstock(Left)?\s*(<=|<|===)\s*[01]\b/,
    why: "품절을 다시 판정 — 서버 값 soldOut(myr_product_sold_out)을 쓴다",
    // 운영 콘솔 UI 단계의 서버 흉내(목) — 판정 함수 soldOut 한 줄. 기능 단계에서 RPC 로 바뀌면 이 파일과 예외를 지운다
    allow: ["apps/myr-admin/src/lib/mock/products.svelte.ts"],
  },
  { re: /\bGB_PCT_(MIN|MAX)\b|\b10_?000_?000\b/, why: "공구 할인율 범위 · 판매가 상한 숫자를 화면에 둠 — 서버 값(pctRange · 거절 응답 max)을 쓴다" },
  { re: /\bsales\s*-\s*[\w.]*refund_?[aA]dj\b/, why: "순매출(판매 − 정산 뒤 환불)을 다시 계산 — 서버 값 netSales(myr_settlement_net_sales)를 쓴다" },
  { re: /\bsettle\s*-\s*[\w.]*offset\b/, why: "줄 지급액(정산금 − 상계 + 보증금 환급)을 다시 계산 — 서버 값 payout(myr_settlement_row_payout)을 쓴다" },
  { re: /\bdepositPaid\s*-\s*[\w.]*depositRefunded\b/, why: "맡긴 보증금을 다시 계산 — 서버 값 depositHeld 를 쓴다" },
  {
    re: /\.reduce\([^\n]*\.(remaining|depositPaid|depositHeld|depositTotal|nextOffset|offset|payout|netSales)\b/,
    why: "정산 합계를 화면에서 더함 — 서버 값(ledgerTotal · 달 total · 지급 건 금액 myr_payout_amount)을 쓴다",
  },
  { re: /\bremaining\s*===?\s*0\b/, why: "상환 완료를 다시 판정 — 서버 값 paidOff(myr_mfg_paid_off)를 쓴다" },
  { re: /\bdeposit(Held|Unpaid|Refunded)\s*(===?|!==|>|<=)\s*0\b/, why: "보증금 상태를 다시 판정 — 서버 값 depositState(myr_mfg_deposits)를 쓴다" },
  { re: /\breleasedIn\s*\|\||\|\|\s*[\w.]*nextPayout\b/, why: "이 달 합계에서 빠진 줄을 다시 판정 — 서버 값 counted(myr_settlement_card_rows)를 쓴다" },
  { re: /\.some\([^\n]*\.hasLedger\b/, why: "보류 해제 예정을 다시 판정 — 서버 값 releasable(myr_settlement_row_releasable)을 쓴다" },
  {
    re: /\boffset\s*\/\s*[\w.]*total\b/,
    why: "제조금액 갚은 비율을 화면에서 계산 — 서버 값 repaidPct(myr_mfg_repaid_pct · 0103)를 쓴다",
  },
  { re: /\bkind\s*===\s*['"]refund_adj['"]\s*\?\s*0\b/, why: "정산 뒤 환불 줄의 환불액을 화면에서 다시 정함 — 서버 값 refund_snapshot 을 그대로 쓰고 문구만 kind 로 고른다" },
  { re: /['"]\*\*\*\*['"]\s*\+/, why: "계좌번호를 화면에서 가림 — 서버 값 account_masked(myr_mask_account)를 쓴다" },
  { re: /\bpayout_?[sS]tatus\s*(===|!==)\s*['"]paid['"]/, why: "지급 완료를 다시 판정 — 서버 값 payoutLabel · paidOn(myr_payout_is_paid · 0103)을 쓴다" },
  { re: /\bsettleStatus\s*(===|!==)\s*['"]verified['"]/, why: "지급 보류 여부를 사업자 정보 상태로 다시 판정 — 서버 값 nextHold · hold(myr_seller_hold_reason · 0102)를 쓴다" },
  { re: /\bsettle_status\s*(===|!==)\s*['"]verified['"]/, why: "지급 보류 여부를 사업자 정보 상태로 다시 판정 — 서버 값 hold_reason · payable(0102)을 쓴다" },
  { re: /Date\.UTC\([^)\n]*,\s*1\s*,\s*4\s*[,)]/, why: "정산 지급 시각(다음 달 1일 오후 1시)을 화면에서 계산 — 서버 값 payAt · settleAt(myr_settlement_pay_at)을 쓴다" },
  // 교환·환불 요청 처리 방법(0105)
  //   'refund' · 'reship' 은 요청 종류 · 단계 · 운영 동작 이름과 겹쳐 잡지 않는다 — 'partial' 은 처리 방법에만 쓰는 값
  { re: /(===|!==)\s*['"]partial['"]/, why: "처리 방법으로 차감 여부를 다시 판정 — 서버 값 optionDeductions(myr_claim_option_deduction · myr_claim_option_blocked · 0105)를 쓴다" },
  // 환불 금액(0105) — 차감 뒤 금액 · 차감 가능 · 토스 전액 취소 · 입금 전 0원은 precheck 응답(refundAmount · cancelFull)
  { re: /\b(amount|paid)\s*-\s*[\w.]*deduction\b/, why: "차감 뒤 환불 금액을 다시 계산 — 서버 값 refundAmount(precheck refund_amount · myr_refund_after_deduction · 0105)를 쓴다" },
  { re: /\bdeduction\s*<=?\s*[\w.]*(amount|paid)\b/, why: "차감할 수 있는지 다시 판정 — 서버가 거절한다(DEDUCTION_TOO_BIG · myr_deduction_fits · 0105)" },
  { re: /\bfull\s*&&\s*!\s*[\w.]*deduction\b/, why: "토스 전액 취소 여부를 다시 판정 — 서버 값 cancelFull(myr_refund_cancel_full · 0105)을 쓴다" },
  { re: /\bdeposit\)\s*return\s*\{\s*amount:\s*0\b/, why: "입금 전 취소 금액을 다시 정함 — 서버 값 refundAmount(precheck · 0105)를 쓴다" },
  { re: /\bclaimQuote\([^)]*returnFee\b/, why: "처리 방법별 예상 금액의 차감액을 왕복 배송비로 다시 정함 — 서버 값 optionDeductions(0105)를 쓴다" },
  // 전체 환불(0108) — 줄 상태로 주문 전체 환불을 판정하지 않는다(남은 수량 기준 · 서버 주문 상태)
  { re: /\.every\([^\n]*['"](REFUNDED|CANCELED)['"]/, why: "줄 상태로 주문 전체 환불을 다시 판정 — 서버 주문 상태(myr_order_refund_status · 남은 수량 기준 · 0108)를 쓴다" },
  // 정산할 달(0106)
  { re: /\b(m|month|mon)\s*===\s*0\s*\?\s*12\b|\bpreviousSettlementMonth\b/, why: "정산할 달(지난달)을 TS 에서 계산 — 서버 값 myr_settlement_due(0106 · 마지막 회차 다음 달 · 실패 따라잡기)를 쓴다" },
  // 세금계산서(0104)
  { re: /\/\s*1\.1\b|\/\s*11\b|\bsupply\s*\*\s*0\.1\b|\*\s*10\s*\/\s*11\b/, why: "세금계산서 공급가액 · 세액을 화면에서 나눔 — 서버 값 supply · tax(myr_tax_invoice_amounts · 0104)를 쓴다" },
  { re: /\bsupply\s*\+\s*[\w.]*tax\b|\btax\s*\+\s*[\w.]*supply\b/, why: "세금계산서 합계를 화면에서 더함 — 서버 값 total(myr_payout_invoice_total · 0104)을 쓴다" },
  { re: /\b(payout|amount)\s*-\s*[\w.]*depositRefund\b/, why: "세금계산서 합계(지급액 − 보증금 환급)를 다시 계산 — 서버 값 invoice.total(myr_payout_invoice_total · 0104)을 쓴다" },
  { re: /\binv(oice)?\??\.status\s*(===|!==)/, why: "세금계산서 상태로 버튼 · 안내를 다시 판정 — 서버 값 canSubmit · todo · overdue(myr_payout_invoice_json · 0104)와 상태별 문구 표를 쓴다" },
  { re: /\bdueDate\s*(<|>|<=|>=)|(<|>|<=|>=)\s*[\w.]*dueDate\b/, why: "발행 기한 지남을 화면에서 판정 — 서버 값 overdue(myr_tax_invoice_overdue · 0104)를 쓴다" },
  // 자동 이체(0111) — 운영 쪽 실패(ops · check)는 서버가 합쳐 보낸다 · 크리에이터 상태 문구는 서버 payoutLabel
  { re: /\btransfer_fail\b|\btransferFail\b/, why: "이체 실패 종류 원본을 화면에서 읽음 — 운영 쪽 이유가 크리에이터에게 샌다. 서버 값 transfer.kind(myr_payout_fail_kind · 0111)를 쓴다" },
  // 크리에이터 콘솔 화면 값(0116) — 정산 비율 · 처리 대기 · 답변 기한 · 상태 묶음 · CS 비율 · 요청 순위 · 정산 보류 배너는 서버 값
  { re: /정산금\s*\(\s*(판매의\s*)?\d+\s*%/, why: "정산 비율을 화면에 고정 — 서버 pct(myr_settlement_pct · myr_settlement_card_pct · 0116 · settlePctLabel)를 쓴다" },
  { re: /\bANSWER_DAYS\b/, why: "답변 기한을 화면에서 계산 — 서버 due(myr_claim_due_json · 설정 myr_claim_answer · 0116)를 쓴다" },
  { re: /\.status\s*===\s*'OPEN'/, why: "답변 대기를 문의 상태로 다시 판정 — 서버 waiting(myr_cs_waiting · 0116)을 쓴다" },
  { re: /\bc\.status\s*===\s*'pending'|\bstatus\s*===\s*'pending'\s*\)\.length/, why: "처리 대기를 요청 상태로 다시 판정 — 서버 waiting · 대기 수(myr_claim_waiting · 0116)를 쓴다" },
  { re: /===\s*'rejected'\s*\|\||\|\|\s*[\w.]*status\s*===\s*'rejected'/, why: "상태 묶음을 화면에서 다시 씀 — 서버 값(요청 open · 상품 console · 정산 hold · 0116)을 쓴다" },
  { re: /includes\(\s*'pending'\s*\)\s*\?\s*'pending'/, why: "주문의 요청 상태 순위를 화면에서 정함 — 서버 claimStatus · state · tab(myr_order_claim_status · myr_seller_order_state · 0116)을 쓴다" },
  { re: /\brefundedOrders\s*\//, why: "CS 비율을 화면에서 나눔 — 서버 csRate(myr_cs_rate · 0116)를 쓴다" },
  { re: /\.week\.reduce\(/, why: "이번 주 합계를 화면에서 더함 — 서버 weekOrders(week_orders · 0117)를 쓴다" },
  { re: /settleStatus\s*===\s*'none'\s*\|\|/, why: "사업자 · 정산 정보 배너를 입력 상태로 다시 판정 — 서버 hold(myr_seller_next_hold_json · 0116 · homeSettleBanner)를 쓴다" },
  // 메일 · 발주 · 배송 완료(0118) — 크리에이터 환불 금액 · 출고 마감 · 자동 배송 완료는 서버
  { re: /\bDELIVERED_AFTER_DAYS\b|\bprepareCutoff\b|getUTCDate\(\),\s*11\)/, why: "출고 마감 · 자동 배송 완료를 TS 에서 판정 — 서버 myr_prepare_cutoff · myr_line_auto_delivered(0118)를 쓴다" },
  { re: /\.reduce\(\([\w\s,]*\)\s*=>\s*\w+\s*\+\s*[\w.]*\.x\.amount\b/, why: "환불 줄 금액을 메일에서 더함 — 서버 sellerGoods(precheck seller_goods · myr_refund_seller_goods · 0118)를 쓴다" },
  // 줄 취소 여부(0120) — 배송 상자 표시는 서버 valid(myr_line_valid)
  { re: /\b(it|i|l|line)\.status\s*(===|!==)\s*'CANCELED'/, why: "줄 취소 여부를 줄 상태로 다시 판정 — 서버 valid(myr_line_valid · 0120)를 쓴다" },
  // 상태 비교는 정규형으로만(x.status === 'X' · !==) — 판정별 규칙이 정규형으로 적혀 있으므로 다른 모양은 금지해 빠져나가지 못하게 한다(payoutStatus 같은 이름도)
  { re: /['"][A-Za-z_]+['"]\s*(===|!==|==|!=)\s*[\w.]*(\bstatus|\bstate|[a-z]Status|[a-z]State)\b/, why: "상태 비교 순서를 바꿔 씀('X' === x.status) — x.status === 'X' 로 쓴다(판정이면 서버 값)" },
  { re: /(\bstatus|\bstate|[a-z]Status|[a-z]State)\s*(==|!=)(?!=)\s*['"]/, why: "상태를 느슨하게 비교(== · !=) — === · !== 로 쓴다(판정이면 서버 값)" },
  { re: /\.(includes|has)\([\w.]*(\bstatus|\bstate|[a-z]Status|[a-z]State)\)/, why: "상태 묶음을 배열 · Set 으로 다시 씀(PAID.includes(x.status) · S.has(x.status)) — 서버 값(myr_order_status_* · myr_ship_status_* 등)을 쓴다" },
  // 개인사업자 · 법인(0121) — 토스 본인인증 단계를 건너뛸지는 서버 bizKind
  { re: /(>=|>)\s*80\b[^\n]*(<=|<)\s*(89|90)\b|\bbiz_?[nN]o\w*\.(slice|substring|substr)\(\s*3\s*,\s*5\s*\)/, why: "개인사업자 · 법인을 사업자번호로 다시 판정 — 서버 bizKind(myr_biz_kind · 0121)를 쓴다" },
  // 계좌번호 가리기(0085 myr_mask_account) — 응답의 accountMasked · masked 를 쓴다(운영 콘솔 목 데이터만 예외)
  { re: /['"`]\*{4}['"`]?\s*\+|\*{4}\$\{[^}]*slice\(\s*-4\s*\)/, why: "계좌번호 가리기를 TS 에서 다시 만듦 — 서버 myr_mask_account(0085 · 응답 accountMasked · masked)를 쓴다", allow: ["apps/myr-admin/src/lib/mock/seed.ts"] },
  // 토스 본인인증(0121) — 카드 상태로 버튼 · 문구를 고르지 않는다(서버 tossCardOf 의 canCheck · phoneHelp · fixField · chip · label). 가짜 토스는 0124 에서 지웠다(예외 없음)
  { re: /\b(tossState|toss\.state)\s*(===|!==|==|!=)\s*['"]/, why: "토스 카드 상태로 화면을 다시 판정 — 서버 값(canCheck · phoneHelp · fixField · chip · 0121 myr_toss_card_state)을 쓴다" },
  // 토스 셀러 등록 연결(0124) — 할 일 · 최종 동작 · 다시 등록 막기는 서버(저장 응답 toss_action · myr_app_seller_toss_begin), 지급 가능은 info.tossReady
  // 승인 때 토스에 반영할 할 일이 남았나 · 등록/수정 — 서버(확인 RPC TOSS_PENDING = myr_seller_toss_todo_open · 시작 RPC myr_toss_todo_merge)가 정한다(2026-11-20)
  { re: /\b(todo|myr_toss_todo|tossTodo|toss_todo)\s*(===|!==|==|!=)\s*['"](register|update)['"]/, why: "토스 할 일을 TS 에서 다시 판정 — 확인 RPC 의 TOSS_PENDING(myr_seller_toss_todo_open)과 시작 RPC(myr_toss_todo_merge)를 쓴다(0124)" },
  { re: /\btossReady\s*=\s*[^=]|\b(toss_seller_id|tossSellerId)\s*\?\s*['"](update|register)['"]/, why: "토스 셀러 할 일 · 지급 가능을 TS 에서 다시 정함 — 서버 toss_action · myr_app_seller_toss_begin 의 action · 정보 응답 toss_ready(0124)를 쓴다" },
  // 토스 지급대행 판정(0122) — 지급 가능 · 영업일 · 잔액 가드 · 하루 한도는 DB(myr_toss_ready · myr_payout_next_run · myr_payout_guard)
  { re: /\bstatus\s*===\s*['"]PARTIALLY_APPROVED['"]\s*\|\||\btossSellerReady\b/, why: "토스로 지급 가능을 셀러 상태로 다시 판정 — 서버 myr_toss_ready · 보류 이유 toss_auth(0122)를 쓴다" },
  { re: /\.getDay\(\)\s*(===|!==|%|>=|<=|>|<)|\b(isBusinessDay|nextBusinessDay|businessDaysAfter)\b/, why: "영업일을 TS 에서 판정 — 서버 지급 예정 시각 payDueAt(myr_payout_next_run · 0122)을 쓴다" },
  { re: /\bcheckPayoutGuard\b|\bavailableAmount\s*(<|>|<=|>=)|(<|>|<=|>=)\s*[\w.]*\bavailableAmount\b|\b5_?000_?000\b/, why: "공유 잔액 가드 · 하루 한도를 TS 에서 판정 — 서버 myr_payout_guard(잔액만 넘긴다 · 한도는 platform_settings myr_payout · 0122)를 쓴다" },
  // 샵 화면 숫자(0115) — 결제 금액 · 줄 금액 · 재고 초과 · 무료배송 기준은 서버 견적(myr_app_cart_quote)
  { re: /\bitemsAmount\s*\+\s*[\w.]*shippingFee\b|\bshippingFee\s*\+\s*[\w.]*itemsAmount\b|\bsubtotal\s*\+\s*[\w.]*shipping\b/, why: "결제 금액(상품 합계 + 배송비)을 다시 계산 — 서버 값 amount(견적 · myr_pay_amount · 0115)를 쓴다" },
  {
    re: /\w*(?:[uU]nit|[pP]rice)\w*\s*\*\s*[\w.]*[qQ]ty\b|[\w.]*[qQ]ty\s*\*\s*[\w.]*(?:[uU]nit|[pP]rice)/,
    why: "단가 × 수량을 다시 계산 — 서버 견적 줄 lineAmount(myr_line_amount · 0115)를 쓴다",
    // 운영 콘솔 UI 단계의 서버 흉내(목) — 교환 · 환불 요청 금액을 서버 자리에서 계산한다. 기능 단계에서 RPC 로 바뀌면 이 파일과 예외를 지운다(주문 목은 0134 에서 지웠다)
    allow: ["apps/myr-admin/src/lib/mock/cs.svelte.ts"],
  },
  { re: /\bqty\s*>\s*[\w.]*stockLeft\b|\bstockLeft\s*<\s*[\w.]*qty\b/, why: "재고 초과를 화면에서 판정 — 서버 견적 줄 overStock(myr_stock_short · 0115)을 쓴다" },
  { re: /\d+\s*만\s*원\s*이상\s*무료배송/, why: "무료배송 기준을 화면에 고정 — 서버 견적 freeOver(platform_settings myr_shipping · 0092)를 쓴다" },
  // 0129 운영 콘솔 상품 읽기 — pgTAP myr_single_source.test.sql 표의 같은 판정(식 · 주인 함수)과 짝
  {
    re: /(Date\.now\(\)|\.getTime\(\))\s*-[^\n]*\/\s*(86_?400_?000|864e5|DAY\b)/,
    why: "지난 날 수(심사 N일째 · N일차 · N일 전)를 화면에서 계산 — 서버 값(wait_days · since_days · review_day · myr_days_since · myr_review_day · 0129)을 쓴다",
  },
  {
    re: /\bapproved\w*(\([^)]*\))?\s*\|\|[^\n]*===\s*['"]ended['"]|===\s*['"]ended['"]\s*\|\|[^\n]*\bapproved\w*\b|===\s*['"](listed|live)['"]\s*\|\|[^\n]*===\s*['"]paused['"]\s*\|\|[^\n]*===\s*['"]ended['"]/,
    why: "승인된 적 있는 상품(판매 중 · 일시중지 · 판매 종료)을 화면에서 판정 — 서버 값(console was_approved · show_ledger · stock_left · myr_product_was_approved · 0129)을 쓴다",
    // 운영 콘솔 UI 단계의 서버 흉내(목) — 상품 시드 원장(products)을 서버 자리에서 정한다. 그 화면이 RPC 로 바뀌면 지운다(원장 화면 쪽 예외는 0146 에서 지웠다)
    allow: ["apps/myr-admin/src/lib/mock/products.svelte.ts"],
  },
  {
    re: /===\s*['"](listed|live)['"][^\n]*\bsold_?[oO]ut\b|\bsold_?[oO]ut\b[^\n]*===\s*['"](listed|live)['"]/,
    why: "판매 중인데 품절인지를 화면에서 판정 — 서버 값 console.sold_out_live · soldOutLive(myr_product_sold_out_live · 0129)를 쓴다",
    allow: ["apps/myr-admin/src/lib/mock/products.svelte.ts"],
  },
  {
    re: /\bebut_?[gG]oods_?[cC]ode\b[^\n]*\.trim\(\)|\bebutCode\b[^\n]*\.trim\(\)/,
    why: "이벗 상품코드 정리(공백 빼기 · 비면 없음)를 TS 에서 다시 씀 — 서버 값 ebut_goods_code · console.stock_locked(myr_product_ebut_code · 0129)를 쓴다",
    allow: ["apps/myr-admin/src/lib/mock/products.svelte.ts"],
  },
  // 0130 운영 콘솔 상품 검수 쓰기 — pgTAP 표의 같은 판정과 짝
  {
    re: /\b99[,_]?999\b/,
    why: "재고 입력 한도를 화면에 고정 — 서버 거절 응답 max(BAD_STOCK · myr_product_stock_max · 0130)를 쓴다",
  },
  {
    re: /A-Za-z0-9_-\]\{1,40\}/,
    why: "이벗 상품코드 형식을 TS 에서 다시 씀 — 서버 거절 BAD_EBUT_CODE(myr_ebut_code_ok · 0130)를 쓴다",
  },
  // 0143 운영 콘솔 교환 · 환불 — pgTAP 표의 같은 판정과 짝
  {
    re: /\b(?:claimCollect|pickupFailed|refundFailed|reshipFailed|inquiryWaiting|claimWaiting|late)\b\s*\+\s*[\w.]*\b(?:claimCollect|pickupFailed|refundFailed|reshipFailed|inquiryWaiting|claimWaiting|late)\b/,
    why: "CS 배지 합계 · 빨강을 화면에서 더함 — 서버 값 claimsTodo · inquiriesTodo · todo · urgent(myr_app_admin_cs_counts · 0143 · 0144)를 쓴다",
  },
  {
    re: /\w*[cC]ollect\w*\s*-\s*[\w.]*[cC]ollect_?[rR](?:efund|eship)\b|[cC]ollect_?[rR](?:efund|eship)\b\s*-/,
    why: "회수 확인 필요 중 재발송 · 환불을 뺄셈으로 만듦 — 서버 값 collect_reship · collect_refund(myr_app_admin_claim_list · myr_app_admin_cs_counts · 0143)를 쓴다",
  },
  {
    re: /\brefund_?[fF]ail(?:_|\??\.)?[cC]ount\s*(>=|>|<|<=)|\brefundFail\??\.count\s*(>=|>|<|<=)/,
    why: "환불 실패(연속 실패가 한도 이상)를 TS 에서 횟수로 판정 — 서버 값 refund_fail.failed · phase refund_failed(myr_claim_refund_failed · myr_claim_refund_tries · 0143)를 쓴다",
  },
  {
    re: /['"]tracking['"][^\n]*(\|\||,)[^\n]*['"]manual['"]|['"]manual['"][^\n]*(\|\||,)[^\n]*['"]tracking['"]/,
    why: "[회수 완료]를 누를 수 있나(회수 운송장 · 직접 회수)를 TS 에서 조합 — 서버 값 phase collect(myr_claim_collect_ready · myr_admin_claim_phase · 0143)를 쓴다",
    allow: ["packages/myr-core/src/claim-rules.ts"], // ClaimPickupState · PICKUP_STATES — 서버가 보내는 값의 형식(타입 가드)
  },
  // 0147 제조금액 원장 쓰기 — 보증금 · 금액 한도는 서버가 정한다(입력 창은 비율 · 거절 응답의 min · max 만 쓴다)
  {
    re: /\*\s*[\w.]*deposit_?[pP]ct\b|\bdeposit_?[pP]ct\s*[*/]|\bamount\w*\s*\/\s*4\b|\bamount\w*\s*\*\s*0?\.25\b/,
    why: "보증금을 화면에서 계산 — 서버 값(저장 응답 deposit · 차수 deposit_amount · myr_deposit_amount)을 쓴다. 입력 창은 비율(form.deposit_pct)만 안내한다",
    // 운영 콘솔 UI 단계의 서버 흉내(목) — 상품 시드 원장의 보증금. 그 목이 지워지면 예외도 지운다
    allow: ["apps/myr-admin/src/lib/mock/products.svelte.ts"],
  },
  {
    re: /\bMFG_(MIN|MAX)\b|\b(amount|mfg)\w*\s*(<|>)=?\s*(10_?000|500_?000_?000)\b/,
    why: "제조금액 한도를 화면에 다시 씀 — 서버 값(거절 응답 BAD_AMOUNT 의 min · max · form.min · form.max · myr_mfg_amount_ok · 0147)을 쓴다",
  },
  // 0146 제조금액 원장 읽기 — 금액 · 상환 상태는 서버 값(ledger.remaining · ledger.paid_off · state)
  {
    re: /\btotal\s*-\s*[\w.]*\boffset\b/,
    why: "남은 제조금액을 화면에서 다시 계산 — 서버 값 ledger.remaining(myr_mfg_remaining · 응답 myr_admin_ledger_summary · 0146)을 쓴다",
  },
  {
    re: /\bremain\w*\s*\?[^\n:]{0,12}(?:repay|상환 중)|\bremain\w*\s*(?:[!=]==?|>)\s*0\s*\?[^\n:]{0,12}(?:done|repay|상환)/,
    why: "상환 중 · 상환 완료를 남은 금액으로 화면에서 판정 — 서버 값 state · ledger.paid_off(myr_mfg_repay_state · 0146)를 쓴다",
    // 운영 콘솔 UI 단계의 서버 흉내(목) — 상품 시드 원장 요약(상품 목 화면). 그 목이 지워지면 예외도 지운다
    allow: ["apps/myr-admin/src/lib/mock/products.svelte.ts"],
  },
  // 0145 예외 환불 — 버튼 · 금액은 서버 값(refund.state · refund.amount)
  {
    re: /\.reduce\([^\n]*\.(?:leftAmount|left_amount)\b|\b(?:leftAmount|left_amount)\b\s*\+\s*[\w.]*\b(?:shippingFee|shipping_fee)\b/,
    why: "예외 환불 금액을 남은 줄 금액으로 다시 계산 — 서버 값 refund.amount(myr_app_admin_order · 실제 환불과 같은 myr_app_refund_precheck · 0145)를 쓴다",
  },
  {
    // 이벗에 발주됐고 아직 안 나간 줄 수 — 줄 상태(배송 준비 중)와 이벗 발주 칸으로 화면에서 세지 않는다
    re: /\.filter\([^\n]*(?:ebut|Ebut)[^\n]*['"]PREPARING['"]|\.filter\([^\n]*['"]PREPARING['"][^\n]*(?:ebut|Ebut)/,
    why: "이벗에 발주된 줄 수를 화면에서 다시 셈 — 서버 값 refund.ebut_waiting(myr_order_ebut_waiting · 0145)을 쓴다",
  },
  // 0144 교환 재발송 — pgTAP 표의 같은 판정과 짝
  {
    // 이벗 발주 · 발주 실패 칸의 참/거짓으로 발송 상태를 만들지 않는다(`??` 대신 보여 주기 · 값 넘기기는 괜찮다)
    re: /\breship(?:_|\??\.)?(?:[eE]but_?[aA]t|[fF]ailed_?[aA]t)\b\s*(?:[!=]==?\s*(?:null|undefined)|\?(?![?.])|&&|\|\|)|(?:!|&&|\|\||\bif\s*\()\s*[\w.?]*\breship(?:_|\??\.)?(?:[eE]but_?[aA]t|[fF]ailed_?[aA]t)\b/,
    why: "교환 발송 상태(발주 예정 · 발주 실패 · 이벗 발주됨)를 TS 에서 칸으로 판정 — 서버 값 reship.state · reship.route(myr_claim_reship_state · myr_claim_reship_route · 0144)를 쓴다",
  },
  // 0142 교환 · 환불 이벗 회수 — pgTAP 표의 같은 판정과 짝
  {
    // 2026-12-29 — 참/거짓 검사도(a ? b : c · && · || · if (…) · !) — `??`(없으면 대신 보여 주기) · 값을 그대로 넘기기는 표시라 괜찮다
    re: /\bpickup(?:_|\??\.)?(?:[aA]t|[fF]ailed_?[aA]t|[tT]racking_?[nN]o|[tT]racking_?[aA]t|[sS]tarted_?[aA]t)\b\s*(?:[!=]==?\s*(?:null|undefined)|\?(?![?.])|&&|\|\|)|(?:!|&&|\|\||\bif\s*\()\s*[\w.?]*\bpickup(?:_|\??\.)?(?:[aA]t|[fF]ailed_?[aA]t|[tT]racking_?[nN]o|[tT]racking_?[aA]t|[sS]tarted_?[aA]t)\b/,
    why: "회수 상태(접수 · 실패 · 회수 운송장 · 신청 중)를 TS 에서 칸으로 판정 — 서버 값 pickup.state · pickup.route(myr_claim_pickup_state · myr_claim_pickup_route · myr_claim_pickup_startable · 0142 · 0143)를 쓴다",
  },
  // 0134 운영 콘솔 주문 쓰기 — pgTAP 표의 같은 판정과 짝
  {
    re: /\b\w*[dD](?:ate|elivered)\w*\s*(<|>|<=|>=)\s*[\w.]*[sS]hipped\w*|\b\w*[sS]hipped\w*\s*(<|>|<=|>=)\s*[\w.]*[dD](?:ate|elivered)\w*/,
    why: "배송 완료일이 발송일 뒤인지를 화면에서 판정 — 서버 거절 BAD_DATE + shipped_at(myr_deliver_date_ok · 0134)을 쓴다",
  },
  // 0133 운영 콘솔 주문 읽기 — pgTAP 표의 같은 판정과 짝
  {
    re: /['"`]\d{3}-\*{4}-(\$\{|['"`]\s*\+)/,
    why: "연락처를 TS 에서 가림 — 서버 가린 값(myr_mask_phone · 0133 · 원문은 [보기] 때 서버가 열람 기록과 함께)을 쓴다",
    // 운영 콘솔 UI 단계의 서버 흉내(목) — 크리에이터 시드의 가린 연락처. 크리에이터 화면이 RPC 로 바뀌면 지운다
    allow: ["apps/myr-admin/src/lib/mock/seed.ts"],
  },
  {
    re: /\bebut_?[rR]egistered_?[aA]t\b/,
    why: "이벗 발주 여부 · 배송 완료 예외를 TS 에서 판정 — 서버 값 ebut · overdue · console.overdue_days(myr_line_ebut · myr_line_deliver_overdue · 0133)를 쓴다",
  },
  {
    re: /\bhas_?[rR]efund\b[^\n]*!==?\s*['"]refunded['"]|['"]refunded['"]\s*!==?[^\n]*\bhas_?[rR]efund\b/,
    why: "부분 환불(환불 줄 있음 + 전액 환불 아님)을 화면에서 조합 — 서버 값 console.partial_refund(myr_order_status_partial_refunded · 0133)를 쓴다",
  },
  {
    re: /\b(AUTO_DELIVER_DAYS|OVERDUE_DAYS)\b/,
    why: "배송 완료 예외 기준 날 수를 화면에 고정 — 서버 값 console.overdue · overdue_days(myr_line_deliver_overdue · 0133)를 쓴다",
  },
  // 0132 운영 처리 기록 — pgTAP 표의 같은 판정과 짝
  {
    re: /['"`]admin:(\$\{|['"`]\s*\+)/,
    why: "운영자 표시값('admin:<user id>')을 TS 에서 만듦 — 운영자 user id 를 RPC 에 넘기고 표시값은 DB myr_admin_actor(0132)가 만든다",
  },
  // 0131 운영 콘솔 파트너팀 톡 — pgTAP 표의 같은 판정과 짝
  {
    re: /last_?[sS]ender\s*===?\s*['"]seller['"]|['"]seller['"]\s*===?\s*[\w.]*last_?[sS]ender/,
    why: "답할 차례(마지막 메시지가 크리에이터)를 화면에서 판정 — 서버 값 waiting(myr_partner_waiting · 0125)을 쓴다",
  },
  {
    re: /(Date\.now\(\)|\.getTime\(\))\s*-[^\n]*\/\s*(60_?000|6e4)\b/,
    why: "지난 분(기다린 시간)을 화면에서 계산 — 서버 값 wait_mins(myr_partner_wait_mins · myr_minutes_since · 0131)를 쓴다",
  },
  {
    re: /['"`](지급 중|지급 지연|지급 실패|지급 확인 중)['"`]/,
    why: "크리에이터 지급 상태 문구를 화면에서 다시 정함 — 서버 값 payoutLabel(myr_payout_creator_label · 0111)을 쓴다",
    // 운영 콘솔 UI 단계의 서버 흉내(목) — 운영 탭 이름 "지급 실패"(§11)를 서버 자리에서 정한다. 기능 단계에서 RPC 로 바뀌면 이 파일과 예외를 지운다
    allow: ["apps/myr-admin/src/lib/mock/server.svelte.ts"],
  },
];
/** 주석을 뺀 코드 줄 — 줄 주석 · 블록 주석 줄 · 줄 끝 주석(URL 의 :// 는 남긴다) */
function codeLines(file) {
  let block = false;
  return readFileSync(file, "utf8")
    .split("\n")
    .map((raw, i) => {
      let t = raw;
      if (block) {
        const end = t.indexOf("*/");
        if (end < 0) return { line: i + 1, text: "" };
        t = t.slice(end + 2);
        block = false;
      }
      t = t.replace(/\/\*.*?\*\//g, "").replace(/<!--.*?-->/g, "");
      const start = t.indexOf("/*");
      if (start >= 0) {
        block = true;
        t = t.slice(0, start);
      }
      return { line: i + 1, text: t.replace(/(^|[^:'"`\\])\/\/.*$/, "$1") };
    });
}
const isTestFile = (r) => /\/src\/test\//.test(r) || /\.test\.(ts|js)$/.test(r);
const myrSrcDirs = [
  ...(existsSync(appsDir) ? readdirSync(appsDir).filter(isMyrApp).map((app) => join(appsDir, app, "src")) : []),
  join(ROOT, "packages", "myr-core", "src"),
];
// MYR 운영 스크립트(packages/db/scripts/myr-*.mjs)도 — 서버 응답을 표로 보여 줄 뿐 판정을 다시 쓰지 않는다
const myrScriptsDir = join(ROOT, "packages", "db", "scripts");
const myrScriptFiles = existsSync(myrScriptsDir) ? readdirSync(myrScriptsDir).filter((n) => /^myr-.*\.mjs$/.test(n)).map((n) => join(myrScriptsDir, n)) : [];
for (const files of [...myrSrcDirs.map((dir) => walk(dir)), myrScriptFiles]) {
  for (const file of files) {
    const r = rel(file);
    if (isTestFile(r)) continue;
    for (const { line, text } of codeLines(file)) {
      if (!text.trim()) continue;
      for (const rule of MYR_MIRROR_RULES) {
        if (rule.allow?.includes(r)) continue;
        if (rule.re.test(text)) report("error", file, line, `(h) ${rule.why} — 백엔드 원칙 1(CLAUDE.md)`);
      }
    }
  }
}

// ---------- (i) 운영사 정보 — MYR(packages/myr-core/src/company.ts)은 셀러리 패키지를 import 하지 않아 값을 복사한다. 두 파일이 다르면 실패 ----------
{
  const pairs = (file) => {
    const text = readFileSync(join(ROOT, file), "utf8");
    const body = text.slice(text.indexOf("export const COMPANY = {"));
    const out = {};
    for (const m of body.slice(0, body.indexOf("}")).matchAll(/^\s*(\w+):\s*(['"])(.*?)\2,?\s*$/gm)) out[m[1]] = m[3];
    return out;
  };
  const myr = pairs("packages/myr-core/src/company.ts");
  const sellery = pairs("packages/db/src/company.ts");
  if (!Object.keys(myr).length) report("error", join(ROOT, "packages/myr-core/src/company.ts"), 1, "(i) 운영사 정보(COMPANY)를 읽지 못함 — 검사 정규식을 확인");
  for (const [k, v] of Object.entries(myr)) {
    if (sellery[k] !== v) report("error", join(ROOT, "packages/myr-core/src/company.ts"), 1, `(i) 운영사 정보 ${k} 가 셀러리(packages/db/src/company.ts)와 다름: '${v}' ≠ '${sellery[k] ?? '(없음)'}' — 두 파일을 같이 고친다`);
  }
}

// ---------- (j) 입력 형식 규칙 — 화면(TS)이 미리 알려 주는 값과 서버(SQL)가 최종으로 거절하는 값이 같은지 ----------
// 택배사 · 송장번호 형식 · 한도 숫자는 원칙 1의 예외(입력 형식 규칙)라 화면과 서버에 둘 다 둔다. 한쪽만 바꾸면
// 화면 목록에 안 나오거나 서버가 거절하므로, 각 SQL 함수의 마지막 정의(마이그레이션 번호가 가장 큰 것)와 TS 상수를 비교한다.
{
  const migDir = join(ROOT, "supabase", "migrations");
  const migs = readdirSync(migDir).filter((f) => /^\d{4}_.*\.sql$/.test(f)).sort();
  /** 함수의 마지막 정의 본문 — 없으면 null */
  const sqlBody = (name) => {
    let body = null;
    const re = new RegExp(`create or replace function public\\.${name}\\([\\s\\S]*?\\bas \\$\\$([\\s\\S]*?)\\$\\$;`, "gi");
    for (const f of migs) for (const m of readFileSync(join(migDir, f), "utf8").matchAll(re)) body = m[1];
    return body;
  };
  const tsText = (file) => readFileSync(join(ROOT, file), "utf8");
  const PAIRS = [
    {
      what: "택배사 목록",
      ts: ["packages/myr-core/src/ship-rules.ts", (t) => JSON.stringify([...(t.match(/export const COURIERS = \[([^\]]*)\]/)?.[1] ?? "").matchAll(/'([^']*)'/g)].map((m) => m[1]))],
      sql: ["myr_courier_ok", (b) => JSON.stringify([...(b.match(/\bin\s*\(([^)]*)\)/)?.[1] ?? "").matchAll(/'([^']*)'/g)].map((m) => m[1]))]
    },
    {
      what: "송장번호 형식",
      ts: ["packages/myr-core/src/ship-rules.ts", (t) => t.match(/export const TRACKING_RE = \/(.*)\/;/)?.[1] ?? null],
      sql: ["myr_tracking_ok", (b) => b.match(/~\s*'([^']*)'/)?.[1] ?? null]
    },
    {
      what: "상품 이미지 장수",
      ts: ["apps/myr-influencer/src/lib/rules.ts", (t) => t.match(/export const MAX_IMAGES = (\d+);/)?.[1] ?? null],
      sql: ["myr_product_image_max", (b) => b.match(/select\s+(\d+)/)?.[1] ?? null]
    },
    {
      what: "문의 본문 글자 수",
      ts: ["packages/myr-core/src/cs-rules.ts", (t) => t.match(/export const CS_BODY_MAX = (\d+);/)?.[1] ?? null],
      sql: ["myr_cs_body_max", (b) => b.match(/select\s+(\d+)/)?.[1] ?? null]
    },
    {
      what: "계좌번호 형식(숫자 8~14자리 · 토스 최대 14)",
      ts: ["packages/myr-core/src/settle-info.ts", (t) => t.match(/export const ACCOUNT_RE = \/(.*)\/;/)?.[1] ?? null],
      sql: ["myr_account_ok", (b) => b.match(/~\s*'([^']*)'/)?.[1] ?? null]
    },
    {
      what: "공휴일 이름 글자 수",
      ts: ["packages/myr-core/src/holiday-rules.ts", (t) => t.match(/export const HOLIDAY_NAME_MAX = (\d+);/)?.[1] ?? null],
      sql: ["myr_holiday_name_ok", (b) => b.match(/between\s+1\s+and\s+(\d+)/)?.[1] ?? null]
    },
    {
      what: "파트너팀 톡 본문 글자 수",
      ts: ["packages/myr-core/src/partner-talk.ts", (t) => t.match(/export const PARTNER_BODY_MAX = (\d+);/)?.[1] ?? null],
      sql: ["myr_partner_body_max", (b) => b.match(/select\s+(\d+)/)?.[1] ?? null]
    },
    {
      what: "환불 사진 장수",
      ts: ["packages/myr-core/src/refund-rules.ts", (t) => t.match(/export const REFUND_PHOTO_MAX = (\d+);/)?.[1] ?? null],
      sql: ["myr_refund_photos_too_many", (b) => b.match(/>\s*(\d+)/)?.[1] ?? null]
    }
  ];
  for (const { what, ts: [tsFile, tsGet], sql: [fn, sqlGet] } of PAIRS) {
    const body = sqlBody(fn);
    const a = tsGet(tsText(tsFile));
    const b = body === null ? null : sqlGet(body);
    if (a === null || b === null || a === "[]" || b === "[]") report("error", join(ROOT, tsFile), 1, `(j) ${what} — 값을 읽지 못함(TS ${a} · SQL ${fn} ${b}) — 검사 정규식을 확인`);
    else if (a !== b) report("error", join(ROOT, tsFile), 1, `(j) ${what}: 화면(TS ${a}) ≠ 서버(SQL ${fn} ${b}) — 둘을 같이 고친다`);
  }
}

// ---------- packages/ui/src/site ----------
const siteDir = join(ROOT, "packages", "ui", "src", "site");
for (const file of walk(siteDir)) {
  for (const { spec, line } of importsOf(file)) {
    if (isDemoCoreImport(spec)) {
      report("error", file, line, `(d) packages/ui/src/site 가 @sellery/core 데모 상태를 import: '${spec}' — site 컴포넌트는 props-only`);
    }
  }
}

// ---------- 결과 ----------
for (const w of warnings) console.warn(`warning: ${w}`);
for (const e of errors) console.error(`error: ${e}`);
console.log(`[check-boundaries] errors ${errors.length} · warnings ${warnings.length}`);
if (errors.length > 0) process.exit(1);
