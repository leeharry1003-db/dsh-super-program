# 城市交流物语：这座城市的时薪 · v0.2

英语口语练习 × 打工模拟经营 × 城市关系叙事。Godot **4.3**，Windows 桌面 1100×760，纯离线，全部美术用 `_draw` 程序化绘制，无外部图片/音频素材；v0.2 将 UI 重构为 Narcissu 式视觉小说舞台，并接入 Vosk 语音朗读/背诵流程（语音不可用时自动回退键盘输入）。

> 一句话验收：打开游戏 → 开始 → 选难度 → 在地图上点地点 → 舞台式对话/朗读或按住说话 → 拿钱和熟练度 → 日结 → 第 30 天交租 → 结局 → 再来一个月。

---

## 1. 怎么运行

### 方式 A：直接用 Godot 4.3 运行工程（推荐）

Windows（PowerShell / CMD）：

```powershell
& "D:\DB-tools\godot\Godot_v4.3-stable_win64.exe\Godot_v4.3-stable_win64_console.exe" --path game
```

也可以打开 Godot 4.3，导入 `game/project.godot`，按 **F5** 运行主场景。

WSL / Linux（本工单验证环境）：

```bash
godot --path game
```

### 方式 B：导出 Windows 可执行文件

```powershell
godot --headless --path game --export-release "Windows Desktop" build/windows/CityTalk.exe
```

输出 `CityTalk.exe` 和 `CityTalk.pck`，放在同一目录即可。`game/bin/` 里的 Vosk GDExtension 与运行时 DLL 会随导出复制到 exe 旁。

### 方式 C：无头验证 / 测试

```bash
# 启动检查：应退出 0
godot --headless --path game --quit

# 判定 / 内容 / 经济 / 升级 / 日程 / 结局 / 存档 / 两月 smoke（1676 条）
godot --headless --path game --script res://tests/test_all.gd

# 真实 main.tscn 按钮回调 UI 流程（74 条断言）
godot --headless --path game --script res://tests/ui_flow_test.gd

# v0.2 视觉小说舞台 / 右键菜单 / 地图点位 / 人物 / 设置 / 语音回退与注入（98 条断言）
godot --headless --path game --script res://tests/ui_v02_test.gd

# 语音流水线（fixtures 转录 → 闸门 / 语法选句 / 三维评分 / 四档；采集缓冲；67 条断言）
godot --headless --path game --script res://tests/voice_test.gd

# 1100×760 布局体检（Linux 需要显示环境，如 DISPLAY=:0）
godot --path game --script res://tests/layout_audit.gd
```

> `.godot/global_script_class_cache.cfg` 随仓库提交，因此刚 clone 下来、不先打开编辑器也能直接执行上面的 CLI 测试（新增了 `StageMapView` / `VoiceCapture` / `VoiceJudge` / `VoiceService` 类）。

### 语音（Vosk）准备

1. 获取模型（**不提交进 git**）：

```powershell
powershell -ExecutionPolicy Bypass -File godot-addons\vosk\scripts\fetch_deps.ps1
```

模型会落在 `godot-addons/vosk/models/vosk-model-small-en-us-0.15/`。从仓库工程 `game/` 运行时，游戏会自动找到这个目录；也可以把模型放到 `game/models/vosk-model-small-en-us-0.15/`（已在 `.gitignore` 忽略）、`user://models/vosk-model-small-en-us-0.15/`，或导出后放在 `CityTalk.exe` 同级的 `models/` 目录。找不到模型/没有麦克风/权限拒绝/扩展缺失时，朗读与背诵档自动回退为键盘输入，其他流程不受影响。

2. `game/bin/` 与 `game/vosk.gdextension` 来自 `godot-addons/vosk`（Windows x86_64 DLL + Android arm64 `.so` + 运行时 DLL）。游戏在 Windows/Android 上通过 `GDExtensionManager.load_extension("res://vosk.gdextension")` 懒加载扩展；Linux 环境没有对应扩展库，走键盘回退与 fixture 测试。

---

