// MYR 운영 스크립트(myr-settle · myr-invites · myr-creators) 공용 인자 파싱. 테스트: src/test/myr-script-args.test.ts
// 운영 스크립트 myr-ops.mjs(발송 · 배송준비중 · 교환 · 환불)와 표 · CSV 출력은 운영 콘솔이 대신해 지웠다(0134 · 0144).

/** `<cmd> [args…] [--flag [value]]` */
export function parseArgs(argv) {
  const cmd = argv[0];
  const args = [];
  const flags = {};
  for (let i = 1; i < argv.length; i++) {
    const a = argv[i];
    if (a.startsWith("--")) {
      const next = argv[i + 1];
      if (next !== undefined && !next.startsWith("--")) {
        flags[a.slice(2)] = next;
        i++;
      } else flags[a.slice(2)] = true;
    } else args.push(a);
  }
  return { cmd, args, flags };
}
