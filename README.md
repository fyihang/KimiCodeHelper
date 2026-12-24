[![License: MITNC-1.0](https://img.shields.io/badge/License-MITNC--1.0-red.svg)](https://github.com/the-shop/mitnc/blob/main/LICENSE)

# KimiCodeHelper

用用户选择的 macOS 终端和 detached `screen` 会话运行 [Kimi Code](https://www.kimi.com/code) Web 服务，并提供带原创图标的 SwiftUI 图形控制台。服务在后台持续运行，支持登录后自动启动、自定义运行命令、在线更新，并可随时接回会话查看输出。默认使用 Terminal，也可选择 iTerm、Warp、Ghostty、WezTerm 或其他兼容 App。

## 工作原理

`Scripts/kimi-web.sh` 从现有配置读取 `ProgramArguments`，在名为 `kimi-web` 的 `screen` 会话中运行服务；异常退出时等待 5 秒后重试。登录 LaunchAgent 调用 `Scripts/login-bootstrap.applescript`，共享终端适配器读取 `terminal.plist`，由所选终端创建会话。

所选终端的完全磁盘访问权限因此可以传递给服务，避免直接由 launchd 启动时访问 iCloud 目录出现权限错误。启动成功和 HTTP 就绪并不自动证明权限继承已生效，每种终端仍需分别授权和验证。

## 环境要求

- macOS 13 或更高版本
- 已安装 [Kimi Code CLI](https://www.kimi.com/code/docs/en/)
- 系统自带的 Terminal、`/usr/bin/screen` 和 `/usr/bin/osascript`
- 构建图形控制台需要 Xcode 或 Command Line Tools 提供的 Swift 工具链
- 已有服务配置：`~/Library/Application Support/KimiWeb/com.kimi.web.plist`，其中包含 Kimi Web 的 `ProgramArguments`

## 授权所选终端

1. 打开「系统设置 → 隐私与安全性 → 完全磁盘访问权限」。
2. 为每种实际使用的终端分别开启权限，并按系统提示重启该终端。
3. 切换终端后，先通过控制台执行一次动作以完成 Automation 授权；登录 LaunchAgent 无法可靠显示交互授权窗口。
4. 安装并启动服务后，让所选终端保持后台运行，**不要完全退出它**。Terminal/iTerm/Ghostty 通常可以关闭成功窗口，其他终端的行为见下表。

本项目不会修改 TCC 数据库，也不会绕过 SIP。

## 图形控制台

控制台直接读写命令 plist 和终端选择 plist，另会读取日志；Warp 适配还会创建唯一临时 Tab Config。控制台不是服务宿主，也不会在打开时自动启动服务。启动、停止、重启、接回和更新都通过所选终端执行。**不要给 Kimi Web App 开放完全磁盘访问权限**；按 macOS 提示允许它控制所选终端即可。关闭控制台窗口会退出 App，但不会停止服务，也不会取消终端中已经开始的任务。

构建并安装到「应用程序」：

```bash
./Scripts/build.sh
/usr/bin/ditto "dist/Kimi Web.app" "/Applications/Kimi Web.app"
/usr/bin/xattr -dr com.apple.quarantine "/Applications/Kimi Web.app"
/usr/bin/codesign --force --deep --sign - --timestamp=none "/Applications/Kimi Web.app"
open -a "/Applications/Kimi Web.app"
```

本地 ad-hoc 构建从 iCloud 等位置复制后可能带有 quarantine 标记，以上命令会在启动前清理并重新签名。若向其他用户分发，应改用 Developer ID 签名和 Apple 公证，而不是手动清理标记。

构建不使用第三方依赖。产物为 `dist/Kimi Web.app`，bundle identifier 为 `com.kimi.web.console`；管理脚本和共享终端适配器均包含在 App 内，不依赖 iCloud 项目路径。重新安装只会替换控制台 App，不修改登录 LaunchAgent 或现有服务配置。

控制台显示 screen、服务 PID、Kimi 版本和 Web 可达性，并提供启动、重启、停止、打开 Web、接回终端和更新按钮。主界面支持纵向滚动。打开 Web 使用 `http://127.0.0.1:58627/`；接回后按 `Control-A`，再按 `D` 脱离。

### 终端选择与支持

「终端应用」选择器只显示已安装的原生支持终端，也可选择其他 App。选择立即保存到 `~/Library/Application Support/KimiWeb/terminal.plist`，**不会自动重启当前服务**，下次启动或重启才使用新终端。配置文件不存在时默认 Terminal。

| 终端 | 原生启动方式 | 成功窗口行为 |
| --- | --- | --- |
| Terminal | AppleScript `do script` | 按本次 tab/TTY 身份关闭 |
| iTerm | AppleScript 创建窗口并写入指定 session | 按本次 window 引用关闭 |
| Warp | 临时 Tab Config + `warp://tab_config/...` | 依赖 shell 退出及 Warp 设置，可能保留 |
| Ghostty 1.3+ | AppleScript surface configuration/new window | 按本次 window id 关闭 |
| WezTerm | `wezterm cli spawn --new-window` | 遵循 pane 退出行为 |
| 其他 App | 打开私有临时 `.command` | 不保证自动关闭 |

其他 App 必须支持打开 `.command`。started 标记 10 秒未出现时报告不兼容或授权阻塞，不会回退 Terminal。普通动作和登录等待最多 60 秒，更新最多 30 分钟，接回会话持续到用户脱离。通用模式以及 Warp/WezTerm 的窗口行为可能使登录自启保留窗口。

原生支持按各 App 的默认安装路径选择，避免 LaunchServices 启动错误副本；同一 bundle 的非默认路径会明确按通用兼容模式处理。终端分发 AppleEvent 最多等待 60 秒，普通控制台进程超时为 130 秒，更新为 1830 秒，不会无限停留在忙碌状态。

### 可选开机自启

「开机自启」默认开启。关闭时会卸载并删除 `~/Library/LaunchAgents/com.kimi.web.terminal.plist`，只影响后续登录，**不会停止当前 screen 服务或 Web 会话**。开启时重新生成并加载 LaunchAgent；启动器会立即执行一次，但管理脚本幂等，不会创建第二个 screen 实例。

开关配置位于 `~/Library/Application Support/KimiWeb/autostart.plist`。卸载失败、删除失败或 bootstrap 失败时会尽量恢复之前的状态。重新运行 `Scripts/install.sh` 时，关闭配置也会得到尊重，不会自动重新启用自启。

### 命令编辑

「运行命令」编辑区载入服务配置中的完整 `ProgramArguments`。程序必须是可执行文件的绝对路径；参数可使用单引号、双引号和反斜线引用，但不会经过 shell，也不会展开变量、命令替换、管道或重定向。

「保存」只更新现有配置，服务重启后才使用新命令；「保存并重启」会先保存，成功后立即重启。应用按原始文件的 SHA-256 检测外部修改，发现冲突时不会覆盖配置，也不会重启；写入使用 `NSFileCoordinator` 协调，仅保护参与协调的写入方。PlistBuddy 等不配合协调的直接写入不受该保护，基于摘要的冲突检测也不能保证检测或防止所有并发覆盖。检查外部修改后点击「重新加载」可载入最新配置；继续编辑时，后台刷新不会覆盖未保存草稿。

### 原创图标

`app-template/icon.png` 是使用 AppKit/CoreGraphics 绘制的 1024×1024 原创图标，以深色圆角终端、`>_` 和绿色状态点构成，不含官方图标素材。构建脚本使用系统自带的 `sips` 生成标准 iconset 尺寸，再由 `iconutil` 生成 App 内的 `Contents/Resources/icon.icns`。

### 更新、日志与恢复

点击「更新 Kimi Code」并确认后，所选终端会执行 `~/.kimi-code/bin/kimi update -y`。若服务原本正在运行，会先停止服务，**更新期间 Web 会暂时中断**。更新成功后无论原状态如何都会自动启动服务，并在最多 30 秒内同时确认 screen 会话和 HTTP 就绪。更新失败时，仅在服务原本运行的情况下尝试启动当前残留的二进制；这只是服务恢复尝试，**不保证二进制回滚**。

动作状态和输出保存在：

- `~/Library/Logs/KimiWeb/task.state`
- `~/Library/Logs/KimiWeb/console.log`

登录自启使用精简事务，另写 `login.log`，不会覆盖上述控制台任务状态或锁。重新打开 App 会读取持久状态并继续显示，不会重复执行已开始的任务。成功的 Terminal/iTerm/Ghostty 窗口按本次创建的身份关闭；其他终端遵循各自 shell/pane 行为。失败窗口保留供诊断，更新成功但服务恢复失败也会明确报错。控制台不自动检查更新、不更新自身，也不提供版本回滚。

## 安装与迁移

在本机所选终端中运行：

```bash
cd /path/to/KimiCodeHelper
./Scripts/install.sh
```

安装器会要求确认所选终端已获得完全磁盘访问权限，并检查 App、CLI、版本、脚本和配置。确认后，它会：

1. 生成并校验 `~/Library/LaunchAgents/com.kimi.web.terminal.plist`。
2. 暂时卸载旧 `com.kimi.web` 服务，加载 label 为 `com.kimi.web.terminal` 的新 LaunchAgent；`RunAtLoad` 会立即调用所选终端启动器，之后也在每次登录时启动。
3. 确认 `kimi-web` screen 会话实际运行后，才删除旧 `~/Library/LaunchAgents/com.kimi.web.plist`，避免登录时双实例。

如果启动器失败或确认超时，安装器会返回非零状态，卸载并删除新 LaunchAgent，并从保留的旧 plist 恢复旧服务；旧自启配置只会在确认成功后删除。安装会暂时中断旧服务，请在不需要保持现有远程会话时执行。

## 日常管理

```bash
./Scripts/kimi-web.sh start
./Scripts/kimi-web.sh stop
./Scripts/kimi-web.sh restart
./Scripts/kimi-web.sh status
./Scripts/kimi-web.sh attach
```

| 命令 | 作用 |
| --- | --- |
| `start` | 创建 detached `screen` 会话；已运行时不会重复创建 |
| `stop` | 停止会话及其服务进程，不会被运行循环重新拉起 |
| `restart` | 停止后重新启动 |
| `status` | 查询会话是否运行 |
| `attach` | 接回会话查看实时输出 |
| `run` | 前台运行服务并在异常退出后重试；通常由 `start` 内部调用 |

接回后按 `Control-A`，再按 `D`，可离开会话而不停止服务。

## 卸载

```bash
./Scripts/uninstall.sh
```

卸载只卸载并删除新 `com.kimi.web.terminal` LaunchAgent，然后停止 `kimi-web` 会话。它不会操作旧 `com.kimi.web`，也不会删除 `~/Library/Application Support/KimiWeb/com.kimi.web.plist` 或其他用户配置。

## 配置与自启

- 启动参数：`~/Library/Application Support/KimiWeb/com.kimi.web.plist` 中的 `ProgramArguments`
- 终端选择：`~/Library/Application Support/KimiWeb/terminal.plist`（不存在时为 Terminal）
- 新 LaunchAgent：`~/Library/LaunchAgents/com.kimi.web.terminal.plist`
- 新 launchd label：`com.kimi.web.terminal`
- 默认 screen 会话：`kimi-web`

修改启动参数后运行 `./Scripts/kimi-web.sh restart` 使其生效。自启发生在用户登录后，不是登录前的系统守护进程。

## ⚠️ 安全提示

`--dangerous-bypass-auth` 会完全关闭 Kimi Code 的鉴权：任何能访问到该端口的人都将获得你机器上的完整会话、文件和 shell 权限。

- **务必**在隧道层加保护：Cloudflare Access（推荐，零信任）、Basic Auth 或 IP 白名单。
- 不建议在不可信网络中直接暴露端口。
- 远程操作结束后可运行 `./Scripts/kimi-web.sh stop` 停止服务。

## 免责声明

本项目与 Moonshot AI（月之暗面）无关，亦非官方项目。Kimi Code 及相关商标归 Moonshot AI 所有。

## License

[MITNC-1.0](LICENSE)