## 2. 操作与流程（v0.2）

- **标题**：极简氛围画面；主入口：开始 / 读档 / 设置 / 退出（不再有卖点标签和「怎么玩」说明框）。
- **存档槽**：全屏面板（标题栏 + 返回），3 槽 JSON；支持新游戏 / 读档 / 覆盖保存 / 删除。
- **难度**：三行大字号选项（只选 ×0.6 / 朗读 ×1.0 / 背诵 ×1.5），每项一句短说明。
- **大厅**（出租屋）：背景 + 引子独白 + 底部菜单（地图 / 商店 / 人物 / 存档 / 结束今天），角落小字显示日期、现金与体力。
- **地图**：不是卡片网格，而是一张「你现在能到哪」的图：以出租屋为圆心的 2/5/8/12 km 半径圈、通勤道路、点位字形 + 类型色环（打工红 / 练习蓝 / 办事绿 / 生活棕）、在场人物小圆点；未解锁地点留白只画空环，点击给出原因。右侧详情随悬停/点击更新。
- **场景（视觉小说舞台）**：
  - 全屏 1100×760；`location_art` 背景 + 左右 `character_silhouette` 站位（说话者高亮，非说话者压暗）。
  - 底部**唯一规格**对话框：名牌 + 大号英文（衬线 24px）+ 小号中文（15px）+ 打字机；不再常驻「第 x / y 拍」「今日插曲」或 HUD。
  - 朗读/背诵：台词以「你的台词」金色竖线面板呈现，点击或按 Enter/空格才进入输入；语音可用时显示圆形「按住说话」与录音状态，否则直接回退文本输入（也可随时「改用键盘」）。
  - 只选档：三选一，保持原玩法。
  - 判定回馈：+¥、档位只做右上角轻量飘字与角落金额/体力小字（2.4s 后隐藏），不阻塞阅读；失败时显示小号重录按钮（首次免费，之后 -3 体力，每单最多 5 次）。
  - 推进：左键点击 / 空格 / 回车；打字中首次点击先完成本句（台词拍会直接进入输入）；设置里可调文字速度（15–90）。
  - 右键菜单（5 项 ≤6）：回想 / 存档 / 读档 / 隐藏文本框 / 回标题（二次确认）。设置只在标题画面。
  - 回想面板列出本场已出现台词；隐藏文本框后点击任意处恢复。
  - 转场只有两档：600ms 常规 / 800ms 情绪强调（故事卡、最后一句、结局/房租等）；场景淡入，面板自下而上滑入。
- **单末结算 / 日结 / 交房租 / 结局**：均改为全屏视觉小说面板/舞台，保留全部数值与流程。
- **商店**：全屏面板（标题栏 + 返回），每件只留图标 + 名称 + 价格 + 一句可数动作 + 买不了的原因 / 装备按钮；仍支持三态、栏位、互斥、月费与卸下/重新装备。
- **人物**：全屏面板，左侧 17 人列表，右侧选中人物详情（剪影、立场、好感、在场、台词、诉求/独立目标/Plan B/无关期限/不变的那条/在场条件）。
- **设置**：全屏面板：音量、文字速度、静音、震动、语言（简体中文 / English）、难度（可随时更改）。
- **语音（朗读 / 背诵）**：
  - 按住说话（鼠标 / 触摸 / 空格）→ 16kHz 单声道 PCM；0.5s 预录环形缓冲；静音 1.5s 自动停；最长 8s；松开结束。
  - 流水线：Vosk 自由解码 → 与 3 个候选句字符级 LCS，最高 <0.45 →「没听清」（免费重录 1 次）→ ≥0.45 进入语法约束选句 → 选中的不是目标句 →「说错了」（可重录）→ 目标句按语法模式转录做三维评分（覆盖率 .45 / 顺序 .35 / 流利度 .20；流利度只用词级起止时间与语速）→ 四档（清晰 ≥.85 / 基本清晰 ≥.60 / 模糊 ≥.40 / 不合格）。
  - 评分文本使用**语法模式转录**，不使用自由解码文本，也不使用 Vosk `conf`。
