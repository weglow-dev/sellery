// MYR 운영 스크립트 순수 부분 — packages/db/scripts/lib/myr-ops-plan.mjs (S8)
import { describe, expect, it } from "vitest";
// @ts-expect-error — .mjs 모듈(타입 선언 없음)
import { formatClaimsTable, formatPrepareTable, parseArgs, prepareCsv } from "../../scripts/lib/myr-ops-plan.mjs";

describe("parseArgs", () => {
  it("cmd · 위치 인자 · --flag [value]", () => {
    expect(parseArgs(["ship", "MYR1001", "cj", "1234567890"])).toEqual({ cmd: "ship", args: ["MYR1001", "cj", "1234567890"], flags: {} });
    expect(parseArgs(["orders", "--shipped", "--limit", "20"])).toEqual({ cmd: "orders", args: [], flags: { shipped: true, limit: "20" } });
    expect(parseArgs([])).toEqual({ cmd: undefined, args: [], flags: {} });
  });
});

describe("배송준비중 수동 전환(0077 prepare)", () => {
  const lines = [
    { orderCode: "myr1001", paidAt: "2026-11-16T01:05:00Z", recipient: "홍길동", phone: "01012345678", postcode: "06100", address1: "서울 강남구", address2: "101호, 2층", goodsCode: "EB-A01", goodsName: '포도 "젤리"', goodsOption: "레몬", qty: 2, memo: "" },
  ];
  it("표 — 주문번호 대문자 · 상품 (옵션) × 수량", () => {
    expect(formatPrepareTable(lines)).toContain("MYR1001");
    expect(formatPrepareTable(lines)).toContain('포도 "젤리" (레몬) × 2');
    expect(formatPrepareTable([])).toBe("  (없음)");
  });
  it("CSV — BOM · 머리줄 · 쉼표·따옴표 칸은 따옴표로", () => {
    const csv = prepareCsv(lines);
    expect(csv.startsWith("﻿주문번호,수취인,연락처,우편번호,주소,상세주소,상품코드,상품,옵션,수량,배송메모\n")).toBe(true);
    expect(csv).toContain('MYR1001,홍길동,01012345678,06100,서울 강남구,"101호, 2층",EB-A01,"포도 ""젤리""",레몬,2,\n');
  });
});

describe("교환 · 환불 요청 표(0078)", () => {
	const c = (o: Record<string, unknown> = {}) => ({ code: "rq2001", createdAt: "2026-11-06T01:00:00Z", kind: "refund", reason: "단순 변심", status: "progress", step: "collect", resolution: "partial", qty: 1, order: { code: "myr1001", item: { name: "포도 젤리" } }, ...o });
	it("할 일 칸 — 단계 → 운영이 할 일 · 처리 이름 · 연락처 없음", () => {
		const t = formatClaimsTable([c(), c({ code: "rq2002", kind: "exchange", reason: "파손 · 누액", resolution: "reship", step: "reship" }), c({ code: "rq2003", status: "pending", step: "decide", resolution: null }), c({ code: "rq2004", status: "done", step: null })]);
		expect(t).toContain("RQ2001");
		expect(t).toContain("회수 확인 필요");
		expect(t).toContain("재발송 송장 필요");
		expect(t).toContain("크리에이터 승인 대기");
		expect(t).toContain("부분 환불");
		expect(t).toContain("완료");
		expect(t).toContain("포도 젤리 × 1");
		expect(formatClaimsTable([])).toBe("  (없음)");
	});
});
