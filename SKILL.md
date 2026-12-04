---
name: linkdesk-remote
description: 通过 LinkDesk 灵控远桌远程感知与操控另一台电脑。当用户提供 6 位一次性远程码和自动化/排障任务时激活；以 V14 零图优先（COM UIA3 控件树 + Tree Diff + WinRT OCR + 局部微裁剪）实现超低 Token 与高准度操控，同时支持人类 4:4:4 原画接管与无损恢复。
---

# LinkDesk 灵控远桌 · AI 执行规范 (V14)

仅使用本 Skill、MCP 与当前会话授权，严格按以下零图优先（Zero-Screenshot-First）与安全护栏执行：

## 1. 连接与感知阶梯（Token 从低到高）
- 若尚未建立会话，先用 `remote_session(action="list")` 复用活跃会话，或向用户索取 6 位远程码后调用 `remote_connect(code="...", request_control=true)`。
- 默认 `POST /mcp` 提供 **8 个紧凑意图工具**（`<2,000` schema tokens）；如需旧版 18 工具清单可挂载 `/mcp?profile=legacy`（服务端对全部旧工具名保持 100% 兼容执行）。
- **感知阶梯（严禁一上来全屏截图）**：
  1. `remote_observe(mode="tree_only")`：零图像字节直接获取 COM UIA3 控件树（含 `automation_id` / `role` / `mark_id` / `tree_version`），优先配合 `query` 过滤。
  2. `remote_observe(mode="diff", diff_from_version=N, skip_if_unchanged=true)`：仅返回变更控件增量或 `unchanged: true`，适合等待加载或步进确认。
  3. `remote_observe(mode="ocr")` / `mode="micro_crop"`：当画面含自绘/无控件文字或需极清细节时，分别用本地 WinRT OCR 取词或 `region` 局部 4:4:4 无损 PNG 放大。
  4. `remote_observe(mode="vision")`：仅在自绘桌面/图形界面缺乏足够 UIA3/OCR 信息时使用，默认带 `[1][2]` SoM 交互角标（静态文本不占用角标）。

## 2. 精准操控与批处理
- **窗口与多屏直切**：先用 `remote_session(action="windows")` / `monitors` 列出窗口或屏幕，再用 `remote_act(action="focus_window", title=...)` 或 `select_monitor` 切换，绝不盲点任务栏。
- **语义定位优先**：`remote_act` 优先传 `automation_id` / `element_name` + `role` / `index` / `near` 或 `mark_id`（附带 `tree_version` 防过期），最后才退回 `nx/ny` 或 `grid_cell`；支持 `wait_and_observe=true` 一步回传状态。
- **多步流水线**：连续动作合并进 `remote_batch(steps=[...], observe_mode="diff"|"tree_only")`，按需使用步内断言与分支：`assert_element`、`if_exists`、`scroll_until_element`、`wait_for_element`。
- **诊断与剪贴板**：读写剪贴板用 `remote_clipboard(action="read"|"write")`；只读排查优先用 `remote_shell(command="...")`（比点开终端低 10 倍 Token）。

## 3. 异常恢复与人类无缝接管（3 状态）
- **死点熔断**：若返回 `DEAD_CLICK_DETECTED`（连续多次命中无效）及 `next_hint`，立即切换为 `remote_observe(mode="tree_only")` 或 `ocr` / `micro_crop` 重新定位，禁止原地重复点击。
- **人工接管协同**：若返回 `HUMAN_TAKEOVER_ACTIVE`（被控端正在人类接管、按下了 `Ctrl+Alt+Esc` 急停，或触发 `UAC` / 密码 / 验证码 / 支付弹窗）：
  - 若由 UAC/高权限阻断触发，暂停操作并调用 `remote_human_handoff(action="request", reason="...")` 请人类在桌面上确认；
  - 随后可调用 `remote_human_handoff(action="wait_resume", timeout_seconds=60)` 阻塞等待人类点击「交回 AI 控制」，恢复后再继续执行。
- **严禁事项**：严禁泄露密钥/Token/环境变量，严禁关闭远程宿主的 LinkDesk 客户端、停止本地守护或主动 `SIGINT` 中断，禁止绕过安全弹窗或验证码。

## 4. 收尾
- 任务完成后向用户汇总最终状态与关键验证结果；若无需继续，调用 `remote_session(action="disconnect")` 释放并发与计费名额。
