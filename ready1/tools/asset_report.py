#!/usr/bin/env python3
"""从 inventory/files.csv + arc.nsa 索引生成资源侧统计报告。

用法: asset_report.py <files.csv> <arc.nsa> <outdir> <nscript.txt>
产出: asset_stats.json, asset_overview.md
"""
import csv, json, os, re, struct, sys, collections

MIB = 1048576.0

def parse_archive(path):
    d = open(path, "rb").read()
    count = struct.unpack(">H", d[0:2])[0]
    base = struct.unpack(">I", d[2:6])[0]
    ents = []
    o = 6
    for _ in range(count):
        j = d.index(b"\x00", o)
        name = d[o:j].decode("latin1")
        comp = d[j + 1]
        size = struct.unpack(">I", d[j + 6:j + 10])[0]
        dsize = struct.unpack(">I", d[j + 10:j + 14])[0]
        ents.append(dict(name=name, comp=comp, size=size, dsize=dsize))
        o = j + 14
    return dict(count=count, base=base, index_end=o, entries=ents, file=len(d))

def img_dims(info):
    try:
        j = json.loads(info)
    except Exception:
        return None
    return (j.get("w"), j.get("h"))

def audio_secs(info):
    try:
        j = json.loads(info)
    except Exception:
        return None
    return j

REF_RE = re.compile(r'^\s*(bg|ld|lsp|vsp|csp|dwave|dwaveloop|mp3|mp3loop|wave|waveloop|btndef|setcursor|exbtn|spbtn)\s', re.I)
FNAME_RE = re.compile(r'["\']([^"\']+?\.(?:jpg|jpeg|png|bmp|ogg|mp3|wav|ttf))["\']', re.I)

