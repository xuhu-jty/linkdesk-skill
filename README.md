# LinkDesk 灵控远桌 · AI 远程操控接入套件

只需把本仓库的 GitHub 链接发给 **Antigravity / Claude Code / Codex / Cursor**，说一句「帮我安装这个远控技能并配置 MCP」，或者直接运行自带的一键安装脚本，就能同时装好 **V12 技能规范（Skill）+ 云端 Remote MCP**；乙方运行零依赖客户端发出 6 位远程码后，你直接把码丢给 AI 即可开始工作。

---

## 一键脚本安装（Skill + MCP 一步到位）

先打开 **http://1.15.173.107:3210** 注册领取 **100 次公测体验积分** 与 `ld_live_...` API Key，然后在仓库目录执行：

- **Windows PowerShell**：
  ```powershell
  .\install.ps1 -ApiKey "ld_live_你的APIKey"
  ```
- **macOS / Linux / Git Bash**：
  ```bash
  chmod +x install.sh && ./install.sh --api-key "ld_live_你的APIKey"
  ```

> 脚本会自动同时完成两件事：
> 1. 安装最新 V12 版 `SKILL.md` 到 `~/.agents/skills/`、`~/.claude/skills/`、`~/.codex/skills/`（以及备份本地 `mcp-stdio-bridge` 到 `~/.linkdesk/mcp-stdio-bridge`）；
> 2. 自动识别你本机已安装的 **Antigravity / Claude Code / Cursor / Codex**，无损合并写入 `linkdesk-remote` 云端 MCP（不覆盖你原有的其它 MCP 配置）。不传 `-ApiKey` 直接运行则会交互式询问，直接回车也可仅装 Skill。

---

## 给 AI 助手的自动安装指令（Antigravity / Claude Code / Codex / Cursor）

当你（AI 助手）被用户要求安装本仓库时，请按下面步骤自动完成，不要让不懂代码的用户手动改配置：

1. **同时安装 `SKILL.md` 与 Remote MCP**：
   - 若用户已提供 `ld_live_...` API Key，可直接运行本仓库 `install.ps1 -ApiKey "<key>"`（Windows）或 `install.sh --api-key "<key>"`（macOS/Linux）；
   - 或直接复制 `SKILL.md` 到对应技能目录，并按客户端对应格式写入云端 Remote MCP（`http://1.15.173.107:3210/mcp`）：
     - **Antigravity** (`~/.gemini/antigravity/mcp_config.json`)：
       ```json
       {
         "mcpServers": {
           "linkdesk-remote": {
             "serverUrl": "http://1.15.173.107:3210/mcp",
             "headers": { "Authorization": "Bearer <替换为用户的 ld_live_ API Key>" }
           }
         }
       }
       ```
     - **Claude Code** (`~/.claude.json`)：
       ```json
       {
         "mcpServers": {
           "linkdesk-remote": {
             "type": "http",
             "url": "http://1.15.173.107:3210/mcp",
             "headers": { "Authorization": "Bearer <替换为用户的 ld_live_ API Key>" }
           }
         }
       }
       ```
     - **Codex** (`~/.codex/config.toml`)：
       ```toml
       [mcp_servers.linkdesk-remote]
       url = "http://1.15.173.107:3210/mcp"
       http_headers = { Authorization = "Bearer <替换为用户的 ld_live_ API Key>" }
       ```
     - **仅支持本地 `stdio` 的旧客户端**：改用本仓库自带的 `mcp-stdio-bridge/index.js`（环境变量 `LINKDESK_SERVER_URL=http://1.15.173.107:3210`、`LINKDESK_API_KEY`）。
2. **向用户索取或引导领取 `API Key`**：
   - 告诉用户打开 **http://1.15.173.107:3210** ，注册即领 **100 次公测积分**，在「AI 接入中心」复制 `ld_live_...` API Key 贴给你自动写入上方配置。
3. **把乙方客户端下载直链发给用户（全平台零依赖，无需安装 .NET / Python）**：
   - **Windows 64 位（无黑框独立小窗）**：`http://1.15.173.107:3210/download/LinkDesk-Host.exe`
   - **macOS（Apple M1/M2/M3/M4 芯片）**：`http://1.15.173.107:3210/download/LinkDesk-Host-mac-arm64`（终端执行 `chmod +x LinkDesk-Host-mac-arm64 && ./LinkDesk-Host-mac-arm64`）
   - **macOS（Intel 芯片）**：`http://1.15.173.107:3210/download/LinkDesk-Host-mac-amd64`
   - **Linux 64 位**：`http://1.15.173.107:3210/download/LinkDesk-Host-linux-amd64`（需桌面环境 `scrot` + `xdotool`）
   - 告诉用户：「让乙方打开客户端，把显示的 **6 位一次性远程码** 发给你，你再把 6 位码和要办的事发给我即可。」

---

## 甲方 / 乙方 3 步使用说明（人类版）

1. **甲方装好 Skill + MCP**：把本仓库链接丢给你的 AI 助手，或在本地跑一遍 `install.ps1` / `install.sh` 填入 API Key。
2. **乙方双击出码（Windows / Mac / Linux 零依赖）**：把上面对应直链发给乙方，打开即出 6 位一次性远程码（断开即作废自动换码）。
3. **发码给 AI 开干**：把 6 位码和你的任务发给 AI；操作期间你可以随时打开网页实时围观，乙方移动真实鼠标或点「一键急停」毫秒冻结 AI。
