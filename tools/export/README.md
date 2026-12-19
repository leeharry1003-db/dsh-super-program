# Godot 4.3 导出环境（Windows Desktop + Android）

本目录提供可复用的 Godot 4.3 导出配置与脚本，用于在当前这台 Windows 机器上用最小独立示例工程验证：

- Windows x86_64 桌面 exe（release 导出）
- Android debug APK（debug 导出 + debug keystore 签名）

导出链路不依赖、也不修改游戏主工程。

## 目录内容

| 文件 | 用途 |
| --- | --- |
| `install_templates.sh` | WSL/Linux 脚本：断点续传下载、SHA-256 校验并安装 Godot 4.3 导出模板 |
| `install_templates.ps1` | Windows PowerShell 版本（同样支持 `-ArchivePath` 离线安装） |
| `export.sh` | WSL 脚本：调用 Windows Godot 进行 headless 导出（Windows exe + Android debug APK） |
| `export.ps1` | Windows PowerShell 版本 |
| `sample_project/` | 最小测试工程：`project.godot`、`main.tscn`、`main.gd`、`export_presets.cfg` |
| `build/` | 默认产物目录（已被仓库 `.gitignore` 忽略） |

## 环境要求

- **Godot 4.3.stable**：`D:\DB-tools\godot\Godot_v4.3-stable_win64.exe\Godot_v4.3-stable_win64_console.exe`
- **JDK 17**：`C:\Program Files\Microsoft\jdk-17.0.21.103-hotspot`，Godot 编辑器设置 `export/android/java_sdk_path` 指向它
- **Android SDK**：`D:\DB-tools\android-sdk`，已装 `platform-tools`、`platforms;android-34`、`build-tools;34.0.0`、`ndk;23.2.8568313`；Godot 编辑器设置 `export/android/android_sdk_path` 指向它
- **Debug keystore**：`C:/Users/DBclown/AppData/Roaming/Godot/keystores/debug.keystore`（不存在时 Godot 首次 debug 导出会自动生成；alias `androiddebugkey`，密码 `android`，仅用于 debug 签名，不入库）
- **`JAVA_HOME`**：Godot 调用 `build-tools\34.0.0\apksigner.bat` 时，`apksigner.bat` 依赖 `JAVA_HOME`（或 PATH 里的 `java`），否则 APK 会未签名。

  ```powershell
  setx JAVA_HOME "C:\Program Files\Microsoft\jdk-17.0.21.103-hotspot"
  ```

  本机已设置用户级 `JAVA_HOME`，并把 `%JAVA_HOME%\bin` 追加到用户 `PATH`。已打开的旧终端需要重开才能读到新环境变量；`export.sh`/`export.ps1` 也会在未设置时自动从 Godot 编辑器设置读取 `java_sdk_path` 作为 `JAVA_HOME`。

## 1. 安装导出模板

官方完整模板包 `Godot_v4.3-stable_export_templates.tpz`：

- 大小：1,073,228,327 字节
- SHA-256：`f5f10dbaf56a7908349e64b94ea8c2c93c2cc11fb1014c9565b68a2bb437b922`
- 解压后的 `templates/` 包含 Android、Windows 以及其他平台模板

安装目标是 Windows Godot 的模板目录：

```text
C:\Users\DBclown\AppData\Roaming\Godot\export_templates\4.3.stable\
```

WSL：

```bash
tools/export/install_templates.sh
```

PowerShell：

```powershell
tools\export\install_templates.ps1
```

脚本会断点续传下载（`curl -C -`）、校验 SHA-256、解压全部模板，并检查以下关键文件：

- `version.txt`（内容必须是 `4.3.stable`）
- `android_debug.apk`
- `android_release.apk`
- `windows_debug_x86_64.exe`
- `windows_release_x86_64.exe`

## 2. 导出最小示例工程

WSL：

```bash
tools/export/export.sh
```

PowerShell：

```powershell
tools\export\export.ps1
```

脚本依次执行：

1. `--headless --import` 导入资源
2. `--headless --export-release "Windows Desktop"` 导出 Windows x86_64 exe
3. `--headless --export-debug "Android"` 导出 Android debug APK 并用 debug keystore 签名
4. 检查产物存在且非空

默认产物：

- `tools/export/build/windows/ExportSample.exe`（内嵌 PCK 的单文件 exe）
- `tools/export/build/android/ExportSample.apk`
- `tools/export/build/android/ExportSample.apk.idsig`（debug 签名的 v4 签名旁带文件）

可用环境变量/参数覆盖路径与预设名：`GODOT_BIN`、`PROJECT_DIR`、`OUT_DIR`、`WINDOWS_PRESET`、`ANDROID_PRESET`、`WINDOWS_OUTPUT`、`ANDROID_OUTPUT`（PowerShell 对应 `-Godot`、`-ProjectDir`、`-OutDir` 等参数）。

### WSL 路径说明

