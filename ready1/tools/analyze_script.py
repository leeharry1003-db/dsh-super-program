#!/usr/bin/env python3
"""对解码后的 NScripter 脚本做结构化统计（针对 insani 英化版的双语布局）。

本作脚本的书写约定（拆解时实测）：
  *label        标签（跳转目标）
  ;...          注释行 —— 英化组把日文原文整段保留为注释
  `...          英文译文/叙述正文（前缀反引号是英化版对文本行的标记）
  !sd / !s85    行内指令（文本速度/演出控制）
  bgm/dwave/bg  功能指令
  ~             场景/文本分隔标记

产出（默认 analysis/）：
  script_stats.json     统计总表
  script_structure.md   人读结构概览
  label_graph.dot       标签跳转图
  commands.txt          实测指令频次表
"""
import sys, os, re, json, collections, argparse

def parse(lines):
    stats = dict(lines=len(lines), labels=[], comments=0, comment_chars=0,
                 text_lines=0, text_chars=0, directives=collections.Counter(),
                 commands=collections.Counter(), other=0, separators=0)
    label_chars = collections.Counter()
    label_cmds = collections.Counter()
    edges = []
    branch_points = []
    scenes = collections.Counter()
    cur = None
    for idx, raw in enumerate(lines):
        s = raw.strip()
        if not s:
            continue
        if s.startswith(";;") or s.startswith(";"):
            stats["comments"] += 1
            stats["comment_chars"] += len(re.sub(r"\\$", "", s))
            continue
        if s.startswith("*"):
            cur = s[1:].strip()
            stats["labels"].append(cur)
            continue
        if s.startswith("`"):
            body = re.sub(r"\\$", "", s)
            stats["text_lines"] += 1
            stats["text_chars"] += len(body) - 1
            if cur:
                label_chars[cur] += len(body) - 1
            continue
        if s.startswith("!"):
            stats["directives"][s.split()[0]] += 1
            continue
        if s.startswith("~"):
            stats["separators"] += 1
            continue
        tok = re.split(r"[\s,\"]", s)[0].lower()
        stats["commands"][tok] += 1
        if cur:
            label_cmds[cur] += 1
        if tok == "bg" or tok == "ld" or tok == "l":
            scenes[tok] += 1
        if tok in ("goto", "jumpb", "jumpf", "gosub", "resume"):
            m = re.search(r"\*([^\s,]+)\s*$", s)
            if m:
                edges.append((cur or "<top>", m.group(1), tok, idx))
        if tok in ("select", "gsel", "menu", "csel", "btndef", "cellcheckspbtn"):
            branch_points.append({"label": cur, "line": idx, "cmd": tok, "text": s[:120]})
    stats["num_labels"] = len(stats["labels"])
    stats["command_total"] = sum(stats["commands"].values())
    stats["command_distinct"] = len(stats["commands"])
    stats["avg_chars_per_text_line"] = round(stats["text_chars"] / stats["text_lines"], 1) if stats["text_lines"] else 0
    stats["edges"] = edges
    stats["branch_points"] = branch_points
    stats["scenes"] = dict(scenes)
    stats["label_chars"] = label_chars
    stats["label_cmds"] = label_cmds
    return stats

def main(src, outdir):
    os.makedirs(outdir, exist_ok=True)
    lines = open(src, encoding="utf-8", errors="replace").read().splitlines()
    st = parse(lines)
    out = {k: v for k, v in st.items()
           if k not in ("edges", "branch_points", "label_chars", "label_cmds")}
    out["top_commands"] = st["commands"].most_common(50)
    out["top_labels_by_chars"] = st["label_chars"].most_common(30)
    out["scene_commands"] = st["scenes"]
    json.dump(out, open(os.path.join(outdir, "script_stats.json"), "w"),
              ensure_ascii=False, indent=2)
    with open(os.path.join(outdir, "label_graph.dot"), "w") as f:
        f.write("digraph nscript {\n  rankdir=LR;\n")
        for a, b, kind, idx in st["edges"]:
            f.write(f'  "{a}" -> "{b}" [label="{kind}"];\n')
        f.write("}\n")
    with open(os.path.join(outdir, "commands.txt"), "w") as f:
        for k, v in st["commands"].most_common():
            f.write(f"{k}\t{v}\n")
        f.write("\n# 行内指令（! 前缀）\n")
        for k, v in st["directives"].most_common():
            f.write(f"{k}\t{v}\n")
    md = ["# 脚本结构概览（自动生成）", "",
          f"- 脚本物理行数：**{st['lines']}**",
          f"- 标签（label）：**{st['num_labels']}**",
          f"- 功能指令行：**{st['command_total']}**（{st['command_distinct']} 种）",
          f"- 英文正文行：**{st['text_lines']}**，字符数：**{st['text_chars']}**，平均 {st['avg_chars_per_text_line']} 字符/行",
          f"- 注释行（保留的日文原文）：**{st['comments']}**，字符数：**{st['comment_chars']}**",
          f"- 行内指令（!前缀）：{sum(st['directives'].values())}",
          f"- 场景/文本分隔 '~'：{st['separators']}",
          f"- 跳转边（goto/jumpb/gosub 等）：{len(st['edges'])}",
          f"- UI/按钮类交互点（btndef/cellcheckspbtn 等，非剧情分支）：{len(st['branch_points'])}",
          "", "## 功能指令频次 Top 30", "", "| 指令 | 次数 |", "|------|------|"]
    for k, v in st["commands"].most_common(30):
        md.append(f"| `{k}` | {v} |")
    md += ["", "## 文本量最大的标签 Top 20", "", "| 标签 | 字符数 | 指令数 |", "|------|--------|--------|"]
    for l, c in st["label_chars"].most_common(20):
        md.append(f"| `{l}` | {c} | {st['label_cmds'][l]} |")
    md += ["", "## 媒体切换指令", "", "| 指令 | 次数 |", "|------|------|"]
    for k, v in st["scenes"].items():
        md.append(f"| `{k}` | {v} |")
    md += ["", "## 跳转边（前 40）", "", "| 源 | 目标 | 指令 |", "|----|------|------|"]
    for a, b, k, i in st["edges"][:40]:
        md.append(f"| `{a}` | `{b}` | `{k}` |")
    open(os.path.join(outdir, "script_structure.md"), "w").write("\n".join(md))
    print(json.dumps(out, ensure_ascii=False, indent=2)[:1200])

if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("src"); ap.add_argument("outdir")
    a = ap.parse_args()
    main(a.src, a.outdir)
