---
name: linkdesk-remote
description: >-
  通过 LinkDesk 灵控远桌远程操控另一台电脑。当甲方用户提供乙方发来的 6 位一次性远程码和自己的工作流任务时激活；支持云端 Remote MCP 与网页活元素双通道，严格遵守安全围栏、人工接管与计费提示规范。
---

# LinkDesk 灵控远桌 · AI 执行规范 (Skill)

- **云端控制台与实时围观地址**：`http://1.15.173.107:3210`
- **云端 Remote MCP 地址**：`http://1.15.173.107:3210/mcp`
- **乙方免登录零依赖客户端下载（全平台）**：
  - Windows 64位：`http://1.15.173.107:3210/download/LinkDesk-Host.exe`
  - macOS (Apple 芯片)：`http://1.15.173.107:3210/download/LinkDesk-Host-mac-arm64`
  - macOS (Intel 芯片)：`http://1.15.173.107:3210/download/LinkDesk-Host-mac-amd64`
  - Linux 64位：`http://1.15.173.107:3210/download/LinkDesk-Host-linux-amd64`

## 0. 当甲方说“我要远程帮别人电脑干活，但还没发远程码”
直接按对方电脑系统把上面对应下载直链发给甲方，让甲方转给乙方运行，并向甲方索要软件显示的 **6 位一次性远程码** 与要执行的工作流。

## 1. 连接与观察（永远先看再点）
1. 调用 `remote_connect({ code: "<6位远程码>", request_control: true })` 建立连接，保存返回的 `session_id` 和 `viewerUrl`，并把 `viewerUrl` 告诉甲方方便其随时网页围观与急停。
2. 如果返回 `INSUFFICIENT_CREDITS`、`CONCURRENCY_LIMIT` 或 `FEATURE_LOCKED`，并附带 `checkout_url`：
   - **立即停下来，把返回提示里的专属充值/升级链接原样呈现给用户**，告诉用户充值或升级完回复你一声，即可从当前步骤继续执行，绝不猜测或伪造结果。
3. 每次操作前先调用 `remote_observe({ session_id })` 获取最新画面和 `ui_tree`。

## 2. 精准操控铁律（省钱、防错、不盲点）
1. **优先按 `element_id` 点击**：从 `ui_tree` 找到目标控件（按钮、输入框、菜单项）的 `element_id`，调用 `remote_click_element({ session_id, element_id })`；只有 `ui_tree` 未覆盖的自绘区域才回退像素坐标 `x, y`。
2. **输入中文/长文本**：使用 `remote_type_text({ session_id, text, clear_first, press_enter })`，底层直传 Unicode，不依赖乙方电脑输入法状态。
3. **系统快捷键**：使用 `remote_press_keys({ session_id, keys: ["ctrl", "w"] })` 或 `["alt", "tab"]`、`["win"]`。
4. **专业版诊断快车道**：如用户已开通专业版且需要查环境变量/磁盘/进程，优先用 `remote_shell_diagnostic` 一次拿回文本输出，省去多次截图。

## 3. 安全护栏与异常处理
- 若 `remote_observe` 返回 `uac_active: true`（系统 UAC 弹窗）或 `sensitive_blocked: true`（命中微信/支付宝/网银/密码管理器），或返回 `VIEW_ONLY_MODE` / `KILL_SWITCH_ACTIVE`：
  - **绝对不要强行重试瞎点**。
  - 若遇到 UAC 或人工验证，调用 `remote_request_human_takeover({ session_id, reason })` 呼叫甲方网页台人工接管；
  - 若乙方触发了急停（`KILL_SWITCH_ACTIVE`），立即向用户汇报任务已安全暂停，不要尝试绕过。

## 4. 收尾
- 任务完成后调用 `remote_disconnect({ session_id })` 释放并发占用并生成审计摘要。
