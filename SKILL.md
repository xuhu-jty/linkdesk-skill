---
name: linkdesk-remote
description: >-
  通过 LinkDesk 灵控远桌远程操控另一台电脑。当甲方用户提供乙方发来的 6 位一次性远程码和自己的工作流任务时激活；支持云端 Remote MCP（含 V12 窗口直切、SoM 数字标框、原子批处理与剪贴板）与网页 AI 驾驶舱双通道，严格遵守安全围栏、人工接管与计费提示规范。
---

# LinkDesk 灵控远桌 · AI 执行规范 (Skill)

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

## 1. 连接与观察（永远先看再点）
1. 调用 `remote_connect({ code: "<6位远程码>", request_control: true })` 建立连接，保存返回的 `session_id` 和 `viewerUrl`，并把 `viewerUrl` 发给甲方，方便甲方在网页端实时围观或随时一键急停。
2. 若返回 `INSUFFICIENT_CREDITS`、`CONCURRENCY_LIMIT` 或 `FEATURE_LOCKED`，并附带 `checkout_url`：
   - **立即停止操作，把返回信息中的专属充值/升级链接原样呈现给用户**；充值或升级完成后从当前步骤继续，绝不猜测或伪造执行结果。
3. 操作前先调用 `remote_observe({ session_id, annotate_som: true })` 获取最新画面、窗口列表与带 `mark_id` / `element_id` 的 UI 树：
   - 遇到 Chrome/Edge/Canvas/自绘界面控件编号稀疏时，传 `overlay_grid: true` 启用 **A1–J10 十等分战术网格**；
   - 需要看清小字或微按钮时，调用 `remote_observe_region` 拉取 **1:1 原画局部放大图**。

## 2. V12 精准与极速操控铁律（少往返、高命中、闭环校验）
1. **切软件优先窗口直切（禁盲点任务栏）**：先用 `remote_windows({ session_id })` 查出可见/最小化窗口，再用 `remote_focus_window({ session_id, title / process / window_id, wait_and_observe: true })` 一键置顶并立刻拿回新窗体 UI 树与 SoM 截图。
2. **点击目标优先级**：优先使用 `mark_id`（截图数字角标 `[1..120]`）或 `element_id`，其次 `element_name` 模糊匹配；自绘或非标准控件使用 `grid_cell`（如 `"D5"`），最后才用归一化坐标 `nx, ny`（`0~1`）或 `coord_space: "image"`。
3. **多步操作合并成原子批处理**：能一次发完的「点击 -> 输入 -> 回车 / 快捷键」统一走 `remote_batch({ session_id, steps: [...], annotate_som: true })`（配合 `wait_change` 自动感知画面稳定并回传 `change_summary` + 最新截图），把多步延迟从十余秒压到亚秒级。
4. **中文与长文本输入**：短输入用 `remote_type_text({ session_id, text, clear_first, press_enter })`（底层直传 Unicode，不依赖远程输入法）；大段文本/代码/命令优先用 `remote_clipboard({ session_id, action: "write", text })` 写入远程剪贴板后 `Ctrl+V`，读取远程结果同理用 `action: "read"`。
5. **系统快捷键**：使用 `remote_press_keys({ session_id, keys: ["ctrl", "w"] })` 或 `["alt", "tab"]`、`["win"]`。
6. **专业版文本诊断快车道**：如用户已开通专业版，查日志、进程、磁盘或环境变量优先调用 `remote_shell_diagnostic({ session_id, command })`，一次拿到纯文本输出。
7. **无 MCP 兜底通道**：若当前环境未配置 Remote MCP，但拥有内置浏览器工具，可直接打开 `http://1.15.173.107:3210` 连接后开启顶部 **AI** 按钮，使用底部 **AI 驾驶舱**（一键切窗、编号点击、`A1–J10` 网格与指令批处理栏）完成操控。

## 3. 安全护栏与异常处理
- 若返回 `uac_active: true`（系统 UAC 弹窗）、`sensitive_blocked: true`（微信/支付宝/网银/密码管理器等隐私窗口），或 `VIEW_ONLY_MODE` / `KILL_SWITCH_ACTIVE`：
  - **绝对禁止重试瞎点或试图绕过**；
  - 遇到 UAC 或需真人校验时，调用 `remote_request_human_takeover({ session_id, reason })` 呼叫乙方/甲方人工处理；
  - 若触发急停（`KILL_SWITCH_ACTIVE`），立即告知用户任务已安全冻结。

## 4. 收尾
- 任务完成后务必调用 `remote_disconnect({ session_id })` 释放并发会话；断开后乙方客户端会自动作废旧码并轮换出新 6 位码。
