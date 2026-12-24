# 可选开机自启设计

## 目标

在图形控制台增加「开机自启」开关，默认保持当前开启状态。用户关闭后，Kimi Web 不再随登录启动，但当前 detached screen 服务继续运行；重新开启时恢复 LaunchAgent，且不重复创建 screen 会话。

## 方案

- **LaunchAgent 启停（已选择）**：开启时生成并 bootstrap `com.kimi.web.terminal`，关闭时 bootout 并删除 plist；配置只影响后续登录，符合用户要求。
- **关闭时停止服务**：会中断当前 Web/远程会话，不符合要求，排除。
- **仅修改配置但不动 LaunchAgent**：登录行为不一致，排除。

## 行为与恢复

- 新增 `~/Library/Application Support/KimiWeb/autostart.plist` 保存 `Enabled`；缺失时默认 true。实际开关状态同时参考配置与 LaunchAgent 是否存在，外部改动也能在刷新时反映。
- 开启：先写/校验 plist 并 bootstrap，成功后写 Enabled=true；失败则清理新 plist 并恢复原状态。
- 关闭：先 bootout 并等待卸载，再删除 plist，最后写 Enabled=false；任一步失败则恢复旧配置与 LaunchAgent。不得调用 `kimi-web.sh stop`。
- `Scripts/autostart.sh enable|disable|status` 负责操作，支持测试用 launchctl/plist/label/domain 覆盖，避免影响正式服务。
- `Scripts/console-action.applescript` 新增 `autostart-enable|autostart-disable` 动作，通过所选终端执行。GUI 异步调用，操作期间禁用开关，错误提示不覆盖其他状态。
- `Scripts/install.sh` 在 Enabled=false 时只完成旧服务清理，不创建/加载新 LaunchAgent；不会偷偷重新开启自启。
- 开启时 `RunAtLoad` 可调用启动器，但管理脚本幂等，不能产生第二个 screen 实例。

## 界面与文档

- 在终端选择器附近显示「开机自启」开关及执行状态/错误；不自动修改其他配置。
- README 说明默认开启、关闭不停止当前服务、开启时启动器会立即执行一次，以及失败恢复行为；App 版本升级至 1.3/build 4。

## 验证

- 用隔离 plist 和假 launchctl 覆盖默认开启、开启、关闭、重复操作、卸载失败恢复、删除失败恢复、状态读取和无重复 screen。
- 验证 install.sh 在 false 时不加载 agent，在 true 时保持原行为；生产 LaunchAgent、服务和选择文件在测试后不变。
- 完整构建、AppleScript/Swift 编译、隔离控制台操作及安装后 GUI 验收。
