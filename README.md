# LinkDesk 灵控远桌 · AI 远程操控接入套件

只需把本仓库的 GitHub 链接发给 **Codex / Claude Code / Antigravity / Cursor**，说一句「帮我安装这个远控技能」，AI 就能自动装好技能并给出乙方客户端下载链接；乙方发来 6 位远程码后，你直接把码丢给 AI 即可按你的工作流远程解决问题。

---

## 给 AI 助手的自动安装指令（Codex / Claude / Antigravity 请直接按此执行）

当你（AI 助手）被用户要求安装本仓库时，请按下面步骤自动帮用户完成，不要让不懂代码的用户手动改配置文件：

1. **安装本仓库的 `SKILL.md`**：
   - 将本仓库的 `SKILL.md` 复制/安装到用户对应 AI 客户端的技能目录（例如 `~/.agents/skills/linkdesk-remote/SKILL.md` 或 `~/.claude/skills/linkdesk-remote/SKILL.md`，或直接运行本仓库的 `install.ps1` / `install.sh`）。
2. **配置云端 Remote MCP（优先直连云端，零本地维护）**：
   - 优先将下方 Remote MCP 配置写入用户的 MCP 配置文件（若客户端仅支持本地 `stdio` MCP，则改用本仓库 `mcp-stdio-bridge/index.js`）：
   ```json
   {
     "mcpServers": {
       "linkdesk-remote": {
         "type": "http",
         "url": "http://1.15.173.107:3210/mcp",
         "headers": {
           "Authorization": "Bearer <替换为用户的 ld_live_ API Key>"
         }
       }
     }
   }
   ```
3. **向用户索取或引导领取 `API Key`**：
   - 告诉用户打开控制台 **http://1.15.173.107:3210** ，注册即可免费领取 **100 次公测体验积分**，并在页面顶部或「AI 接入中心」复制自己的 `ld_live_...` API Key 贴给你填入上方配置。
4. **把乙方客户端下载直链发给用户（全平台零依赖，无需安装 .NET / Python）**：
   - 安装完成后，把下面的直链直接输出给用户，让用户按对方电脑系统发给需要被远程协助的人（乙方）：
   - **Windows 64位（双击直接运行）**：`http://1.15.173.107:3210/download/LinkDesk-Host.exe`
   - **macOS（Apple M1/M2/M3/M4 芯片）**：`http://1.15.173.107:3210/download/LinkDesk-Host-mac-arm64`（下载后终端执行 `chmod +x LinkDesk-Host-mac-arm64 && ./LinkDesk-Host-mac-arm64`）
   - **macOS（Intel 芯片）**：`http://1.15.173.107:3210/download/LinkDesk-Host-mac-amd64`
   - **Linux 64位**：`http://1.15.173.107:3210/download/LinkDesk-Host-linux-amd64`（需桌面环境 `scrot` + `xdotool`）
   - 告诉用户：「让乙方运行对应客户端，把界面上的 **6 位远程码** 发给你，你再把 6 位码和要干的任务发给我，我就能直接连上去帮你解决。」

---

## 甲方 / 乙方 3 步使用说明（人类版）

1. **甲方装好 AI 技能**：把本仓库 GitHub 网址发给你的 Codex / Claude / Antigravity，并在 `http://1.15.173.107:3210` 注册领免费积分与 API Key。
2. **乙方运行出码（Windows / Mac / Linux 零依赖）**：按对方系统把对应直链发给乙方，打开即出 6 位一次性远程码。
3. **发码给 AI 开干**：把 6 位码和你的工作流要求发给 AI；操作期间你随时可以打开网页端实时围观，乙方动一下真实鼠标或点「一键急停」就能毫秒级冻结 AI。
