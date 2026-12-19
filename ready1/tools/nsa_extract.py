#!/usr/bin/env python3
"""NScripter/ONScripter `arc.nsa` 归档解析与导出。

格式（由 2005 年 insani 版 onscripter 的符号反推，见 docs/04）：
    [u16 BE] 文件数
    [u32 BE] 数据区基址（= 索引结束位置）
    重复 entry：
        name\\0                    文件名（分隔符为 '\\'，引擎内部会转成 '/' 或直接使用）
        [u8]    压缩方式           0=原样；1=SPB（NScripter 自带 BMP 压缩）
        [u32 BE] 相对偏移          绝对偏移 = 基址 + 相对偏移
        [u32 BE] 存储长度
        [u32 BE] 解压后长度

SPB 解码：4 字节头 (BE u16 宽, BE u16 高)，随后按 3 个通道平面依次用
MSB-first 位流每像素读 8 bit，写入 24bpp BMP（行长 4 字节对齐，行序自下而上、
左右交替）。本工具实现完整解码，输出可直接打开的 .bmp。

用法:
  nsa_extract.py <arc.nsa> <outdir> [--verify] [--no-spb]
"""
import os
import struct
import sys


class Archive:
    def __init__(self, path):
        self.data = open(path, "rb").read()
        d = self.data
        self.count = struct.unpack(">H", d[0:2])[0]
        self.base = struct.unpack(">I", d[2:6])[0]
        self.entries = []
        o = 6
        for _ in range(self.count):
            j = d.index(b"\x00", o)
            name = d[o:j].decode("latin1")
            comp = d[j + 1]
            off = struct.unpack(">I", d[j + 2:j + 6])[0] + self.base
            size = struct.unpack(">I", d[j + 6:j + 10])[0]
            dsize = struct.unpack(">I", d[j + 10:j + 14])[0]
            self.entries.append(dict(name=name, comp=comp, off=off, size=size, dsize=dsize))
            o = j + 14
        self.index_end = o

    def payload(self, e):
        return self.data[e["off"]:e["off"] + e["size"]]


def spb_decode(payload):
    """SPB -> 24bpp BMP bytes。"""
    d = payload
    w = struct.unpack(">H", d[0:2])[0]
    h = struct.unpack(">H", d[2:4])[0]
    row = (w * 3 + 3) & ~3
    size = row * h
    bmp = bytearray(0x36 + size)
    # BMP file header
    bmp[0:2] = b"BM"
    bmp[2:6] = struct.pack("<I", 0x36 + size)
    bmp[10:14] = struct.pack("<I", 0x36)
    bmp[14:18] = struct.pack("<I", 40)
    bmp[18:22] = struct.pack("<i", w)
    bmp[22:26] = struct.pack("<i", h)
    bmp[26:28] = struct.pack("<H", 1)
    bmp[28:30] = struct.pack("<H", 24)
    bmp[34:38] = struct.pack("<I", size)

    # 位流：MSB-first，逐像素 8 bit，三通道平面
    pos = 4
    mask = 0

    def getbit(n):
        nonlocal pos, mask
        v = 0
        for _ in range(n):
            if mask == 0:
                mask = 0x80
                if pos >= len(d):
                    return -1
                cur = d[pos]
                pos += 1
            else:
                cur = d[pos - 1]
            v = (v << 1) | (1 if (cur & mask) else 0)
            mask >>= 1
        return v

    # 引擎的行指针是"逐行回退 + 奇数行反向"的游程写：等价于
    #   y=0 写在 BMP 最后一行、且奇数行水平镜像。
    # 这里直接按该映射写入，保证与引擎显示一致。
    px = bytearray(w * h)
    for plane in range(3):
        for i in range(w * h):
            b = getbit(8)
            px[i] = 0 if b < 0 else b
        for y in range(h):
            base = 0x36 + row * (h - 1 - y) + plane
            if y % 2 == 0:
                for x in range(w):
                    bmp[base + 3 * x] = px[y * w + x]
            else:
                for x in range(w):
                    bmp[base + 3 * (w - 1 - x)] = px[y * w + x]
    return bytes(bmp)


def main(path, outdir, verify=False, decode_spb=True):
    ar = Archive(path)
    os.makedirs(outdir, exist_ok=True)
    ok = 0
    failed = []
    for e in ar.entries:
        rel = e["name"].replace("\\", "/")
        dst = os.path.join(outdir, rel)
        os.makedirs(os.path.dirname(dst) or outdir, exist_ok=True)
        payload = ar.payload(e)
        if e["comp"] == 1 and decode_spb:
            try:
                payload = spb_decode(payload)
            except Exception as ex:
                failed.append((e["name"], str(ex)))
                continue
        with open(dst, "wb") as f:
            f.write(payload)
        ok += 1
    print(f"files={ar.count} base=0x{ar.base:x} index_end=0x{ar.index_end:x} "
          f"index_matches_base={ar.index_end == ar.base} exported={ok} failed={len(failed)}")
    if verify:
        bad_range = [e for e in ar.entries if e["off"] + e["size"] > len(ar.data)]
        s = sorted(ar.entries, key=lambda x: x["off"])
        overlap = [(a["name"], b["name"]) for a, b in zip(s, s[1:]) if a["off"] + a["size"] > b["off"]]
        gaps = [b["off"] - (a["off"] + a["size"]) for a, b in zip(s, s[1:])]
        print(f"out_of_range={len(bad_range)} overlaps={len(overlap)} gap_sum={sum(gaps)} "
              f"data_bytes={sum(e['size'] for e in ar.entries)} region={len(ar.data) - ar.base}")
    for n, msg in failed[:5]:
        print("FAIL", n, msg)


if __name__ == "__main__":
    a = sys.argv[1:]
    if len(a) < 2:
        raise SystemExit("usage: nsa_extract.py <arc.nsa> <outdir> [--verify] [--no-spb]")
    main(a[0], a[1], "--verify" in a, "--no-spb" not in a)