- **存档兼容**：3 槽 JSON `user://saves/slot_1.json` ~ `slot_3.json`；旧档缺字段自动补默认值（新增 `settings.text_speed` 默认 45）；`user://settings.json` 保存设置。
- 原有经济、判定、日程、升级、结局、交租与第二个月逻辑未改数值。

---

## 3. Issue #12 A/B 逐条对照

### A. UI 重构

| # | 要求 | 状态 | 说明 |
|---|---|---|---|
| 1 | 舞台：全屏 1100×760、location_art、左右剪影、底部对话框（名牌+英文+中文+打字机）、无 HUD 堆叠 | **做到** | 对话框唯一规格 x=48 y=432 w=1004 h=312；金额/体力仅判定后右上角小字出现 2.4s（`corner_stat`） |
| 2 | 「你要念的句子」舞台化：金色竖线「你的台词」，点了/按键才进入输入；判定轻量飘字不阻塞 | **做到** | 点击/Enter/空格先进入输入；语音/文本输入二选一；飘字 `+¥/档位` 0.8s 淡出；不强制按钮推进 |
| 3 | 推进：点击/空格/回车；文字速度；隐藏文本框 | **做到** | 设置里新增「文字速度」15–90；右键「隐藏文本框」/点击恢复；打字机可点击补全 |
| 4 | 右键菜单 ≤6 项：回想/存档/读档/隐藏文本框/回标题；设置走标题 | **做到** | 恰好 5 项，无设置；回想、存读档返回场景、回标题二次确认 |
| 5 | 标题画面极简，主入口：开始/读档/设置/退出 | **做到** | 4 个入口；无离线/版本/人数标签、无「怎么玩」框 |
| 6 | 地图：点位 + 半径圈 + 类型色环 12 地点，不是卡片网格 | **做到** | 自绘 `StageMapView`：2/5/8/12km 圈、道路、字形点位、类型色环、在场小点、留白未解锁 |
| 7 | 商店/人物/设置：全屏菜单面板（标题栏+返回）；商店只留图标+价格+一句可数动作+原因 | **做到** | 商店去掉长描述与长说明；人物列表+详情；设置去掉说明长文 |
| 8 | 转场：场景淡入；面板自下而上；只用两档 | **做到** | 常量 `TRANSITION_NORMAL=0.6` / `TRANSITION_EMPHASIS=0.8`，无其他时长 |
| 9 | 文案瘦身：屏幕不再解释规则 | **做到** | 移除规则说明框、标签堆、仪表盘；保留 1 句短提示与失败原因 |
| 10 | 保留玩法/数据/存档；`test_all.gd`、`ui_flow_test.gd` 全绿；补 UI 新流程测试 | **做到** | 1676 + 74 + 新增 `ui_v02_test.gd` 98 条；3 槽与旧档兼容 |
| 11 | 截图 before/after：title / scene / map / shop / people / settings / daily / ending | **做到** | `screenshots/v02_before_*.png`（v0.1 main 基线）与 `v02_after_*.png`（本版实跑） |

**未完全对齐的 ready1 指标（已知偏差）**：

- 正文行宽：对话框宽 1004px、英文 24px 下约 60–70 字符/行，比 ready1 的 40–45 字符/行更宽；中文字号 15px，约 45+ 字/行。为保证目标句、选项与判词在 1100×760 内不溢出，本版优先可读性与 2 行内不滚动。
- 「约每 7 行换一次画面」：当前每个地点/时段一张程序化背景，场景推进时变化的是说话者剪影、台词与明暗；未实现卡内多张背景轮换（数据里也只有一张地点背景）。
- 转场时长：采用 Issue 指定的 600ms/800ms，而不是策划案 12.4 的 120ms/160ms（Issue 的依据章节与要求以 Issue 为准）。

### B. 语音接入（Vosk）