Windows 版 Godot 进程不能直接使用 WSL 的 `/root/...` 路径（UNC 路径会报 `get_filesystem_type` 错误）。`export.sh` 在工程或输出不在 `/mnt/<盘符>/` 下时，会临时复制到 `D:\DB-tools\godot\export-staging\run.XXXXXX\`（可用 `STAGE_ROOT` 覆盖）导出，再把产物拷回 `tools/export/build/`，退出时清理临时目录。

从 WSL 启动的 Windows 进程不会继承刚写入注册表的用户环境变量，因此 `export.sh` 会显式把 `JAVA_HOME`（默认取 Godot 编辑器设置里的 `java_sdk_path`）传给 Windows 进程。

## 3. 验证命令与已验证结果

以下命令在本机实际执行并通过。脚本默认产物在 `tools/export/build/`；为便于 Windows 侧访问，本机另保留一份同内容验证产物在 `D:\DB-tools\godot\export-verify\build\`（下面命令使用后者）：

```bash
# APK 基本信息
"/mnt/d/DB-tools/android-sdk/build-tools/34.0.0/aapt.exe" dump badging \
  'D:\DB-tools\godot\export-verify\build\android\ExportSample.apk'
```

关键输出：

```text
package: name='com.example.exportsample' versionCode='1' versionName='1.0' ... compileSdkVersion='34'
sdkVersion:'21'
targetSdkVersion:'34'
application-label:'ExportSample'
launchable-activity: name='com.godot.game.GodotApp'
native-code: 'arm64-v8a' 'armeabi-v7a'
```

```bash
# APK 内容（unzip -l 或 Python zipfile）
python3 -c 'import zipfile,sys; z=zipfile.ZipFile(sys.argv[1]); print(len(z.namelist())); print([n for n in z.namelist() if n.endswith(".so")])' \
  tools/export/build/android/ExportSample.apk
```

结果：91 个条目，包含 `lib/arm64-v8a/libgodot_android.so`、`lib/armeabi-v7a/libgodot_android.so`、`classes.dex`、`resources.arsc`、`assets/main.gdc` 等。

```powershell
# APK 签名校验（需 JAVA_HOME）
$env:JAVA_HOME = "C:\Program Files\Microsoft\jdk-17.0.21.103-hotspot"
& "D:\DB-tools\android-sdk\build-tools\34.0.0\apksigner.bat" verify --verbose `
  "D:\DB-tools\godot\export-verify\build\android\ExportSample.apk"
```

结果：

```text
Verifies
Verified using v1 scheme (JAR signing): true
Verified using v2 scheme (APK Signature Scheme v2): true
Verified using v3 scheme (APK Signature Scheme v3): true
Number of signers: 1
```

```bash
# Windows exe（从 Windows 可见目录运行；Windows 进程无法正常运行 WSL /root 下的 UNC 路径）
file tools/export/build/windows/ExportSample.exe
# PE32+ executable (GUI) x86-64
cd /mnt/d/DB-tools/godot/export-verify/build/windows
./ExportSample.exe --headless --quit
# Godot Engine v4.3.stable.official.77dcf97d8，退出码 0
```

## 4. 工程配置要点

`sample_project/export_presets.cfg`：

- `Windows Desktop`
  - `export_path="../build/windows/ExportSample.exe"`
  - `binary_format/architecture="x86_64"`
  - `binary_format/embed_pck=true`
  - `application/modify_resources=false`（未配置 `rcedit`，不改图标/版本资源）
- `Android`
  - `export_path="../build/android/ExportSample.apk"`
  - `gradle_build/use_gradle_build=false`（使用预构建模板 APK，不走 Gradle）
  - `architectures/armeabi-v7a=true`、`architectures/arm64-v8a=true`
  - `package/unique_name="com.example.exportsample"`、`version/code=1`、`version/name="1.0"`

`sample_project/project.godot`：

- `rendering/textures/vram_compression/import_etc2_astc=true` 必须开启。否则 Godot 4.3 Android 导出会报 `Cannot export project with preset "Android" due to configuration errors:`（错误详情为空）；其他 Android 工程同样需要开启。
- 使用 `gl_compatibility` 渲染器，便于最小工程在桌面/移动端运行。

模板目录名必须是 `4.3.stable`，且 `version.txt` 内容为 `4.3.stable`；Godot 4.3 只在该路径查找模板。

## 5. 还缺 / 未验证

- **Release 签名**：未配置 release keystore（`keystore/release*`），未验证 release APK；当前仅 debug 签名。
- **真机/模拟器**：本机未连接 Android 设备，未做 `adb install` 与启动验证；已用 `aapt dump badging`、APK 内容列表、`apksigner verify` 验证构建与签名。
- **Android Gradle 构建**：未使用/未安装自定义 Gradle build template，仅验证预构建模板 APK 链路。
- **Windows 图标/版本资源**：`export/windows/rcedit` 为空，preset 关闭了 `application/modify_resources`，exe 不含自定义图标/版本信息。
- **模板包与缓存不入库**：约 1.07 GB 的 `.tpz` 与缓存留在本机（`~/.cache/godot/`），仓库只包含安装脚本。
