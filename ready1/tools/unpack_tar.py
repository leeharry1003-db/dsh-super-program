#!/usr/bin/env python3
"""解 tar/tar.bz2 容器，并打印对账信息（成员数、大小、时间戳）。"""
import sys, os, tarfile

def main(src, dst):
    os.makedirs(dst, exist_ok=True)
    n = 0
    with tarfile.open(src, "r:*") as tf:
        members = tf.getmembers()
        print(f"members={len(members)}")
        for m in members:
            tf.extract(m, dst, filter="data")
            n += 1
        print(f"extracted={n} -> {dst}")
        # 对账：声明大小 vs 落盘大小（仅普通文件）
        bad = 0
        for m in members:
            if m.isfile():
                p = os.path.join(dst, m.name)
                if os.path.exists(p) and os.path.getsize(p) != m.size:
                    bad += 1
                    print(f"MISMATCH {m.name} {os.path.getsize(p)} != {m.size}")
        print(f"size_mismatch={bad}")

if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit("usage: unpack_tar.py <archive> <outdir>")
    main(sys.argv[1], sys.argv[2])
