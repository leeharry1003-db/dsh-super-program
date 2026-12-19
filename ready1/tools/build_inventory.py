#!/usr/bin/env python3
"""生成资源清单与格式统计（不依赖第三方库）。

解析 PNG/JPEG/BMP/OGG/WAV/TTF 的头部信息；对其它文件做 magic 分类。
输出：
  inventory/files.csv        相对路径,字节数,分类,扩展名
  inventory/files.md         可读清单（按分类分组）
  inventory/format_stats.json 汇总统计
  inventory/hashes.csv       每个文件的 md5（用于对账）
"""
import sys, os, csv, json, hashlib, struct, collections

def md5(path, limit=None):
    h = hashlib.md5()
    with open(path, "rb") as f:
        while True:
            b = f.read(1 << 20)
            if not b: break
            h.update(b)
    return h.hexdigest()

def png_info(p):
    with open(p, "rb") as f:
        d = f.read(26)
    if len(d) < 26 or d[:8] != b"\x89PNG\r\n\x1a\n": return None
    w, h = struct.unpack(">II", d[16:24])
    depth, ctype = d[24], d[25]
    colors = {0: "gray", 2: "rgb", 3: "palette", 4: "gray+alpha", 6: "rgba"}
    return {"kind": "png", "w": w, "h": h, "depth": depth,
            "ctype": colors.get(ctype, str(ctype)), "alpha": ctype in (4, 6)}

def jpeg_info(p):
    with open(p, "rb") as f:
        d = f.read()
    if d[:2] != b"\xff\xd8": return None
    i = 2; comps = None; w = h = None; progressive = False
    while i < len(d) - 9:
        if d[i] != 0xFF: i += 1; continue
        m = d[i + 1]
        if m in (0xD8, 0xD9) or 0xD0 <= m <= 0xD7: i += 2; continue
        ln = struct.unpack(">H", d[i + 2:i + 4])[0]
        if m in (0xC0, 0xC1, 0xC2):
            h, w = struct.unpack(">HH", d[i + 5:i + 9])
            comps = d[i + 9]
            progressive = m == 0xC2
            break
        i += 2 + ln
    return {"kind": "jpeg", "w": w, "h": h, "comps": comps, "progressive": progressive}

def bmp_info(p):
    with open(p, "rb") as f:
        d = f.read(30)
    if d[:2] != b"BM": return None
    w, h = struct.unpack("<ii", d[18:26])
    bpp = struct.unpack("<H", d[28:30])[0]
    return {"kind": "bmp", "w": w, "h": abs(h), "bpp": bpp}

def ogg_info(p):
    with open(p, "rb") as f:
        head = f.read(1 << 16)
        f.seek(0, 2); size = f.tell()
        f.seek(max(0, size - (1 << 16))); tail = f.read()
    if head[:4] != b"OggS": return None
    rate = ch = None; codec = "vorbis"
    j = head.find(b"\x01vorbis")
    if j >= 0:
        ch = head[j + 11]; rate = struct.unpack("<I", head[j + 12:j + 16])[0]
    elif head.find(b"OpusHead") >= 0:
        codec = "opus"; j = head.find(b"OpusHead"); ch = head[j + 9]
        rate = struct.unpack("<I", head[j + 12:j + 16])[0]
    gran = 0
    k = tail.rfind(b"OggS")
    if k >= 0 and len(tail) >= k + 14:
        gran = struct.unpack("<Q", tail[k + 6:k + 14])[0]
    dur = round(gran / rate, 2) if rate else None
    return {"kind": "ogg", "codec": codec, "rate": rate, "ch": ch, "duration": dur}

def wav_info(p):
    with open(p, "rb") as f:
        d = f.read(1 << 16)
        size = os.path.getsize(p)
    if d[:4] != b"RIFF" or d[8:12] != b"WAVE": return None
    i = 12; rate = ch = bits = None; data_len = None; fmt_tag = None
    while i + 8 <= len(d):
        cid = d[i:i + 4]; ln = struct.unpack("<I", d[i + 4:i + 8])[0]
        if cid == b"fmt ":
            fmt_tag, ch, rate, brate, _, bits = struct.unpack("<HHIIHH", d[i + 8:i + 24])
        elif cid == b"data":
            data_len = ln
            break
        i += 8 + ln + (ln & 1)
    dur = None
    if rate and ch and bits and data_len:
        dur = data_len / (rate * ch * bits / 8)
    return {"kind": "wav", "rate": rate, "ch": ch, "bits": bits,
            "pcm": fmt_tag == 1, "duration": round(dur, 2) if dur else None}

