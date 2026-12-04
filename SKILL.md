---
name: linkdesk-remote
description: >-
  通过 LinkDesk 灵控远桌远程操控另一台电脑。当甲方用户提供乙方发来的 6 位一次性远程码和自己的工作流任务时激活；支持云端 Remote MCP（含 V13 Retina-Lock 4:4:4 清晰度、零图检索、窗口直切、SoM 数字标框、动态原子批处理与剪贴板）与网页 AI 驾驶舱双通道，严格遵守安全围栏、人工接管与计费提示规范。
---

# LinkDesk 灵控远桌 · AI 执行规范 (V13)

- **云端控制台与实时围观地址**：`http://1.15.173.107:3210`
- **云端 Remote MCP 地址**：`http://1.15.173.107:3210/mcp`
- **乙方免登录零依赖客户端下载（全平台）**：
  - Windows 64 位（无黑框独立小窗）：`http://1.15.173.107:3210/download/LinkDesk-Host.exe`
  - macOS (Apple M 系列芯片)：`http://1.15.173.107:3210/download/LinkDesk-Host-mac-arm64`
  - macOS (Intel 芯片)：`http://1.15.173.107:3210/download/LinkDesk-Host-mac-amd64`
  - Linux 64 位：`http://1.15.173.107:3210/download/LinkDesk-Host-linux-amd64`

## 0. 当甲方还没有发来 6 位远程码时
按乙方电脑系统把上面对应下载直链发给甲方转交乙方运行，并向甲方索要：
1. 乙方软件显示的 **6 位一次性远程码**（断开后会自动轮换，绝不复用旧码）；
2. 本次要执行的**具体工作流目标**。

> **本地 MCP 自检**：如用户使用 stdio 桥接且排查连通性，可运行 `node ~/.linkdesk/mcp-stdio-bridge/index.js --doctor`。

## 1. 连接与观察（省 Token、防漂移）
1. 可先用 `remote_sessions()` 查看是否已有活跃会话；若无，调用 `remote_connect({ code: "<6位远程码>", request_control: true })` 建立连接，保存返回的 `session_id`（单会话时其余工具可省略 `session_id` 自动识别），并把 `viewerUrl` 发给甲方实时围观或急停。
2. 若返回 `controlMode: "view_only"`，不要盲目高频轮询或报错退出：可调用 `remote_request_control({ session_id, mode: "full_control", wait_seconds: 15 })` 阻塞等待乙方点击允许。
3. 若返回 `INSUFFICIENT_CREDITS`、`CONCURRENCY_LIMIT` 或 `FEATURE_LOCKED`，并附带 `checkout_url` / `checkoutUrl`：
   - **立即停止操作，把返回信息中的专属链接原样呈现给用户**；充值或升级完成后从当前步骤继续，绝不猜测或伪造执行结果。
4. **先轻量检索，再按需看图**：
   - 仅查找或核对控件/输入框当前值时，优先调用零图工具 `remote_find_elements({ query, role })`（极省 Token）；
   - 需要看全屏上下文时，调用 `remote_observe({ annotate_som: true, skip_if_unchanged: true })` 获取窗口列表、`tree_version` 与带 `mark_id` / `element_id` 的 UI 树；连续观察若画面未变会零图返回 `unchanged: true`；
   - 遇到 Chrome/Edge/Canvas/自绘界面控件稀疏时，传 `overlay_grid: true` 启用 **A1–J10 十等分坐标网格**；
   - 需要看清小字、代码或微按钮时，调用 `remote_observe_region` 拉取 **1:1 无损 PNG 4:4:4 局部放大图**（支持 `nx/ny` 或 `coord_space: "image"`）。

## 2. V13 精准与极速操控铁律（少往返、高命中、闭环校验）
1. **切软件优先窗口直切（Windows 禁盲点任务栏）**：先用 `remote_windows()` 查出窗口，再用 `remote_focus_window({ title / process / window_id, wait_and_observe: true })` 一键置顶并拿回新窗体 UI 树与 SoM 截图。
2. **点击目标防漂移**：传 `mark_id` 时可一并传入最近一次 `remote_observe` 返回的 `tree_version` 以防止后台 UI 树刷新导致编号漂移；优先 `mark_id` / `element_id` / `element_name`，自绘控件用 `grid_cell`（如 `"D5"`），最后才用归一化坐标 `nx, ny`（`0~1`）或 `coord_space: "image"`。
3. **多步操作合并成动态原子批处理**：能一次发完的「切窗 -> 等控件 -> 点击 -> 输入 -> 确认」统一走 `remote_batch({ steps: [...], stop_on_error: true, annotate_som: true })`：
   - 在 `focus_window` 或会改变界面的 `click` 后，可接 `wait_for_element({ element_name, window_title, timeout_ms: 3000 })`，再接 `click({ element_name })`（批处理引擎会自动在被控端实时定位新控件坐标，无需拆成多次观察往返！）；
   - 支持 `clipboard_write` / `clipboard_read`、`wait_change`、`drag`（支持 `nx/ny/to_nx/to_ny`）；
   - 单步操作若 `wait_and_observe: false`，回包已自带空间与语义变化摘要 `change_summary`（`changed_ratio`、`changed_region`、`added_elements`、`focused_element`），无需每次都附带整张截图。
4. **中文与长文本输入**：短输入用 `remote_type_text({ text, clear_first, press_enter })`（Windows 底层直传 Unicode，终端窗口也不会误切 `Ctrl+V`）；大段文本/代码/命令可用 `remote_clipboard({ action: "write", text })` 配合 `Ctrl+V`。
5. **系统快捷键**：使用 `remote_press_keys({ keys: ["ctrl", "w"] })` 或 `["alt", "tab"]`、`["win"]`（未知键名会明确报错，不再静默丢弃）。
6. **专业版文本诊断快车道**：如用户已开通专业版，查日志、进程、磁盘或环境变量优先调用 `remote_shell_diagnostic({ command })`，一次拿到纯文本输出。
7. **无 MCP 兜底通道**：若当前环境未配置 Remote MCP 但有内置浏览器工具，可直接打开 `http://1.15.173.107:3210/?code=<6位码>&ai=1`（或连接后点击顶部 **AI** 按钮），展开底部 **AI 驾驶舱**完成操控。

> **跨平台能力边界说明**：Windows 被控端支持全量 DXGI+H.264 60fps / Retina-Lock 4:4:4、UIA SoM 控件树、窗口直切、系统剪贴板、物理鼠标急停与 Unicode 直输；macOS / Linux 被控端支持截屏与鼠标/键盘/滚轮/拖拽操控（配合 `A1–J10` 网格或 `nx/ny` 坐标），暂不包含完整 UIA SoM 树、窗口列表与系统剪贴板读写。

## 3. 安全护栏与异常处理
- 若返回 `uac_active: true`（系统 UAC 弹窗）、`sensitive_blocked: true`（微信/支付宝/网银/密码管理器等隐私窗口），或 `VIEW_ONLY_MODE` / `KILL_SWITCH_ACTIVE`：
  - **绝对禁止重试瞎点或试图绕过**；
  - 遇到 UAC 或需真人校验时，调用 `remote_request_human_takeover({ reason })` 呼叫甲方人工处理；
  - 若遇到 `HOST_RECONNECTING`，按提示等待 1 秒后重试即可，不必中断任务；
  - 若触发急停（`KILL_SWITCH_ACTIVE`），立即告知用户任务已安全冻结。

## 4. 收尾
- 任务完成后务必调用 `remote_disconnect()` 释放并发会话；断开后乙方客户端会自动作废旧码并轮换出新 6 位码。
