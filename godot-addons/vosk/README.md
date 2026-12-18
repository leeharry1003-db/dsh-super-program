# Vosk GDExtension for Godot 4.3（Windows x86_64 + Android arm64-v8a）

离线英文语音识别扩展，封装 [Vosk C API](https://github.com/alphacep/vosk-api) `libvosk` 0.3.45 与 `vosk-model-small-en-us-0.15` 模型，供《城市交流物语》的双层判定使用：

1. **自由解码**（`vosk_recognizer_new`）→ 第一层 0.45 字符级 LCS 闸门；
2. **语法约束**（`vosk_recognizer_new_grm`，候选句 JSON）→ 第二层从候选句里选一句；
3. **词级时间/置信度**（`vosk_recognizer_set_words(1)`）随结果 JSON 返回。

本目录是自包含的 Godot 4.3 测试工程（可直接作为 project 打开/headless 运行）。接入游戏主工程时，把本目录内容放到游戏工程根目录（或同步修改 `vosk.gdextension` 里的 `res://bin/...` 路径为实际位置），并确保 `bin/` 下 DLL/SO 与 `.gdextension` 一起进入工程；游戏工程只需 `load_model()` + 识别器即可。未改动游戏主工程。

## 目录

```
godot-addons/vosk/
├── vosk.gdextension              # 库路径 + [dependencies]（libvosk 运行时依赖）
├── bin/
│   ├── libvosk_gdextension.windows.x86_64.dll   # 本扩展（Windows x86_64）
│   ├── libvosk.dll / libgcc_s_seh-1.dll / libstdc++-6.dll / libwinpthread-1.dll
│   ├── libvosk_gdextension.android.arm64.so     # 本扩展（Android arm64-v8a）
│   └── libvosk.so                               # Vosk C 库（arm64-v8a）
├── src/                          # C++ 源码（VoskModel / VoskRecognizer）
├── scripts/
│   ├── fetch_deps.ps1            # 下载并校验 godot-cpp 4.3、libvosk 0.3.45、模型
│   ├── build_windows.ps1         # MSVC 构建 Windows DLL
│   ├── build_android.ps1         # NDK 23.2.8568313 构建 Android arm64 .so
│   ├── make_test_wavs.ps1        # 用 Windows SAPI 重新生成测试 WAV
│   ├── run_tests.ps1             # Godot headless 自测入口
│   └── verify_android.ps1        # 无设备静态校验 Android ELF（架构/DT_NEEDED/入口符号）
├── tests/
│   ├── run_tests.gd              # 自测脚本
│   └── fixtures/*.wav            # 16 kHz 单声道 s16 PCM 测试音频
├── models/                       # 模型下载到这里（不入库，见 .gitignore）
├── project.godot                 # 自包含测试工程
└── third_party/                  # 下载的依赖（不入库）
```

## 第三方来源（版本已固定，脚本内校验 SHA256）

| 依赖 | 版本 / 提交 | 来源 | SHA256 |
|---|---|---|---|
| godot-cpp | 4.3 分支 `d5cc777a89d899665fb61f1650ef0dc0cf6488c4` | `https://github.com/godotengine/godot-cpp/archive/d5cc777a89d899665fb61f1650ef0dc0cf6488c4.zip` | `87c0975c337dbfed4c9832d652578ed07628095ab83485f132451339c83eceff` |
| Vosk C API（Windows x64） | 0.3.45 | `https://github.com/alphacep/vosk-api/releases/download/v0.3.45/vosk-win64-0.3.45.zip` | `f1dcc9cca460630f81ea8f71794f69c80bed6556d2a4e6237b5785e1d2dff34b` |
| Vosk C API（Android） | 0.3.45 | `https://github.com/alphacep/vosk-api/releases/download/v0.3.45/vosk-android-0.3.45.zip` | `c5a59838f98c052b7e295f9c2aae45f68ab279e376ae8f49f18ab918448ec33a` |
| 模型 | `vosk-model-small-en-us-0.15` | `https://alphacephei.com/vosk/models/vosk-model-small-en-us-0.15.zip` | `30f26242c4eb449f948e42cb302dd7a686cb29a3423a8367f99ff41780942498` |

`bin/` 里的 `libvosk.dll`、`libstdc++-6.dll`、`libgcc_s_seh-1.dll`、`libwinpthread-1.dll` 直接取自 `vosk-win64-0.3.45.zip`；`libvosk.so` 取自 `vosk-android-0.3.45.zip` 的 `arm64-v8a/`。模型约 39 MB（解压约 65 MB），由 `scripts/fetch_deps.ps1` 下载到 `models/vosk-model-small-en-us-0.15/`，不进 Git。

## API

两个类都注册在 `ClassDB`，可直接在 GDScript 使用。

### `VoskModel`（RefCounted）

| 方法 | 说明 |
|---|---|
| `load_model(path: String) -> bool` | 加载 Vosk 模型目录；支持绝对路径以及 `res://` / `user://`（自动转全局路径）。失败返回 `false` 并打印错误。 |
| `is_loaded() -> bool` | 模型是否已加载。 |
| `unload() -> void` | 释放本对象持有的模型引用；已创建的识别器仍有效（Vosk 内部引用计数）。 |
| `create_recognizer(sample_rate: float) -> VoskRecognizer` | 自由解码识别器（`vosk_recognizer_new`）。 |
| `create_grammar_recognizer(sample_rate: float, grammar_json: String) -> VoskRecognizer` | 语法约束识别器（`vosk_recognizer_new_grm`）。`grammar_json` 是候选句字符串的 JSON 数组，如 `["good morning what can i get for you", ...]`。创建前会逐句归一化：转小写、去标点、合并空格（保留 `[unk]`），因为 Vosk 小模型词表全小写且不认标点，否则 `"Good"`、`"morning,"` 会被 Vosk 静默丢弃（实测过）。 |
| `create_grammar_recognizer_from_sentences(sample_rate: float, sentences: PackedStringArray) -> VoskRecognizer` | 便捷封装：把候选句列表 `JSON.stringify` 后调用上面方法（同样做归一化；不自动追加 `[unk]`，与 POC 的“只给 6 个候选”一致）。可直接传展示用原句（大小写/标点均可）。 |
| `VoskModel.set_log_level(level: int)`（静态） | 0 默认，负数静音，正数更详细。 |

### `VoskRecognizer`（RefCounted）

| 方法 | 说明 |
|---|---|
| `is_valid() -> bool` / `get_sample_rate() -> float` | 状态查询。 |
| `set_words(enabled: bool)` | 对应 `vosk_recognizer_set_words`，让 `result()` 带词级 `word/start/end/conf`。 |
| `set_partial_words(enabled: bool)` | 对应 `vosk_recognizer_set_partial_words`。 |
| `set_max_alternatives(n: int)` / `set_grammar(grammar_json: String)` | 对应 `vosk_recognizer_set_max_alternatives` / `vosk_recognizer_set_grm`（`set_grammar` 同样做小写/去标点归一化）。 |
| `accept_waveform(pcm_s16le: PackedByteArray) -> int` | 喂 16 kHz 单声道 s16le PCM 字节（任意分块）。返回 `1`：一句话结束，可读 `result()`；`0`：继续解码；`-1`：错误（空识别器/奇数长度）。 |
| `result() -> Dictionary` / `result_json() -> String` | 最近一次结束语句的识别结果，`{"text": "...", "result": [{word,start,end,conf}, ...]}`。 |
| `final_result() -> Dictionary` / `final_result_json() -> String` | 流结束冲刷后的最终结果（`vosk_recognizer_final_result`）。 |
| `partial_result() -> Dictionary` / `partial_result_json() -> String` | 中间结果 `{"partial": "..."}`。 |
| `reset() -> void` | 对应 `vosk_recognizer_reset`，可复用同一识别器处理下一句。 |

### GDScript 用法

```gdscript
var model := VoskModel.new()
if not model.load_model("res://models/vosk-model-small-en-us-0.15"):
    push_error("Vosk 模型加载失败")

# 第一层：自由解码 + 0.45 字符级 LCS 闸门
var free_rec := model.create_recognizer(16000.0)
free_rec.set_words(true)
free_rec.accept_waveform(pcm_bytes)       # 可分块重复调用
var free_result := free_rec.final_result()
var free_text: String = free_result.get("text", "")

# 第二层：候选句语法约束（例如 6 句）
var candidates := PackedStringArray([
    "Good morning, what can I get for you",
    "I would like a large latte please",
    "Would you like that with oat milk",
    "Can I get a receipt for the order",
    "Your total is six dollars and fifty cents",
    "Thank you, have a nice day",
])
var grm_rec := model.create_grammar_recognizer_from_sentences(16000.0, candidates)
grm_rec.set_words(true)
grm_rec.accept_waveform(pcm_bytes)
var grm_result := grm_rec.final_result()  # {"text": "...", "result": [词级时间/置信度]}
var grm_text: String = grm_result.get("text", "")
```

> 评分必须用**语法模式的转录文本**，不能用自由解码文本，也不要用 Vosk 的 `conf` 当发音清晰度（见决议 R-07 / 判定算法文档）。本扩展原样暴露 `conf`，判定与评分逻辑由游戏工程实现。

## 构建

环境要求（本机已验证）：Windows + Visual Studio 2019 BuildTools（`cl.exe` 不在 PATH 也可以，脚本会调 `vcvars64.bat`，也支持 VS2022）、Python 3.13 + `python -m pip install scons`（本次实测 SCons 4.11.1）、Android SDK `D:\DB-tools\android-sdk` + NDK 23.2.8568313、Godot 4.3.stable。

```powershell
cd godot-addons\vosk

# 1) 下载依赖（约 70 MB 压缩包；已有缓存会校验 SHA256 跳过）
powershell -ExecutionPolicy Bypass -File scripts\fetch_deps.ps1

# 2) Windows x86_64
powershell -ExecutionPolicy Bypass -File scripts\build_windows.ps1
#    或手动在 “x64 Native Tools Command Prompt for VS 2019” 里：
#    python -m SCons platform=windows target=template_release arch=x86_64 -j8

# 3) Android arm64-v8a（NDK 自带 Windows 工具链，不需要 JDK）
powershell -ExecutionPolicy Bypass -File scripts\build_android.ps1
#    或手动：
#    python -m SCons platform=android target=template_release arch=arm64 android_api_level=21 ANDROID_HOME=D:\DB-tools\android-sdk ndk_version=23.2.8568313 -j8
```

产物：

- `bin\libvosk_gdextension.windows.x86_64.dll`（外加 4 个 Vosk/MinGW 运行时 DLL）
- `bin\libvosk_gdextension.android.arm64.so`（外加 `bin\libvosk.so`）

说明：

- Windows 扩展用 `/MT`（静态 CRT，godot-cpp 默认 `use_static_cpp=true`）编译，但 `libvosk.dll` 是 MinGW 构建，运行时依赖同目录的 `libstdc++-6.dll`、`libgcc_s_seh-1.dll`、`libwinpthread-1.dll`，已随 `bin/` 提供。
- `vosk.gdextension` 的 `[dependencies]` 列出了这些依赖库：在编辑器/桌面运行时 Godot 会先加载它们；导出桌面版时复制到 exe 旁；导出 Android 时复制到 APK 的 `lib/arm64-v8a/`（Godot 4.3 `GDExtensionExportPlugin` 按 `[dependencies]` 收集 `.so`）。
- 只配置了 `windows/x86_64` 与 `android/arm64`；其他平台/架构会在 SConstruct 明确报错。
- Android 产物可无设备静态校验：`powershell -ExecutionPolicy Bypass -File scripts\verify_android.ps1`（检查 AArch64 ELF、扩展 `DT_NEEDED` 含 `libvosk.so` 且仅依赖 `libvosk.so`/`libc++_shared.so`/Android 系统库、入口符号导出、`libvosk.so` 仅依赖 Android 系统库）。

## Headless 自测

```powershell
powershell -ExecutionPolicy Bypass -File scripts\run_tests.ps1
# 可指定 Godot： -GodotExe "D:\DB-tools\godot\Godot_v4.3-stable_win64.exe\Godot_v4.3-stable_win64_console.exe"
```

脚本先跑 `godot --headless --path . --import`（生成 `.godot/extension_list.cfg` 注册 GDExtension），再跑 `godot --headless --path . --script res://tests/run_tests.gd`。

测试音频是 `scripts/make_test_wavs.ps1` 用 Windows SAPI 英文语音（Microsoft Zira Desktop）合成的 16 kHz 单声道 16-bit PCM WAV，提交在 `tests/fixtures/`，可重复生成。测试覆盖：

1. 类注册、模型加载/卸载、错误路径（空路径、不存在路径、未加载创建识别器、空/奇数长度 PCM、空语法）；
2. **自由解码**：`free_good_morning.wav` → 文本断言 + LCS 相似度；`set_words(true)` 的词级条目含 `word/start/end/conf`、时间单调、结束时间在音频时长内、词表拼起来与文本一致；
3. **语法限制**：6 个候选句 JSON 喂入 `vosk_recognizer_new_grm`，同一识别器在 `reset()` 后依次从 `target_oat_milk.wav`、`target_latte.wav` 选出对应候选；另测 `create_grammar_recognizer_from_sentences` 便捷方法；
4. **无关内容**：`unrelated_weather.wav`（"Purple elephants dance under the bright moon"）自由解码文本对 6 个候选的最高 LCS 相似度 < 0.45（被第一层闸门拒绝）；并验证纯语法模式会硬塞一个候选（因此闸门不可省）；目标句则能过闸门并落到正确候选；
5. **流式/复用**：分块喂 PCM 时 `partial_result()` 返回可解析的部分文本；`reset()` 后重解码结果一致。

实际结果见 PR 描述。

## Android 接入注意

- 模型是**目录树**（`am/`、`conf/`、`graph/`、`ivector/`），不能直接从 APK 的 `assets/` 里按路径读取。首次启动时把模型目录解压/复制到 `user://models/vosk-model-small-en-us-0.15/`（或应用私有目录），再把该**绝对路径**传给 `load_model()`。也可以按需下载后解压到私有目录。
- `.gdextension` 已通过 `[dependencies]` 把 `libvosk.so` 纳入 Android 导出；`libvosk_gdextension.android.arm64.so` 与 `libvosk.so` 都会进 APK 的 `lib/arm64-v8a/`。扩展还依赖 `libc++_shared.so`（NDK 默认 C++ 运行时），Godot 4.3 Android 导出模板自带该库（`lib/arm64-v8a/libc++_shared.so`），打包时会一并带上。
- 只构建/验证了 `arm64-v8a`；未构建 `armeabi-v7a` / `x86_64`。Android 侧仅做了 ELF 架构/依赖/符号检查，**尚未在真机或模拟器上运行**（本机没有可用设备/模拟器，见 PR 已知限制）。

## 已知限制

- 模型 `vosk-model-small-en-us-0.15` 仅英文、体积大（39 MB 压缩 / 约 65 MB 解压），需随游戏或首次下载准备；模型文件不在 Git 中。
- 语法约束模式不会拒绝无关内容（Vosk 设计如此）；调用方必须先跑自由解码 0.45 闸门。
- 语法候选句会先做小写/去标点归一化（Vosk 词表不含大写/标点）。若候选句含词表外单词，Vosk 仍会忽略该词并给出警告，需要调用方保证候选词在 small-en-us 词表内（POC 的 6 个句子均可用）。测试 WAV 由 SAPI 合成语音，`Would you like that with oat milk` 的自由解码可能听成 `would you like that without milk`（POC 里也记录过自由解码噪声大），但闸门仍过、语法选句仍准确——这正是评分要用语法文本的原因。
- 词级 `conf` 只随结果返回，按决议不作发音清晰度评分依据。
- 一个 `VoskRecognizer` 实例不是线程安全的，建议在单线程（主线程/Audio 线程）里使用；`VoskModel` 可被多个识别器共享。
- Android 运行期未实测（见上）；Windows 侧已用 Godot 4.3.stable headless 实测。
