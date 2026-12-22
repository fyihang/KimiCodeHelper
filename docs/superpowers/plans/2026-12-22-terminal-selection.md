# Terminal Selection Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 默认保留 Terminal，并让用户选择 iTerm、Warp、Ghostty、WezTerm 或其他终端来承载所有服务动作和登录自启。

**Architecture:** 共享 AppleScript 适配器从统一 plist 读取终端选择，以私有 wrapper/started/result 协议启动动作；控制台动作与精简登录事务复用它。Swift 终端模型负责 App 发现、选择和配置保存，GUI 只显示与修改选择。

**Tech Stack:** SwiftUI/AppKit、AppleScript、Bash、Warp Tab Config/URI、WezTerm CLI、macOS LaunchServices

**Spec:** `docs/superpowers/specs/2026-12-22-terminal-selection-design.md`

## Global Constraints

- 无选择文件时默认 `com.apple.Terminal`，现有生产服务和选择不得被测试修改。
- 不得静默回退 Terminal；启动成功不宣称 FDA 已继承，权限验证单独记录。
- 控制台保留持久任务/锁；登录自启为精简事务，不写控制台 task.state/task.lock。
- 所有临时文件私有且按任务唯一；started 10 秒、普通动作/登录 60 秒、更新 30 分钟、attach 持续等待。
- 无第三方依赖或测试框架；一次性隔离检查，不新增测试文件。

## Review Focus

- 五种原生适配和 generic 不得覆盖用户配置或错误关闭旧窗口：Task 1 验证唯一文件、引用/ID 和清理。
- App 退出或终端无结果不能造成无限静默等待：Task 1 验证超时和遗留文件规则。
- 登录不得覆盖控制台任务状态：Task 1 验证精简事务。
- 未安装、已删除、损坏配置和不受支持 App 必须明确报错：Task 1/2 覆盖。
- 选择变化不得自动重启或修改生产权限：Task 2 验证仅保存和下次重启提示。

---

### Task 1: 共享终端适配器与登录/安装集成

**Files:**
- Create: `Scripts/terminal-adapter.applescript`
- Modify: `Scripts/console-action.applescript`
- Modify: `Scripts/login-bootstrap.applescript`
- Modify: `Scripts/install.sh`
- Modify: `Scripts/build.sh`

**Interfaces:**
- Produces: `osascript terminal-adapter.applescript <action> <command> <result-path> <state-dir>`，读取 `KIMI_WEB_TERMINAL_CONFIG` 及测试覆盖，返回 succeeded 或非零。
- Consumes: 现有 console shell transaction 和 manager；build Resources 增加 adapter。
- Modes: `appleTerminal`、`iTerm`、`warp`、`ghostty`、`wezterm`、`generic`。

- [ ] **Step 1: 建立隔离 RED 基线**
  用临时选择 plist、state/config/URL 和替身 App/CLI 验证 adapter 不存在时失败；记录生产选择文件和 screen 状态，测试后不得变化。

- [ ] **Step 2: 实现选择读取与 wrapper 协议**
  默认 Terminal，校验 mode/App/版本；生成 0700 wrapper、唯一 started/result，覆盖 started 超时、结果等待、调用方退出和 24 小时 stale 清理。generic 使用 `open -a`，不假定窗口能力。

- [ ] **Step 3: 实现五种原生分发**
  Terminal/iTerm 保留引用式窗口管理；Warp 生成唯一 TOML+URI 并清理；Ghostty 动态编译原生 AppleScript、校验 1.3+ 和 window id；WezTerm 等待 mux 并使用 pane id。成功/失败 shell 生命周期遵循 spec。

- [ ] **Step 4: 接入控制台、登录和安装器**
  console 用 adapter 替换写死 Terminal 块；login 复用 adapter 但保持精简事务；install 按选择检查 App/CLI/版本并显示授权名称；build 打包 adapter。

- [ ] **Step 5: 隔离验收**
  覆盖各 mode 的生成参数、启动/停止/失败、超时、清理和登录不写控制台状态；实机仅测试已安装 Terminal/iTerm，其他未安装项明确未验证。提交更改。

### Task 2: Swift 终端模型与控制台选择界面

**Files:**
- Create: `Sources/TerminalSelection.swift`
- Modify: `Sources/ConsoleController.swift`
- Modify: `Sources/ContentView.swift`

**Interfaces:**
- Produces: 已安装终端发现、当前选择、保存选择、其他 App 选取和显示名称；环境覆盖与 Task 1 一致。
- Consumes: `~/Library/Application Support/KimiWeb/terminal.plist`。

- [ ] **Step 1: 实现终端模型 RED/GREEN**
  覆盖无配置默认 Terminal、五种已知 bundle、未安装过滤、其他 App bundle 校验、损坏配置和原子保存；使用临时 HOME/config。

- [ ] **Step 2: 接入控制器**
  异步载入/保存选择，传递 `KIMI_WEB_TERMINAL_CONFIG` 给动作层；选择变化不调用 start/stop/restart/update，不修改正在运行会话，显示下次启动/重启生效。

- [ ] **Step 3: 接入 SwiftUI**
  添加终端 Picker 和「选择其他 App…」NSOpenPanel；显示当前终端与原生/兼容模式提示，按钮文案改为「接回终端」，错误包含终端名称。

- [ ] **Step 4: 编译与隔离验收**
  macOS 13 swiftc 编译；验证选择保存、无效 App、无自动服务动作和生产选择不变。提交更改。

### Task 3: 文档、构建安装与实机验收

**Files:**
- Modify: `README.md`
- Modify: `app-template/Info.plist`

**Interfaces:**
- Produces: 更新后的控制台 App 和完整支持矩阵文档。

- [ ] **Step 1: 更新文档和版本**
  说明五种原生接口、generic 限制、各自 FDA/Automation、切换时机、临时 Warp TOML、超时与未验证限制；更新版本号。

- [ ] **Step 2: 完整构建与回归**
  运行 Shell/AppleScript/Swift/plist/icon/signature 检查及隔离动作回归；生产选择、plist、服务和 LaunchAgent 不变。

- [ ] **Step 3: 安装与默认路径验收**
  替换 `/Applications/Kimi Web.app`，确认默认 Terminal、选择器、当前命令和 HTTP 200；不自动切换生产终端。

- [ ] **Step 4: 可用第三方终端验收**
  用隔离配置测试本机 iTerm；如用户已授予权限，可读受保护路径验证归属，否则明确未验证。Warp/Ghostty/WezTerm 未安装时仅记录生成/静态检查，不宣称实机通过。