| 项 | 状态 | 说明 |
|---|---|---|
| 按住说话（鼠标/触摸/空格）、16kHz 单声道 PCM、0.5s 预录、静音 1.5s 自动停、最长 8s、松开结束 | **实现，逻辑已测试** | `VoiceCapture` 纯缓冲逻辑用 fixtures 验证预录/静音/上限/松开（67 条断言含）；真实麦克风采集路径仅在 Windows 真机可跑（本环境无音频输入设备） |
| 自由解码闸门（3 候选，LCS <0.45 没听清，免费重录 1 次） | **做到** | `VoiceJudge.evaluate` + 主流程 `_handle_voice_capture`；fixture 转录验证无关音频被拒、目标音频通过 |
| 语法约束选句；选别的候选 → 说错（可重录） | **做到** | 用语法转录与候选句 LCS 选句；fixture/构造用例验证 wrong 分支 |
| 目标句三维评分 .45/.35/.20（流利度用词级时间）→ 四档 | **做到** | 评分文本为语法转录，不使用 Vosk conf（测试对比 conf=0/1 结果一致） |
| 朗读/背诵走语音；只选不变 | **做到** | 朗读/背诵语音不可用时回退键盘；只选仍三选一 |
| 麦克风按钮/按住提示/录音状态/结果；无麦克风/权限/模型失败回退文本 | **做到** | 失败原因（扩展缺失/模型缺失/麦克风不可用）→ `use_keyboard=true` 并显示输入框；也可手动「改用键盘 / 改用语音」 |
| 模型用 `fetch_deps.*` 获取，不提交 git | **做到** | `game/models/` 已忽略；`godot-addons/vosk/models/` 原有忽略；未提交模型 |
| 用 `godot-addons/vosk/tests/fixtures/*.wav` 做 headless 自测（gate / 选句 / 三维分 / 四档）；保留文本输入测试 | **做到（fixture 链路）** | `voice_test.gd` 读取 4 个 WAV 并校验格式，用真实 Vosk 预计算并入库的转录/词时间 `voice_fixtures.json` 跑判定；若平台加载了 Vosk 扩展与模型，额外跑真实解码。Linux 无 GDExtension 库，真实 Vosk/Windows 麦克风未在本环境实跑 |
| 约束：Godot 4.3、1100×760、离线、无外部图片/音频、不改数值、3 槽兼容、一个 PR | **做到** | 无网络请求；无外部素材；数值与判定阈值未改；`game/data/config.json` 仅版本号 0.2.0 |

---

## 4. 测试与验证记录（本工单实际运行）

- `test_all.gd`：**1676 通过 / 0 失败**（判定/内容/经济/升级/日程/结局/存档/两月 smoke 全部保持）。
- `ui_flow_test.gd`：**74 通过 / 0 失败**（原按钮级主流程保持）。
- `ui_v02_test.gd`：**98 通过 / 0 失败**（标题无卖点标签/4 入口、12 地点热区与锁定反馈、舞台单规格对话框、点击进入输入、文本提交判定、角落小字、右键 5 项、隐藏/恢复文本框、回想、右键存读档返回场景、语音结果注入/没听清/免费重录、回标题确认、人物 17 人详情、文字速度设置、大厅瘦身、转场两档）。
- `voice_test.gd`：**67 通过 / 0 失败**（fixtures 4 个 WAV 格式与真实 Vosk 预计算转录；目标/无关/说错/四档/权重/流利度词时间与忽略 conf；预录 0.5s、静音 1.5s、最长 8s、松开停止；重采样；真实 Vosk 路径在扩展可用时自动追加）。
- `layout_audit.gd`（真实 X 显示）：**24 个界面/状态，0 个控件超出 1100×760**（新增 scene-say-input、scene-story-choice、scene-story-choice-done）。
- 截图：`v02_before_*` 来自 main 基线 v0.1 实跑截图；`v02_after_*` 由本版 `--demo=<name> --screenshot=...` 实跑生成（1100×760 无裁剪，包含 title / scene / scene_judged / map / shop / people / settings / daily / ending / hub / difficulty / venue）。
- 真实 Linux 显示环境用 llvmpipe + 虚拟显示跑截图；音频设备为 dummy。