MP3_BITRATES = {
    (3, 1): [0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320, 0],   # MPEG1 L3
    (3, 2): [0, 32, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320, 384, 0],  # MPEG1 L2
    (3, 3): [0, 32, 64, 96, 128, 160, 192, 224, 256, 288, 320, 352, 384, 416, 448, 0],
    (2, 1): [0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160, 0],       # MPEG2 L3
    (0, 1): [0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160, 0],       # MPEG2.5 L3
}
MP3_RATES = {3: [44100, 48000, 32000], 2: [22050, 24000, 16000], 0: [11025, 12000, 8000]}


def mp3_info(p):
    """解析首帧头：版本/层/比特率/采样率/声道，并估算时长。"""
    with open(p, "rb") as f:
        d = f.read(1 << 18)
        size = os.path.getsize(p)
    if d[:3] == b"ID3":
        sz = struct.unpack(">I", d[6:10])[0] if len(d) >= 10 else 0
        start = 10 + ((sz & 0x7F) << 21 | (d[7] & 0x7F) << 14 | (d[8] & 0x7F) << 7 | (d[9] & 0x7F))
    else:
        start = 0
    i = start
    while i + 4 < len(d):
        if d[i] == 0xFF and (d[i + 1] & 0xE0) == 0xE0:
            h = d[i + 1]; vbits = (h >> 3) & 0x03; lbit = (h >> 1) & 0x03
            layer = 4 - lbit  # 01->LayerIII, 10->LayerII, 11->LayerI
            b = d[i + 2]; br_idx = (b >> 4) & 0x0F; sr_idx = (b >> 2) & 0x03
            mode = (d[i + 3] >> 6) & 0x03
            tbl = MP3_BITRATES.get((vbits, lbit))
            if tbl and 1 <= br_idx <= 14 and sr_idx != 3:
                kbps = tbl[br_idx]
                rate = MP3_RATES.get(vbits, [44100, 48000, 32000])[sr_idx]
                dur = (size - start) * 8 / (kbps * 1000)
                return {"kind": "mp3", "mpeg": {3: 1, 2: 2, 0: 2.5}.get(vbits),
                        "layer": layer, "kbps": kbps, "rate": rate,
                        "ch": 1 if mode == 3 else 2, "duration": round(dur, 1),
                        "vbr_hint": tbl is None}
        i += 1
    return {"kind": "mp3", "note": "no frame sync found"}

def ttf_info(p):
    with open(p, "rb") as f:
        d = f.read(12)
        if len(d) < 12: return None
        tag = d[:4]
        if tag not in (b"\x00\x01\x00\x00", b"true", b"OTTO"): return None
        n = struct.unpack(">H", d[4:6])[0]
        tables = []
        for _ in range(n):
            e = f.read(16)
            if len(e) < 16: break
            tables.append(e[:4].decode("latin1"))
        nglyph = None
        if "maxp" in tables:
            off = None
            f.seek(12)
            for _ in range(n):
                e = f.read(16)
                if e[:4] == b"maxp":
                    off, ln = struct.unpack(">II", e[8:16]); break
            if off:
                f.seek(off); mp = f.read(6)
                if len(mp) >= 6: nglyph = struct.unpack(">H", mp[4:6])[0]
        return {"kind": "ttf", "tables": len(tables), "glyphs": nglyph}

MAGIC = [
    (b"\x89PNG", "png"), (b"\xff\xd8\xff", "jpeg"), (b"BM", "bmp"),
    (b"OggS", "ogg"), (b"RIFF", "riff"), (b"\x00\x01\x00\x00", "ttf"),
    (b"ID3", "mp3"), (b"\xff\xfb", "mp3"), (b"\xff\xf3", "mp3"), (b"\xff\xf2", "mp3"),
    (b"true", "ttf"), (b"OTTO", "ttf"), (b"NSA", "nsa"), (b"Sar", "sar"),
    (b"NS2", "ns2"), (b"PK\x03\x04", "zip"), (b"BZh", "bz2"),
]

