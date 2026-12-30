// MYR 운영 스크립트 공용 인자 파싱 — packages/db/scripts/lib/myr-script-args.mjs
import { describe, expect, it } from "vitest";
// @ts-expect-error — .mjs 모듈(타입 선언 없음)
import { parseArgs } from "../../scripts/lib/myr-script-args.mjs";

describe("parseArgs", () => {
  it("cmd · 위치 인자 · --flag [value]", () => {
    expect(parseArgs(["retry", "po1", "--dry"])).toEqual({ cmd: "retry", args: ["po1"], flags: { dry: true } });
    expect(parseArgs(["list", "--state", "requested", "--limit", "20"])).toEqual({ cmd: "list", args: [], flags: { state: "requested", limit: "20" } });
    expect(parseArgs([])).toEqual({ cmd: undefined, args: [], flags: {} });
  });
});