---

## 5. 已知问题 / 限制

1. **真实 Vosk/Windows 未在本环境实跑**：本环境为 Linux，无 Windows 运行时、无音频输入设备，也没有 Linux 版 `libvosk_gdextension`；Windows DLL / Android `.so` 已在仓库与 `game/bin/`，扩展懒加载与 API 调用按 `godot-addons/vosk` 文档实现，但真实麦克风录音 → Vosk 解码链路需在 Windows 上复测。fixture 判定链路与预录/静音/上限缓冲逻辑已用真实 Vosk 转录/词时间和 WAV fixtures 验证。
2. **行宽与换图率偏差**：见 A/B 对照末尾（英文行宽约 60–70 字符；卡内不轮换多张背景）。
3. **语音重录计费**：没听清/说错/不合格都会锁定本拍并显示「重录」按钮；首次重录免费，之后按原规则 -3 体力、每单最多 5 次。玩家也可以直接点/空格推进（沿用「判过无论好坏都能推进」）。
4. **Android 未实机**：`.so` 已随 `game/bin` 带入，但未构建 APK/真机验证语音；沿用 Issue #7 限制。
5. **语言覆盖**：界面壳层中/英切换；新增的部分动态文案（如失败原因、日结技能进度、部分提示）仍以中文为主，与 v0.1 范围一致。
6. **数值未调整**：按要求不改数值；v0.1 的经济平衡结论（朗读档两月结余较宽松）不变。
7. **旧 v0.1 截图文件**：`after_*.png` / `before_title.png` 仍保留作为历史基线；本工单证据统一使用 `v02_before_*` / `v02_after_*`。

---

## 6. 目录结构

```
game/
├── project.godot              # 1100×760，GL Compatibility，enable_input=true
├── main.tscn                  # 只含一个 Control + main.gd
├── vosk.gdextension           # 来自 godot-addons/vosk（Windows/Android）
├── bin/                       # Vosk GDExtension 与运行时 DLL/.so
├── export_presets.cfg         # Windows 导出（含 data/*.json 与 vosk.gdextension）
├── data/                      # 12 地点、17 人物、51 卡、100 对话包、15 升级、20 结局、配置
├── scripts/
│   ├── main.gd                # 状态机 + 视觉小说舞台/全屏面板 + 语音 UI
│   ├── game_state.gd          # 经济、日程、升级、结局、存档容错（数值未改）
│   ├── judge.gd               # 文本 LCS 闸门 + 三维评分 + 四档
│   ├── voice_judge.gd         # 语音两层判定 + 词时间流利度 + 四档
│   ├── voice_capture.gd       # 16k PCM 预录/静音/上限缓冲
│   ├── voice_service.gd       # 麦克风捕获、Vosk 懒加载、自由+语法解码
│   ├── map_view.gd            # 自绘「你现在能到哪」地图
│   ├── content_db.gd          # 离线 JSON 读取
│   ├── save_system.gd         # 3 槽 JSON + settings.json
│   ├── location_art.gd        # 12 地点 + 标题 _draw 线稿
│   ├── character_silhouette.gd # 剪影
│   ├── sfx.gd                 # 程序化合成短音
│   ├── ui_kit.gd              # 主题、VN 控件与控件工厂
│   └── loc.gd                 # 界面双语词条
├── tests/
│   ├── test_all.gd            # 1676 条断言
│   ├── ui_flow_test.gd        # 74 条主流程断言
│   ├── ui_v02_test.gd         # 98 条 v0.2 新 UI/语音集成断言
│   ├── voice_test.gd          # 67 条语音流水线/采集缓冲断言
│   ├── voice_fixtures.json    # 真实 Vosk 对 fixtures 的预计算转录（Linux 无扩展时用）
│   └── layout_audit.gd        # 1100×760 布局体检（24 状态）
├── tools/generate_content.py  # 内容数据生成脚本（可重建 data/）
├── screenshots/               # v02_before_* / v02_after_* 等证据（不参与导出）
└── README.md
```
