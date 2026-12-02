$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$SkillSrc = Join-Path $ScriptDir "SKILL.md"

$Targets = @(
    (Join-Path $HOME ".agents\skills\linkdesk-remote"),
    (Join-Path $HOME ".claude\skills\linkdesk-remote"),
    (Join-Path $HOME ".codex\skills\linkdesk-remote")
)

foreach ($dir in $Targets) {
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    Copy-Item -Force $SkillSrc (Join-Path $dir "SKILL.md")
    Write-Host "[OK] Installed SKILL.md -> $dir\SKILL.md" -ForegroundColor Green
}

Write-Host @"

=== 下一步：在 AI 客户端添加 Remote MCP ===
URL: http://1.15.173.107:3210/mcp
Header: Authorization: Bearer <在 http://1.15.173.107:3210 领取的 API Key>
乙方客户端下载地址: http://1.15.173.107:3210/download/LinkDesk-Host.exe
"@ -ForegroundColor Cyan
