#!/usr/bin/env python3
"""NSA/Sar 归档格式探测器：只读、只报告，不改文件。

用于"先看清再动手"：打印文件头、猜测条目数、扫描可读文件名、
对候选布局打分，最后给出建议的解析参数。
用法: nsa_probe.py <arc.nsa>
"""
import sys, os, struct, re, string


def hexdump(b, base=0, limit=512):
    out = []
    for i in range(0, min(len(b), limit), 16):
        chunk = b[i:i + 16]
        hexs = " ".join(f"{x:02x}" for x in chunk)
        asc = "".join(chr(x) if 32 <= x < 127 else "." for x in chunk)
        out.append(f"{base + i:08x}  {hexs:<47}  {asc}")
    return "\n".join(out)


def readable_runs(data, minlen=4):
    runs = []
    for m in re.finditer(rb"[ -~]{%d,}" % minlen, data):
        runs.append((m.start(), m.group().decode("latin1")))
    return runs


def u32s(data, off=0, n=16):
    return [struct.unpack("<I", data[off + 4 * i:off + 4 * i + 4])[0] for i in range(n)
            if off + 4 * i + 4 <= len(data)]


def main(path):
    data = open(path, "rb").read()
    size = len(data)
    print(f"file={path} size={size}")
    print(f"magic={data[:4]!r}")
    print("\n--- header hexdump ---")
    print(hexdump(data, 0, 256))
    print("\n--- 可读字符串片段（前 20）---")
    for off, s in readable_runs(data[:1 << 20])[:20]:
        print(f"  {off:08x}  {s[:80]!r}")
    print("\n--- 头部 u32（小端）---")
    for i, v in enumerate(u32s(data, 0, 24)):
        print(f"  [{i:2d}] @0x{4*i:04x} = {v} (0x{v:x})")
    # 统计 0x84 XOR 后是否出现文件名
    x = bytes(b ^ 0x84 for b in data[:1 << 16])
    hits = [m.group().decode("latin1") for m in re.finditer(rb"[ -~]{5,}", x)]
    print(f"\nXOR0x84 后头部可读片段数={len(hits)} 样例={hits[:8]}")
    # 判断是否像 'NSA' + 1a 布局
    if data[:3] == b"NSA" and size > 16 and data[3:8] == b"\x1a\0\0\0\0":
        print("\n看起来是 NSA 头：'NSA\\x1a' + 4字节 0")
    print("\n建议：把上面的 u32 与文件偏移对照，确认 [count][offset,size,name] 的排列，"
          "再用 nsa_extract.py --layout <候选> 试解。")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("usage: nsa_probe.py <arc.nsa>")
    main(sys.argv[1])
