#!/usr/bin/env python3
"""分块并行下载器（断点续传），用于获取 freeware 游戏的安装包。

只负责传输层；不校验内容语义。默认 16 路并发、4MiB 分块。
用法:
  python3 fetch_game.py <url> <output> [--conns 16] [--chunk 4194304]
"""
import argparse
import os
import re
import sys
import threading
import time
import urllib.request

UA = "Mozilla/5.0 (X11; Linux x86_64) dsh-superagent/research"


def head(url):
    req = urllib.request.Request(url, headers={"User-Agent": UA}, method="HEAD")
    with urllib.request.urlopen(req, timeout=30) as r:
        size = int(r.headers["Content-Length"])
        ranges = r.headers.get("Accept-Ranges", "bytes")
        return size, ranges


def fetch_range(url, start, end, dest, log):
    want = end - start + 1
    for attempt in range(1, 5):
        have = os.path.getsize(dest) if os.path.exists(dest) else 0
        if have >= want:
            return
        # 续传：跳过已写部分
        s = start + have
        req = urllib.request.Request(
            url,
            headers={
                "User-Agent": UA,
                "Range": f"bytes={s}-{end}",
                "Accept-Encoding": "identity",
            },
        )
        try:
            with urllib.request.urlopen(req, timeout=90) as r, open(dest, "ab") as f:
                while True:
                    b = r.read(1 << 16)
                    if not b:
                        break
                    f.write(b)
            log(f"chunk {start:>10}-{end:<10} done ({os.path.getsize(dest)}B)")
            return
        except Exception as e:  # 网络抖动重试
            log(f"chunk {start}-{end} attempt {attempt} failed: {e}")
            time.sleep(2 * attempt)
    raise SystemExit(f"chunk {start}-{end} 下载失败")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("url")
    ap.add_argument("output")
    ap.add_argument("--conns", type=int, default=16)
    ap.add_argument("--chunk", type=int, default=4 << 20)
    args = ap.parse_args()

    size, ranges = head(args.url)
    if "bytes" not in ranges:
        raise SystemExit("服务器不支持 Range，改用单连接 curl -C -")
    log_path = args.output + ".log"
    lock = threading.Lock()

    def log(msg):
        line = f"[{time.strftime('%H:%M:%S')}] {msg}"
        with lock:
            print(line, flush=True)
            with open(log_path, "a") as f:
                f.write(line + "\n")

    chunk_dir = args.output + ".chunks"
    os.makedirs(chunk_dir, exist_ok=True)
    spans = [(s, min(s + args.chunk - 1, size - 1)) for s in range(0, size, args.chunk)]
    log(f"size={size} chunks={len(spans)} conns={args.conns}")

    todo = []
    for i, (s, e) in enumerate(spans):
        dest = os.path.join(chunk_dir, f"{i:05d}.part")
        if not (os.path.exists(dest) and os.path.getsize(dest) == e - s + 1):
            todo.append((s, e, dest))
    log(f"remaining chunks={len(todo)}")

    sem = threading.Semaphore(args.conns)
    threads = []

    def worker(s, e, dest):
        with sem:
            fetch_range(args.url, s, e, dest, log)

    for s, e, dest in todo:
        t = threading.Thread(target=worker, args=(s, e, dest), daemon=True)
        t.start()
        threads.append(t)
    for t in threads:
        t.join()

    log("assembling")
    with open(args.output, "wb") as out:
        for i, (s, e) in enumerate(spans):
            p = os.path.join(chunk_dir, f"{i:05d}.part")
            with open(p, "rb") as f:
                while True:
                    b = f.read(1 << 20)
                    if not b:
                        break
                    out.write(b)
    got = os.path.getsize(args.output)
    log(f"done output={got} expected={size}")
    if got != size:
        raise SystemExit("大小不符")


if __name__ == "__main__":
    main()
