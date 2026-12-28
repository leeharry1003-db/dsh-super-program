# UI 重设计 Brief（给 Codex）

## 0. 你在哪

- 仓库 `leeharry1003-db/dsh-super-program`，当前分支 **`codex/ui-redesign`**（从 main `ece6eb3` 起）
- 游戏在 `game/`：Godot **4.3**，Windows 1100×760，离线
- 《城市交流物语：这座城市的时薪》：英语口语练习 × 打工模拟经营 × 城市关系叙事

## 1. 要做的事

玩法、数值、判定、存档、文本数据都已跑通并测试通过。
**唯独 UI 被玩家评价「非常丑，像网页表单，什么都写出来，没有游戏感、没有探索空间」。**

请做一轮 **UI / 视觉 / 交互重设计**：做成「像一款真正的视觉小说」——参考《Narcissu》那种克制、安静、舞台感。

## 2. 必读（都在仓库里）

- `ready1/docs/08-ui-and-interaction.md`（Narcissu UI 逆向：正文窗规格 / 右键菜单 / 标题热区 / 未解锁留白）
- `ready1/docs/07-narrative-engineering.md`（行宽 40–45 字符 / 约每 7 行换画面 / 转场两档）
- `ready1/docs/05-author-design-notes.md`
- `game/README.md`
- `game/screenshots/`：`v02_*`、`v03_*`、`v04_*`（当前界面截图）
- `game/scripts/main.gd`（约 2900 行，UI 主战场）、`map_view.gd`、`location_art.gd`、`ui_kit.gd`、`character_silhouette.gd`、`loc.gd`

## 3. 现在的问题（玩家原话）

> “前端 UI 上非常非常的丑，是网页布局逻辑的，什么都详细地写出来，而不是一个游戏的逻辑，给人探索空间。”

具体：满屏标签 / 徽章 / 说明文案；拍数、地名、操作提示常驻；屏幕像仪表盘而不是舞台；标题页按钮堆叠；地图 / 商店 / 人物 / 设置面板像列表表单。

## 4. 硬约束

- **不要改玩法 / 数值 / 判定 / 存档格式 / 文本数据**（`game/data/*.json` 不改，除非纯 UI 文案）
- 现在所有美术都是 `_draw` 程序化（无外部图片/音频）。优先保持；如果你认为必须有图 / 特殊字体才能达到目标，**先写出方案与来源**，不要直接引入来源不明的素材
- 现有测试必须全绿（过时的 UI 断言可以改，但不能删测试）：
  - `godot --headless --path game --script res://tests/test_all.gd`（2412）
  - `... ui_flow_test.gd`（81）
  - `... ui_v02_test.gd`（129）
  - `... voice_test.gd`（84，需 Vosk 模型）
- 3 个存档槽、存档字段 / state key 不要改（旧档要能读）

## 5. 方向（Narcissu 式，可参照 ready1 的结论）

- 正文窗**只有一套规格**，贴画面下部，上面留给画面
- 英文约 **40–45 字符/行**，一屏约 2 行；画面跟着文字换（约每 7 行一次）
- 转场只用两档（600ms 普通 / 800ms 强调）＋极少数硬切
- 标题页极简：开始 / 读档 / 设置 / 退出；不要卖点标签
- 常驻 HUD 尽量少：钱 / 体力轻量显示，需要时出现
- 右键菜单 ≤6 项：回想 / 存档 / 读档 / 隐藏文本框 / 回标题
- 未解锁项**留白**，不置灰
- 视觉语汇统一：暖色、低饱和、限色、字体层级清楚
- 「你要念的句子」是舞台的一部分（对话窗里的“你的台词”），不是输入框表单

## 6. 怎么跑 / 截图

Windows：

```
D:\DB-tools\godot\Godot_v4.3-stable_win64.exe\Godot_v4.3-stable_win64_console.exe --path game
```

WSL / Linux：`godot --path game`（`/usr/local/bin/godot`）

每个演示场景都支持 `--demo=`，且可导出截图：

```
godot --path game -- --demo=title --screenshot=game/screenshots/v05_after_title.png
```

可用 demo：title, difficulty, hub, map, map_hover, venue, shop, characters, scene, scene_judged, scene_choice, daily, rent, ending, ending_month2, settings, single_result, story_choice

## 7. 交付

- 改 UI 相关脚本（可新增 UI 组件）；更新 `game/screenshots/` 的 `v05_before_*` / `v05_after_*`
- 提交在 `codex/ui-redesign` 分支，推送到 origin（PR 由操作者处理）
- 最后写清：做了什么、before/after 截图、哪些没做
