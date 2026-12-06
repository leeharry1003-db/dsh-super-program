# 02 · 解包方法论与工具链

> 目标：把一个 2005 年的二进制发布物，拆成「看得懂的策划/工程结构」。
> 原则：**每一步都可复现、可对账**；不运行未知二进制，只做静态解包与分析。

## 1. 分层拆解模型

把"解包"拆成 5 层，每层只解决一类问题。这样做的原因：视觉小说发布物通常是「安装器 → 归档容器 → 引擎数据 → 资源文件」的俄罗斯套娃，混在一起拆会互相污染结论。

```
L0 传输层  下载安装包、校验大小/时间戳
L1 容器层  tar.bz2 / lzh / zip / exe(self-extract)  →  拿到目录树
L2 引擎层  nscript.dat(脚本) / arc.nsa(资源包)  →  拿到明文脚本与资源索引
L3 资源层  PNG/JPEG/OGG/WAV/TTF  →  拿到规格参数（尺寸/通道/采样率/字形数）
L4 统计层  对 L2/L3 做聚合：指令频次、分支图、资源体量分布、加载顺序
```

每层产物分别落在：

- `ready1/_work/<包名>.tar.bz2`（不入库）
- `ready1/_work/extracted/`（不入库，实际目录树）
- `ready1/inventory/`（**入库**：文件清单、尺寸、哈希、格式统计）
- `ready1/analysis/`（**入库**：脚本指令统计、标签/分支结构、资源体量分布）

## 2. 工具链与取舍

本机没有 `unzip/7z/lha/ffmpeg/ImageMagick/Pillow`，只有 Python 3.12 stdlib
（`tarfile`+`bz2`、`zlib`、`struct`）、`coreutils`、`binutils`（`nm`/`objdump`/`readelf`）。
这决定了整个工具链都是**自研 + 零第三方依赖**：

| 层 | 工具 | 说明 |
|----|------|------|
| L0 | `tools/fetch_game.py` | 分块并行下载器：HEAD 取大小、`Range` 分块、断点续传、逐块校验。实测单连接 18–27 KB/s，8 连接聚合 130–180 KB/s（>10 连接会被服务器挂起） |
| L1 | `tools/unpack_tar.py` | stdlib `tarfile` + bz2；输出成员数、声明大小与落盘大小的差异 |
| L2 | `tools/nscript_decode.py` | `nscript.dat` 是**整文件 XOR 0x84** 的 CP932 文本；工具自动探测键值、编码、命令命中率并打印报告 |
| L2 | `tools/nsa_probe.py` | `arc.nsa` 只读探测：magic、u32 表、ASCII 串、XOR 检查、布局线索（逆向第一步用） |
| L2 | `tools/nsa_extract.py` | **完整解析 arc.nsa**：头部 + 678 条索引 + SPB→BMP 解码 + `--verify` 结构对账 |
| L3 | `tools/build_inventory.py` | PNG/JPEG/BMP/OGG/WAV/MP3/TTF 头解析（尺寸、位深、采样率、声道、时长、字形数）+ MD5 + 分类汇总 |
| L4 | `tools/analyze_script.py` | 脚本结构化统计：标签、指令频次、文本量、跳转边、标签图 |
| L4 | `tools/asset_report.py` | 资源侧报告：按目录/类型统计、压缩比、脚本引用对账（命中/死引用/未引用/重复） |
| 逆向辅助 | `nm -C` / `objdump -d` / `readelf` / `strings` | **关键手段**：`onscripter` 未 strip、带 debug 信息，用符号表反查 `DirectReader::readShort/readLong`、`SarReader::readArchive`、`NsaReader::open`、`decodeSPB` 的真实实现，才把归档格式与 SPB 算法确定下来（见 `docs/04`） |

> 为什么值得自己写解析器：环境网络只有 ~20 KB/s 级，装 Pillow 需要数分钟且并非必需；
> 头解析拿到的规格参数反而更适合写进文档（不依赖运行时、可复现、可审计）。

## 3. 对账与验证

拆包最容易出的问题是"看起来对了"。本次用 5 组对账，全部为零误差才算通过：

1. **传输对账**：每块 `Content-Range` 校验 + 拼装后总字节数 == `Content-Length`
   （100,683,990）。
2. **容器对账**：`tar` 成员数（8）== 解包目录项数；成员声明大小 == 落盘大小
   （差 0 字节）。
3. **索引对账**：`arc.nsa` 索引结束位置 `0x469a` == 数据区基址 `0x469a`；
   条目数 678 == 导出文件数 678。
4. **区间对账**：678 条记录的 `offset+length` 全部落在文件内、相邻条目**零重叠**、
   长度之和 == 数据区大小（120,699,515），条目间空隙总和 == 0。
5. **语义对账**：脚本引用的 625 个资源名中 622 个能在归档索引中找到（99.5%），
   说明"解出来的目录树"与"脚本实际在用的资源"是同一版本；剩余 3 个是引擎示例
   UI 的死引用（见 `docs/09`）。

> 第 3、4 条是判断"归档格式是否反推正确"的硬指标：只要有一处越界或重叠，
> 就说明字段位置/字节序读错了。本作在这两条上完全对齐，因此可以确信格式解析正确。

## 4. 复现命令

```bash
cd ready1

# L0 下载（96.0 MiB；断点续传；块目录 _work/narcissu-linux.tar.bz2.chunks/）
python3 tools/fetch_game.py \
  'http://narcissu.gwathyr.net/NarcissuSetup[insani+Haeleth].tar.bz2' \
  _work/narcissu-linux.tar.bz2 --conns 8 --chunk 4194304

# L1 解容器（成员 8，大小差异 0）
python3 tools/unpack_tar.py _work/narcissu-linux.tar.bz2 _work/extracted

# L2 解引擎数据（真实目录名以解包结果为准：narcissu_web_edition）
G=_work/extracted/narcissu_web_edition
python3 tools/nscript_decode.py $G/nscript.dat _work/nscript.txt
python3 tools/nsa_extract.py $G/arc.nsa _work/nsa_out --verify

# L3+L4 生成清单与统计（产物入库）
python3 tools/build_inventory.py _work/nsa_out -- inventory analysis
python3 tools/analyze_script.py _work/nscript.txt analysis
python3 tools/asset_report.py inventory/files.csv $G/arc.nsa analysis _work/nscript.txt
```

> `build_inventory.py` 的用法是 `<待扫目录...> -- <清单目录> <分析目录>`；
> 扫描对象应为**解包后的资源目录**（`_work/nsa_out`），而不是整个解包目录——
> 后者会把 120 MB 的 `arc.nsa` 与 5.8 MB 的引擎二进制也算进"资源统计"。

## 5. 安全与合规

- 只做**静态**解包：不执行 2005 年的 Linux 二进制（无 X11、缺旧库，且无必要）。
- 解包产物只进 `_work/`，由 `ready1/.gitignore` 排除；仓库只保留分析结论、清单与工具。
- 引用资源时只给"规格"（尺寸/格式/体量），不把原图原音抄进仓库。
