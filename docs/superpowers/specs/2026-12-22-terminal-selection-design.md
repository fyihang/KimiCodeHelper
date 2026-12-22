# 可选择终端设计

## 目标与约束

默认继续使用 Apple Terminal；用户可在图形控制台选择 iTerm、Warp、Ghostty、WezTerm 或其他 macOS 终端 App。服务的启动、重启、更新和登录自启必须由所选终端创建，以继承该终端的完全磁盘访问权限。切换选择不会自动中断或迁移正在运行的服务。

## 方案比较

- **五种终端原生适配 + 通用兼容模式（已选择）**：分别使用各终端公开接口；其他 App 通过 `.command` 启动。
- **所有终端统一 `open -a`**：代码较少，但会牺牲原生能力，排除。
- **仅支持 Terminal/iTerm**：不满足用户要求，排除。

## 配置与界面

- 新增 `~/Library/Application Support/KimiWeb/terminal.plist`，保存 bundle identifier、App 路径、显示名称和模式（`appleTerminal`/`iTerm`/`warp`/`ghostty`/`wezterm`/`generic`）。文件不存在时默认 `com.apple.Terminal`，现有用户无需迁移。
- 控制台新增「终端应用」选择器，列出五种已安装的原生支持终端，并允许通过 `NSOpenPanel` 选择其他 `.app`。选择其他 App 时验证 bundle 信息。
- 选择立即保存，但不自动重启服务；界面提示「将在下次启动或重启时使用」。当前服务状态继续显示实际 screen 会话。
- 「接回 Terminal」等文案改为通用「接回终端」；错误信息包含当前所选终端名称。
- 测试通过 `KIMI_WEB_TERMINAL_CONFIG` 和终端选择环境覆盖使用隔离配置，避免改动生产选择。

## 原生适配

共同要求：登录启动器和控制台动作层只共用底层终端适配与 started/result 协议，不得静默回退 Terminal，不得完全退出终端 App。控制台动作保留现有 screen+HTTP 就绪、持久状态、锁和失败诊断；登录启动采用独立精简事务，不写 `task.state`、不占用 `task.lock`，只记录启动日志并等待 screen+HTTP，避免登录与控制台任务互相覆盖。

- **Terminal**：保留 `do script`、tab TTY 窗口身份、结果轮询和成功关窗逻辑。
- **iTerm**：使用 `create window with default profile command`，保存返回的 window/session 引用并按引用关闭，不使用前台窗口。
- **Warp**：为每次动作生成唯一临时 Tab Config TOML 到 `~/.warp/tab_configs/`，通过 `warp://tab_config/<唯一名称>?new_window=true` 启动。配置启动 shell 包装器，成功后退出 shell，失败进入诊断 shell；结果后清理临时 TOML。Warp 没有窗口控制 API，成功关窗依赖 shell 生命周期及 Warp 设置，仍可能保留窗口。
- **Ghostty**：要求 macOS 版 1.3 或更高且未禁用 `macos-applescript`。使用 `new surface configuration` 设置命令，以 `new window with configuration` 创建并保存 window id；成功调用 `close window` 仅关闭该窗口，失败保留。版本或权限不足时明确报错。
- **WezTerm**：使用 App 内 `Contents/MacOS/wezterm cli spawn --new-window -- <包装器>`，保存返回 pane id；必要时先启动 App 并等待 mux 可用。包装器成功退出、失败进入诊断 shell；是否关闭窗口遵循 WezTerm 的 pane 退出行为。

## 其他 App 兼容模式

- 在权限受限的状态目录生成 mode 0700 的临时 `.command` 文件，使用 `/usr/bin/open -a <所选 App>` 打开；所有路径安全引用。
- 脚本立即写 started 标记，结束写 succeeded/failed 结果。短时间内没有 started 标记则报告该 App 不支持此启动方式，不静默回退 Terminal。
- 通用模式不假定能读取窗口、TTY 或忙碌状态，也不强制自动关窗；成功后窗口可能保留，登录自启也可能出现窗口。
- 用户必须确认所选 App 支持打开 `.command`，并为该 App 授予完全磁盘访问和自动化权限。

## 权限归属与自动化授权

- 每个适配必须在所选终端内执行包装器；仅打开 App 不算成功。启动/HTTP 就绪不自动等同于完全磁盘访问已生效。
- 对已安装终端的实机验收应从该终端上下文读取一个用户确认存在的受保护路径，分别覆盖交互启动和注销重登；未执行或失败时明确标记「权限继承未验证/失败」，不得宣称支持已验证。
- 控制台发起的 AppleScript 自动化由控制台/`osascript` 触发授权。登录 LaunchAgent 无法可靠交互弹窗，因此用户切换到新终端后应先通过控制台执行一次动作完成自动化授权，再依赖登录自启。
- 每种终端分别授予完全磁盘访问；权限不随选择器自动转移。

## 临时文件与等待协议

- 调用方在私有状态目录创建唯一 wrapper、started 和 result 文件；终端包装器写 started/result，调用方负责读取。started 最长等待 10 秒，超时判定启动方式不兼容或授权阻塞。
- start/stop/restart 和登录启动最长等待 60 秒；update 最长等待 30 分钟；attach 持续到用户脱离。Terminal/iTerm/Ghostty 能通过引用发现窗口提前消失且 result 不存在时立即失败，其他适配依赖超时。
- 调用方在结果或超时后清理 wrapper、started/result 和 Warp 临时 TOML；持久 console 日志保留。调用方退出不取消终端任务，遗留结果由后续调用按任务 ID 和 24 小时年龄清理，不能删除活动任务文件。
- 登录启动有本地 result 消费者，但不写控制台任务状态；控制台退出后的任务仍完成持久 state/log，这与现有恢复语义一致。

## 安装、自启与文档

- `install.sh` 读取所选终端，检查 App/CLI 和版本要求，授权提示使用所选名称；默认仍为 Terminal。
- 现有 LaunchAgent label 和 plist 不变，登录时由启动器动态读取选择。当前正在运行的服务不因修改选择而改变权限归属。
- README 提供支持矩阵，说明各终端启动接口、自动关窗限制、切换时机和所需权限。Warp 的临时 Tab Config 是唯一直接写入所选终端配置的适配；唯一文件名不得覆盖用户配置。
- 所有临时命令文件、started/result 和 Warp TOML 都不得泄露参数到全局可写位置。

## 非目标

- 不保证所有其他第三方终端兼容，不通过 GUI 自动修改完全磁盘访问/TCC。
- 不在选择变化时自动停止服务，不同时混用多个终端启动同一个 screen 会话。
- 不为 Warp 伪造不存在的窗口控制 API，不对未安装终端宣称实机验证。

## 验证

- 默认无配置时 Terminal 行为不变；选择保存、无效 App、App 被删除和配置损坏均有明确处理。
- 用隔离 screen/config/state/URL 验证 Terminal、iTerm 和可用原生终端的启动、停止、更新替身、自启启动器与失败路径；不操作正式服务。
- Warp 验证临时 TOML 唯一性、URI、清理及成功/失败 shell 生命周期；Ghostty 验证版本/窗口 id；WezTerm 验证 pane id/mux 等待。本机未安装或权限阻塞的项目明确标记未实机验证。
- 用通用模式替身 App 验证 `.command`、started/result 和窗口保留语义。
- 生产 Terminal 配置保持不变；安装新控制台后确认默认选择和 HTTP 200。
