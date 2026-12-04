#!/usr/bin/env python3
"""Sonda de disponibilidad: mide errores durante un rolling update.

Uso:
    python load-test/probe.py --url http://<ALB>/api/version --duration 90 --interval 0.2
"""

import argparse
import time
import urllib.error
import urllib.request


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--url", required=True)
    parser.add_argument("--duration", type=int, default=90)
    parser.add_argument("--interval", type=float, default=0.2)
    args = parser.parse_args()

    ok = 0
    errors = 0
    codes = {}
    latencies = []
    end = time.time() + args.duration

    while time.time() < end:
        started = time.time()
        try:
            with urllib.request.urlopen(args.url, timeout=5) as response:
                code = response.status
                response.read()
                codes[code] = codes.get(code, 0) + 1
                if 200 <= code < 400:
                    ok += 1
                else:
                    errors += 1
        except urllib.error.HTTPError as exc:
            codes[exc.code] = codes.get(exc.code, 0) + 1
            errors += 1
        except Exception:
            codes["conn_error"] = codes.get("conn_error", 0) + 1
            errors += 1
        latencies.append((time.time() - started) * 1000)
        time.sleep(args.interval)

    total = ok + errors
    avg = sum(latencies) / len(latencies) if latencies else 0
    p95 = sorted(latencies)[int(len(latencies) * 0.95) - 1] if latencies else 0
    print(f"total={total} ok={ok} errors={errors} availability={100 * ok / max(total, 1):.2f}%")
    print(f"avg_ms={avg:.1f} p95_ms={p95:.1f} codes={codes}")


if __name__ == "__main__":
    main()
