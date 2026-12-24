# Optional Autostart Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 在控制台增加可选开机自启开关，关闭不停止当前服务，开启安全恢复 LaunchAgent 且不重复实例。

**Architecture:** 独立 Bash 脚本管理 Enabled 配置和 launchd 生命周期，console 动作通过所选终端调用；SwiftUI 异步展示和修改开关。安装器尊重关闭状态。

**Tech Stack:** Bash、AppleScript、launchd、SwiftUI、Foundation

**Spec:** `docs/superpowers/specs/2026-12-24-optional-autostart-design.md`

## Global Constraints

- 无配置时默认 Enabled=true；关闭不得停止现有 screen 服务。
- 所有 launchd 操作支持测试覆盖，正式 LaunchAgent、选择文件和服务不得在测试中修改。
- 开启/关闭均校验结果并恢复失败前状态；启用时不得产生重复 screen。
- 无第三方依赖或测试框架；一次性隔离 RED/GREEN 检查，不新增测试文件。

## Review Focus

- 失败卸载、删除和 bootstrap 必须恢复旧状态：Task 1 覆盖故障注入。
- 外部删除 LaunchAgent 后 GUI 状态应正确刷新：Task 2 覆盖。
- 禁用后重新安装不得悄悄启用：Task 1 验证 install.sh。
- 切换期间不能重复动作或 screen：Task 1/2 验证锁和幂等。

---

### Task 1: Autostart 脚本与 console/install 集成

**Files:**
- Create: `Scripts/autostart.sh`
- Modify: `Scripts/console-action.applescript`
- Modify: `Scripts/install.sh`
- Modify: `Scripts/build.sh`

**Interfaces:**
- Produces: `autostart.sh enable|disable|status`；console 动作 `autostart-enable|autostart-disable`。
- Overrides: `KIMI_WEB_AUTOSTART_CONFIG`、`KIMI_WEB_LAUNCHAGENT_PLIST`、`KIMI_WEB_LAUNCH_DOMAIN`、`KIMI_WEB_LAUNCH_LABEL`、`KIMI_WEB_LAUNCHCTL`。

- [ ] **Step 1: 建立隔离失败检查**
  用临时 HOME/plist 和假 launchctl 验证脚本不存在、enable 不写配置/不加载、disable 不调用 manager stop，生产 agent 状态不变。

- [ ] **Step 2: 实现配置与启停恢复**
  默认 true、原子配置写入、enable bootstrap+RunAtLoad、disable bootout/wait/delete，失败恢复；status 同时参考配置和文件。

- [ ] **Step 3: 接入动作层与安装器**
  console 通过所选终端执行启停；install 在 false 时不创建/加载 agent，true 时保持原迁移行为；build 打包 autostart.sh。

- [ ] **Step 4: 隔离验收并提交**
  覆盖 enable/disable/status、幂等、故障恢复、install false/true、无重复 screen；编译和构建后提交。

### Task 2: GUI 开关、文档与验收

**Files:**
- Modify: `Sources/ConsoleController.swift`
- Modify: `Sources/ContentView.swift`
- Modify: `README.md`
- Modify: `app-template/Info.plist`

**Interfaces:**
- Consumes: Task 1 console 动作和状态协议。

- [ ] **Step 1: 异步状态与切换**
  初始化/刷新读取状态；切换调用对应动作并禁用开关，失败恢复显示，不能重复点击或自动执行其他服务动作。

- [ ] **Step 2: GUI 与文档版本**
  添加「开机自启」Toggle，说明关闭不停止服务、开启立即执行启动器；README 更新，版本 1.3/build 4。

- [ ] **Step 3: 验收与提交**
  验证异步状态、外部删除恢复显示、编译和完整回归；安装后检查默认开关、服务与 agent，再合并推送。
