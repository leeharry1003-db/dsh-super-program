#!/usr/bin/env python3
"""解码 NScripter 脚本文件。

NScripter/ONScripter 的 `nscript.dat` 通常不是二进制格式，而是整份明文脚本
逐字节 XOR 0x84 的结果（一种极轻的"防呆"混淆，不是加密）。本工具：
  1. 自动判断是否需要 XOR 0x84（用可打印字符比例与命令词命中率打分）；
  2. 解码后按脚本实际编码（cp932 / utf-8 / latin-1）输出 UTF-8；
  3. 打印检测报告，便于在对账时记录。

用法: nscript_decode.py <nscript.dat> [out.txt]
"""
import sys, os, codecs

XOR = 0x84
CANDIDATES = ["cp932", "shift_jis", "utf-8", "utf-16", "latin-1"]


def score_text(data: bytes) -> float:
    """粗打分：可打印 ASCII/常见日文/换行的比例 + 行首命令词命中。"""
    if not data:
        return 0.0
    printable = sum(1 for b in data if 0x20 <= b <= 0x7E or b in (0x09, 0x0A, 0x0D) or b >= 0x81)
    ratio = printable / len(data)
    head = data[:200000]
    hits = 0
    for token in (b"\nprint", b"\nclick", b"\nbg", b"\nld", b"\n*define", b"\n*start", b"\ngoto"):
        hits += head.count(token)
    return ratio + min(hits, 50) / 100.0


def decode(raw: bytes):
    plain = score_text(raw)
    xored = score_text(bytes(b ^ XOR for b in raw))
    if xored > plain + 0.01:
        return bytes(b ^ XOR for b in raw), "xor0x84", plain, xored
    return raw, "plain", plain, xored


def to_text(data: bytes):
    best = None
    for enc in CANDIDATES:
        try:
            t = data.decode(enc)
        except Exception:
            continue
        bad = sum(1 for ch in t[:200000] if ch == "\ufffd" or (ord(ch) < 32 and ch not in "\r\n\t"))
        if best is None or bad < best[0]:
            best = (bad, enc, t)
        if bad == 0:
            break
    return best[1], best[2]


def main(src, dst=None):
    raw = open(src, "rb").read()
    data, mode, s_plain, s_xor = decode(raw)
    enc, text = to_text(data)
    lines = text.count("\n") + 1
    labels = sum(1 for ln in text.splitlines() if ln.startswith("*"))
    report = {
        "file": os.path.basename(src),
        "size": len(raw),
        "mode": mode,
        "score_plain": round(s_plain, 3),
        "score_xor": round(s_xor, 3),
        "encoding": enc,
        "lines": lines,
        "labels": labels,
        "first_line": text.splitlines()[0][:120] if text else "",
    }
    if dst:
        with open(dst, "w", encoding="utf-8") as f:
            f.write(text)
    print("\n".join(f"{k}: {v}" for k, v in report.items()))
    return report


if __name__ == "__main__":
    if len(sys.argv) < 2:
        raise SystemExit("usage: nscript_decode.py <nscript.dat> [out.txt]")
    main(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else None)
