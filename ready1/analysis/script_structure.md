# 脚本结构概览（自动生成）

- 脚本物理行数：**25528**
- 标签（label）：**69**
- 功能指令行：**4106**（84 种）
- 英文正文行：**5903**，字符数：**262153**，平均 44.4 字符/行
- 注释行（保留的日文原文）：**5963**，字符数：**110025**
- 行内指令（!前缀）：357
- 场景/文本分隔 '~'：4
- 跳转边（goto/jumpb/gosub 等）：42
- UI/按钮类交互点（btndef/cellcheckspbtn 等，非剧情分支）：38

## 功能指令频次 Top 30

| 指令 | 次数 |
|------|------|
| `dwavestop` | 1619 |
| `bg` | 827 |
| `dwave` | 642 |
| `if` | 230 |
| `mov` | 77 |
| `stop` | 76 |
| `mp3fadeout` | 75 |
| `mp3loop` | 65 |
| `csp` | 52 |
| `exbtn` | 42 |
| `numalias` | 38 |
| `goto` | 36 |
| `lsp` | 29 |
| `btn` | 28 |
| `erasetextwindow` | 24 |
| `setwindow` | 22 |
| `cellcheckspbtn` | 20 |
| `click` | 18 |
| `spbtn` | 18 |
| `btndef` | 17 |
| `return` | 15 |
| `btnwait` | 11 |
| `wait` | 10 |
| `print` | 8 |
| `add` | 8 |
| `` | 7 |
| `gosub` | 6 |
| `effect` | 5 |
| `dwaveloop` | 5 |
| `jumpb` | 4 |

## 文本量最大的标签 Top 20

| 标签 | 字符数 | 指令数 |
|------|--------|--------|
| `honpen3` | 21935 | 219 |
| `honpen3_voice` | 20707 | 280 |
| `honpen4_voice` | 17871 | 241 |
| `honpen4` | 17660 | 191 |
| `honpen6` | 16968 | 216 |
| `honpen6_voice` | 16566 | 289 |
| `honpen2` | 16057 | 160 |
| `honpen8_voice` | 14780 | 274 |
| `honpen2_voice` | 14624 | 219 |
| `honpen8` | 14451 | 179 |
| `honpen7` | 13583 | 163 |
| `honpen5` | 13349 | 164 |
| `honpen7_voice` | 12985 | 199 |
| `honpen5_voice` | 11965 | 212 |
| `image_voice` | 7489 | 101 |
| `image` | 7453 | 88 |
| `honpen9_voice` | 6178 | 142 |
| `honpen9` | 5501 | 112 |
| `ns02` | 2960 | 1 |
| `nsha` | 2516 | 1 |

## 媒体切换指令

| 指令 | 次数 |
|------|------|
| `bg` | 827 |

## 跳转边（前 40）

| 源 | 目标 | 指令 |
|----|------|------|
| `mini_title` | `mini_title_clear` | `gosub` |
| `ns01` | `tc12` | `goto` |
| `ns02` | `tc12` | `goto` |
| `ns03` | `tc12` | `goto` |
| `ns04` | `tc12` | `goto` |
| `nsgp` | `tc12` | `goto` |
| `nsha` | `tc12` | `goto` |
| `ns05` | `title` | `goto` |
| `ns05` | `start` | `goto` |
| `image` | `honpen2` | `goto` |
| `honpen2` | `mini_title` | `goto` |
| `honpen3` | `mini_title` | `goto` |
| `honpen4` | `mini_title` | `goto` |
| `honpen5` | `mini_title` | `goto` |
| `honpen6` | `mini_title` | `goto` |
| `honpen7` | `mini_title` | `goto` |
| `honpen8` | `mini_title` | `goto` |
| `honpen9` | `title` | `goto` |
| `image_voice` | `honpen2_voice` | `goto` |
| `honpen2_voice` | `mini_title_voice` | `goto` |
| `honpen3_voice` | `mini_title_voice` | `goto` |
| `honpen4_voice` | `mini_title_voice` | `goto` |
| `honpen5_voice` | `mini_title_voice` | `goto` |
| `honpen6_voice` | `mini_title_voice` | `goto` |
| `honpen7_voice` | `mini_title_voice` | `goto` |
| `honpen8_voice` | `mini_title_voice` | `goto` |
| `honpen9_voice` | `title` | `goto` |
| `textbtnloop` | `textbtnloop` | `goto` |
| `customsel_loop` | `customsel_loop` | `goto` |
| `systemmenu_loop` | `systemmenu_loop` | `goto` |
| `reset_yesno_loop` | `reset_yesno_loop` | `goto` |
| `quit_yesno_loop` | `quit_yesno_loop` | `goto` |
| `config` | `config_barload` | `gosub` |
| `config_loop` | `config_exbtnmake` | `gosub` |
| `config_loop` | `config_loop` | `goto` |
| `saveload` | `saveload_spload` | `gosub` |
| `saveload_loop` | `saveload_loop` | `goto` |
| `end_saveload` | `saveload_spclear` | `gosub` |
| `saveload_yesno_loop` | `saveload_yesno_loop` | `goto` |
| `soundmode_loop` | `soundmode_loop` | `goto` |