# ready1 · 经典 galgame 逆向解包与设计拆解蓝本

> 这是自研 galgame 的**参考对照蓝本**：只做学习拆解，不是复刻工程，不含原作任何可再利用素材。
> 所有结论都来自对一份真实发布物的静态解包；数字、清单、格式均可追溯到 `inventory/`、`analysis/` 与 `tools/`。

## 0. 一句话结论

《ナルキッソス / Narcissu》（2005，Stage-Nana，NScripter 引擎，96 MiB 免费发布）证明了：
**对话型游戏"让人想玩"不靠分支树，而靠「稳定的点击节奏 + 演出层的情绪标点 + 极短的进入成本」**；
它的工程侧同样克制：**单一归档随机读取 + 三层压缩阶梯 + 分轨混音 + 用演出遮罩错峰加载**——
96 MiB 的包承载了 175 MiB 素材，而引擎+字体+脚本在原目录里合计不到解包体积的 8%。

## 1. 这个文件夹怎么用

| 你是 | 先读 | 产出 |
|------|------|------|
| 策划 / 编剧 | `docs/05`（作者自述的设计复盘）、`docs/06`（核心玩法）、`docs/07`（叙事节奏） | 把"命题 → 减法 → 复盘"三段写进计划书 |
| 程序 | `docs/03`（包结构）、`docs/04`（脚本与归档格式）、`docs/08`（UI 实现）、`docs/10`（并行与加载） | 抄"工程约束"，不要抄代码 |
| 美术 / 音频 | `docs/09`（资源规格与管线） | 用规格表反推自己的资源规范与预算 |
| 主策 / 制作人 | `docs/11`（蓝本映射表）、`docs/12`（落地 checklist） | 立项评审逐项打勾 |

**最小用法**：先填 `docs/11-blueprint-mapping.md` 的对照表（2 小时可完成），
填不出来的格子就是计划书的空白点；再按需回各章看证据。

## 2. 目录

```
ready1/
├── README.md                          ← 你在这里
├── .gitignore                         ← 排除 _work/（原始包、解包产物、导出资源均不入库）
├── docs/
│   ├── 01-why-narcissu.md             选型依据、发布物信息、合规边界
│   ├── 02-unpack-toolchain.md         解包方法论：分层模型、工具链、四重对账
│   ├── 03-package-structure.md        安装包结构、目录分类、体积与冗余对账
│   ├── 04-engine-script-format.md     引擎、nscript 脚本格式、arc.nsa 归档格式（逆向结果）
│   ├── 05-author-design-notes.md      ★ 原作内置的设计文档（作者自述「制作概念」）
│   ├── 06-core-gameplay.md            核心玩法：把"玩"压缩成"读 + 点"
│   ├── 07-narrative-engineering.md    叙事工程：行宽、换图率、转场语汇、语音节奏
│   ├── 08-ui-and-interaction.md       界面与交互：窗口参数、菜单、热区、脚本化 UI
│   ├── 09-asset-pipeline.md           资源管线：图像/音频规格、命名、SPB 压缩、对账
│   ├── 10-small-package-engineering.md 小体积工程：压缩阶梯与"并行"的真实含义
│   ├── 11-blueprint-mapping.md        蓝本 → 项目计划书 的填空式对照表
│   └── 12-checklist.md                落地 checklist（立项 → 规格 → 生产 → 复盘）
├── inventory/                         自动生成：files.csv / files.md / hashes.csv / format_stats.json
├── analysis/                          自动生成：脚本统计、叙事统计、资源统计、标签图
├── tools/                             可复现脚本（见 §3）
└── _work/                             本地工作区（gitignore）：安装包、解包、解码脚本、导出资源
```

## 3. 工具链（全部为自研、无第三方依赖）

| 工具 | 作用 |
|------|------|
| `tools/fetch_game.py` | 并行分块、可断点续传的下载器（`--conns 8 --chunk 4MiB`） |
| `tools/unpack_tar.py` | tar/tar.bz2 解包 + 成员数/大小对账 |
| `tools/nscript_decode.py` | `nscript.dat` 的 XOR 0x84 还原（自动探测键值、编码、命令命中率） |
| `tools/nsa_probe.py` | `arc.nsa` 只读探测：magic、u32 表、ASCII 串、布局线索 |
| `tools/nsa_extract.py` | **完整解析 arc.nsa 并导出 678 个文件**，含 SPB→BMP 解码与结构对账 |
| `tools/build_inventory.py` | 资源清单：magic 分类 + 图像/音频/字体头解析 + MD5 + 汇总 |
| `tools/analyze_script.py` | 脚本结构化统计：标签、指令频次、文本量、跳转边、标签图 |
| `tools/asset_report.py` | 资源侧报告：按目录/类型统计、压缩比、脚本引用对账 |

复现（完整流程见 `docs/02`）：

```bash
cd ready1
python3 tools/fetch_game.py 'http://narcissu.gwathyr.net/NarcissuSetup[insani+Haeleth].tar.bz2' \
  _work/narcissu-linux.tar.bz2 --conns 8 --chunk 4194304
python3 tools/unpack_tar.py _work/narcissu-linux.tar.bz2 _work/extracted
python3 tools/nscript_decode.py _work/extracted/narcissu_web_edition/nscript.dat _work/nscript.txt
python3 tools/nsa_extract.py _work/extracted/narcissu_web_edition/arc.nsa _work/nsa_out --verify
python3 tools/build_inventory.py _work/nsa_out -- inventory analysis
python3 tools/analyze_script.py _work/nscript.txt analysis
python3 tools/asset_report.py inventory/files.csv _work/extracted/narcissu_web_edition/arc.nsa analysis _work/nscript.txt
```

## 4. 发布物与来源（可复现）

| 项 | 值 |
|----|----|
| 作品 | ナルキッソス / Narcissu（2005-08-02，免费发布） |
| 作者/社团 | Stage-Nana（片岡とも 等） |
| 英化 | insani × Hæleþes áwendende |
| 采用的包 | `NarcissuSetup[insani+Haeleth].tar.bz2`（x86 Linux 版，2005-08-25） |
| 大小 | 100,683,990 字节（96.0 MiB）；解包 130,865,064 字节（8 个成员） |
| 引擎 | NScripter（脚本 `nscript.dat` + 归档 `arc.nsa`），移植为 ONScripter（GPL，静态 ELF） |
| 归档 | 678 个文件；索引 18,074 字节（0.015%）；存储 120,699,515 字节；解码后 183,615,518 字节 |
| 官方页 | http://stage-nana.sakura.ne.jp/ · http://narcissu.insani.org/ |
| 镜像 | http://narcissu.gwathyr.net/ |

## 5. 合规声明

- 原始安装包与解包/导出产物**不入库**（`ready1/.gitignore` 已排除 `_work/`）。
- 仓库只保留分析文档、事实性清单（文件名/尺寸/哈希/统计）与自研脚本。
- 不搬运剧本原文、不重绘/采样素材；引用仅限论证所需的极短片段并注明出处。
- 官方授权要点：不改动压缩包内容即可自由转载（原文见 `docs/01`）。
- 对外分享本蓝本时请署名原作与英化组，并附官方链接。