def classify(name, data):
    for m, k in MAGIC:
        if data.startswith(m): return k
    ext = os.path.splitext(name)[1].lower()
    return {".txt": "text", ".dat": "dat", ".nsa": "nsa", ".ttf": "ttf",
            ".ogg": "ogg", ".wav": "wav", ".jpg": "jpeg", ".png": "png",
            ".mp3": "mp3", ".bmp": "bmp"}.get(ext, "unknown")

def walk(root):
    for dp, _, fns in os.walk(root):
        for fn in fns:
            yield os.path.join(dp, fn)

def main(roots, invdir, anadir):
    os.makedirs(invdir, exist_ok=True)
    roots = roots
    rows = []
    stats = collections.Counter()
    by_class = collections.defaultdict(list)
    for root in roots:
        for p in walk(root):
            rel = os.path.relpath(p, root)
            size = os.path.getsize(p)
            with open(p, "rb") as f: head = f.read(16)
            cls = classify(p, head)
            info = None
            if cls == "png": info = png_info(p)
            elif cls == "jpeg": info = jpeg_info(p)
            elif cls == "mp3": info = mp3_info(p)
            elif cls == "bmp": info = bmp_info(p)
            elif cls == "ogg": info = ogg_info(p)
            elif cls in ("wav", "riff"): info = wav_info(p)
            if cls == "riff" and info: cls = "wav"
            elif cls == "ttf": info = ttf_info(p)
            rows.append({"root": os.path.basename(root.rstrip("/")), "path": rel, "bytes": size,
                         "class": cls, "ext": os.path.splitext(p)[1].lower(),
                         "md5": md5(p), "info": json.dumps(info, ensure_ascii=False) if info else ""})
            stats[cls] += 1
            by_class[cls].append((rel, size, info))
    rows.sort(key=lambda r: (r["class"], -r["bytes"]))
    with open(os.path.join(invdir, "files.csv"), "w", newline="") as f:
        w = csv.DictWriter(f, fieldnames=["root", "path", "bytes", "class", "ext", "md5", "info"])
        w.writeheader(); w.writerows(rows)
    with open(os.path.join(invdir, "hashes.csv"), "w", newline="") as f:
        w = csv.writer(f); w.writerow(["path", "bytes", "md5"])
        for r in rows: w.writerow([r["path"], r["bytes"], r["md5"]])
    total = sum(r["bytes"] for r in rows)
    summ = {"files": len(rows), "bytes": total,
            "by_class": {k: {"count": v, "bytes": sum(s for _, s, _ in by_class[k])}
                         for k, v in stats.items()}}
    with open(os.path.join(invdir, "format_stats.json"), "w") as f:
        json.dump(summ, f, ensure_ascii=False, indent=2)
    # 可读清单
    lines = ["# 资源清单（自动生成）", "", f"- 文件总数：{len(rows)}", f"- 总字节：{total}（{total/1048576:.1f} MiB）", ""]
    for k in sorted(by_class, key=lambda x: -stats[x]):
        items = sorted(by_class[k], key=lambda t: -t[1])
        lines.append(f"## {k}（{len(items)} 个，{sum(s for _, s, _ in items)} 字节）")
        lines.append("")
        lines.append("| 文件 | 字节 | 规格 |")
        lines.append("|------|------|------|")
        for rel, size, info in items[:400]:
            spec = ""
            if info:
                spec = ", ".join(f"{a}={b}" for a, b in info.items() if a != "kind")
            lines.append(f"| `{rel}` | {size} | {spec} |")
        lines.append("")
    with open(os.path.join(invdir, "files.md"), "w") as f:
        f.write("\n".join(lines))
    print(json.dumps(summ, ensure_ascii=False, indent=2))

if __name__ == "__main__":
    if len(sys.argv) < 4:
        raise SystemExit("usage: build_inventory.py <root...> -- <invdir> <anadir>")
    argv = sys.argv[1:]
    if "--" in argv:
        i = argv.index("--"); roots, rest = argv[:i], argv[i + 1:]
    else:
        roots, rest = argv[:-2], argv[-2:]
    main(roots, rest[0], rest[1])
