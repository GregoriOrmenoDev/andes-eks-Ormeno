#!/usr/bin/env python3
"""Genera carga HTTP contra la API para disparar el HPA.

Ejemplo:
    python load-test/load.py --url http://<ALB-DNS>/api/products --duration 180 --workers 40
"""

import argparse
import concurrent.futures
import time
import urllib.error
import urllib.request


def hit(url: str, duration: int):
    ok = 0
    errors = 0
    end = time.time() + duration
    while time.time() < end:
        try:
            with urllib.request.urlopen(url, timeout=5) as response:
                if response.status == 200:
                    ok += 1
                else:
                    errors += 1
        except (urllib.error.URLError, urllib.error.HTTPError, TimeoutError):
            errors += 1
    return ok, errors


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--url", default="http://localhost:8080/api/products")
    parser.add_argument("--duration", type=int, default=180, help="Segundos de carga")
    parser.add_argument("--workers", type=int, default=30, help="Hilos concurrentes")
    args = parser.parse_args()

    print(f"Cargando {args.url} durante {args.duration}s con {args.workers} hilos...")
    start = time.time()
    total_ok = 0
    total_errors = 0

    with concurrent.futures.ThreadPoolExecutor(max_workers=args.workers) as executor:
        futures = [executor.submit(hit, args.url, args.duration) for _ in range(args.workers)]
        for future in concurrent.futures.as_completed(futures):
            ok, errors = future.result()
            total_ok += ok
            total_errors += errors

    elapsed = max(time.time() - start, 0.001)
    print(
        f"duration={elapsed:.1f}s ok={total_ok} errors={total_errors} "
        f"rps={total_ok / elapsed:.2f}"
    )


if __name__ == "__main__":
    main()