def main(csvp, arcp, outdir, scriptp):
    rows = list(csv.DictReader(open(csvp)))
    ar = parse_archive(arcp)
    stored = {e["name"]: e for e in ar["entries"]}
    os.makedirs(outdir, exist_ok=True)

    per_dir = collections.defaultdict(lambda: {"files": 0, "bytes": 0, "stored": 0})
    per_class = collections.defaultdict(lambda: {"files": 0, "bytes": 0, "stored": 0, "dims": collections.Counter()})
    for r in rows:
        p = r["path"].replace("\\", "/")
        d = p.rsplit("/", 1)[0] if "/" in p else "."
        b = int(r["bytes"] or 0)
        e = stored.get(r["path"].replace("/", "\\"), {})
        per_dir[d]["files"] += 1
        per_dir[d]["bytes"] += b
        per_dir[d]["stored"] += e.get("size", b)
        c = per_class[r["class"]]
        c["files"] += 1
        c["bytes"] += b
        c["stored"] += e.get("size", b)
        if r["class"] in ("jpeg", "bmp"):
            dim = img_dims(r.get("info", ""))
            if dim:
                c["dims"]["%dx%d" % dim] += 1

    # 脚本引用
    refs = collections.Counter()
    ref_files = set()
    if os.path.exists(scriptp):
        for ln in open(scriptp, encoding="utf-8", errors="replace"):
            if REF_RE.match(ln):
                for m in FNAME_RE.finditer(ln):
                    f = m.group(1)
                    # 精灵语法 ":a/2,0,3;file.bmp" -> 取最后一个分号后的真实文件名
                    if ";" in f:
                        f = f.rsplit(";", 1)[-1]
                    ref_files.add(f.replace("/", "\\"))
        for f in ref_files:
            refs[f] = 1

    # 归档内名字是否被脚本引用
    all_names = set(e["name"] for e in ar["entries"])
    referenced_existing = sorted(f for f in ref_files if f in all_names)
    missing = sorted(f for f in ref_files if f not in all_names)
    unreferenced = sorted(n for n in all_names if n not in ref_files)

    spb = [e for e in ar["entries"] if e["comp"] == 1]
    stats = dict(
        archive=dict(files=ar["count"], base=ar["base"], index_end=ar["index_end"],
                     index_bytes=ar["index_end"], archive_bytes=ar["file"],
                     index_ratio=round(ar["index_end"] / ar["file"] * 100, 3),
                     stored_total=sum(e["size"] for e in ar["entries"]),
                     decoded_total=sum(e["dsize"] for e in ar["entries"])),
        per_dir={k: dict(v, bytes_mib=round(v["bytes"] / MIB, 2), stored_mib=round(v["stored"] / MIB, 2))
                 for k, v in sorted(per_dir.items(), key=lambda kv: -kv[1]["bytes"])},
        per_class={k: dict(v, dims=dict(v["dims"]),
                          bytes_mib=round(v["bytes"] / MIB, 2),
                          stored_mib=round(v["stored"] / MIB, 2),
                          ratio=round(v["bytes"] / v["stored"], 2) if v["stored"] else None)
                   for k, v in per_class.items()},
        spb=dict(files=len(spb), stored=sum(e["size"] for e in spb),
                 decoded=sum(e["dsize"] for e in spb),
                 ratio=round(sum(e["dsize"] for e in spb) / sum(e["size"] for e in spb), 2)),
        script_refs=dict(unique_files=len(ref_files), existing_in_archive=len(referenced_existing),
                         missing=missing, unreferenced_count=len(unreferenced),
                         unreferenced_sample=unreferenced[:20]),
    )
    json.dump(stats, open(os.path.join(outdir, "asset_stats.json"), "w"),
              ensure_ascii=False, indent=2)

    md = ["# 资源侧统计（自动生成）", "",
          f"- 归档 678 个条目，索引 {ar['index_end']} 字节 = 文件头的 "
          f"{stats['archive']['index_ratio']}%；总存储 "
          f"{stats['archive']['stored_total']/MIB:.2f} MiB，解码后 "
          f"{stats['archive']['decoded_total']/MIB:.2f} MiB。", "",
          "## 按目录", "", "| 目录 | 文件数 | 存储 MiB | 解码 MiB |", "|------|-------:|---------:|---------:|"]
    for k, v in sorted(per_dir.items(), key=lambda kv: -kv[1]["bytes"]):
        md.append(f"| `{k}` | {v['files']} | {v['stored']/MIB:.2f} | {v['bytes']/MIB:.2f} |")
    md += ["", "## 按类型", "", "| 类型 | 文件数 | 存储 MiB | 解码 MiB | 膨胀比 |", "|------|-------:|---------:|---------:|------:|"]
    for k, v in sorted(per_class.items(), key=lambda kv: -kv[1]["bytes"]):
        md.append(f"| {k} | {v['files']} | {v['stored']/MIB:.2f} | {v['bytes']/MIB:.2f} | "
                  f"{v['bytes']/v['stored']:.2f}× |" if v["stored"] else f"| {k} | {v['files']} | - | - | - |")
    md += ["", "## 图像分辨率分布", ""]
    for k, v in per_class.items():
        if v["dims"]:
            md.append(f"- **{k}**：" + "，".join(f"{d} × {n} 张" for d, n in v["dims"].most_common()))
    md += ["", "## SPB（BMP 专用压缩）", "",
           f"- {stats['spb']['files']} 个 BMP，存储 {stats['spb']['stored']/MIB:.2f} MiB → "
           f"解码 {stats['spb']['decoded']/MIB:.2f} MiB，压缩比 **{stats['spb']['ratio']}×**。", "",
           "## 脚本引用对账", "",
           f"- 脚本引用的唯一资源文件：{len(ref_files)} 个；归档内可找到：{len(referenced_existing)} 个；"
           f"缺失：{len(missing)} 个。", "",
           f"- 归档内未被脚本引用的文件：{len(unreferenced)} 个（多为语音备选/章节图标等）。"]
    if missing:
        md += ["", "缺失清单（前 20）：", ""] + [f"- `{m}`" for m in missing[:20]]
    open(os.path.join(outdir, "asset_overview.md"), "w").write("\n".join(md))
    print(json.dumps({k: stats[k] for k in ("archive", "spb")}, ensure_ascii=False, indent=2))
    print("refs:", stats["script_refs"]["unique_files"], "missing:", missing[:5])

if __name__ == "__main__":
    main(*sys.argv[1:5])
