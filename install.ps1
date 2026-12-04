param(
    [string]$ApiKey = $env:LINKDESK_API_KEY,
    [string]$ServerUrl = "http://1.15.173.107:3210",
    [switch]$SkipMcp,
    [string]$HomeDir = $HOME
)

$ErrorActionPreference = "Stop"
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$SkillSrc = Join-Path $ScriptDir "SKILL.md"
$BridgeSrc = Join-Path $ScriptDir "mcp-stdio-bridge"
if (-not (Test-Path $BridgeSrc)) {
    $AltBridge = Join-Path (Split-Path -Parent $ScriptDir) "mcp-stdio-bridge"
    if (Test-Path $AltBridge) { $BridgeSrc = $AltBridge }
}

if (-not (Test-Path $SkillSrc)) {
    throw "SKILL.md not found next to install.ps1 ($SkillSrc)"
}

# Detect installed AI clients BEFORE creating any skill directories
$HasAntigravity = (Test-Path (Join-Path $HomeDir ".gemini\antigravity")) -or (Test-Path (Join-Path $HomeDir ".gemini"))
$HasClaude      = (Test-Path (Join-Path $HomeDir ".claude")) -or (Test-Path (Join-Path $HomeDir ".claude.json"))
$HasCodex       = Test-Path (Join-Path $HomeDir ".codex")
$HasCursor      = Test-Path (Join-Path $HomeDir ".cursor")
$HasWindsurf    = Test-Path (Join-Path $HomeDir ".codeium\windsurf")

$Targets = @((Join-Path $HomeDir ".agents\skills\linkdesk-remote"))
if ($HasClaude) { $Targets += (Join-Path $HomeDir ".claude\skills\linkdesk-remote") }
if ($HasCodex)  { $Targets += (Join-Path $HomeDir ".codex\skills\linkdesk-remote") }
if ($HasCursor) { $Targets += (Join-Path $HomeDir ".cursor\skills\linkdesk-remote") }

$SkillText = [System.IO.File]::ReadAllText($SkillSrc, [System.Text.Encoding]::UTF8)
foreach ($dir in $Targets) {
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $dir "SKILL.md"), $SkillText, $Utf8NoBom)
    Write-Host "[OK] Installed SKILL.md -> $dir\SKILL.md" -ForegroundColor Green
}

if (Test-Path $BridgeSrc) {
    $BridgeDest = Join-Path $HomeDir ".linkdesk\mcp-stdio-bridge"
    New-Item -ItemType Directory -Force -Path $BridgeDest | Out-Null
    Copy-Item -Force -Recurse (Join-Path $BridgeSrc "*") $BridgeDest
    Write-Host "[OK] Installed stdio bridge -> $BridgeDest" -ForegroundColor Green
}

function Merge-JsonMcpConfig {
    param(
        [string]$FilePath,
        [hashtable]$ServerConfig
    )
    $parent = Split-Path -Parent $FilePath
    if ($parent) {
        New-Item -ItemType Directory -Force -Path $parent | Out-Null
    }
    $nodeCmd = Get-Command node -ErrorAction SilentlyContinue
    if ($nodeCmd) {
        $entryJson = ($ServerConfig | ConvertTo-Json -Depth 10 -Compress)
        $env:LD_MERGE_FILE = $FilePath
        $env:LD_MERGE_ENTRY = $entryJson
        try {
            & $nodeCmd.Source -e '
const fs = require("fs");
const p = process.env.LD_MERGE_FILE;
const entry = JSON.parse(process.env.LD_MERGE_ENTRY);
let obj = {};
if (fs.existsSync(p)) {
  const raw = fs.readFileSync(p, "utf8").trim();
  if (raw) obj = JSON.parse(raw);
}
if (!obj.mcpServers || typeof obj.mcpServers !== "object" || Array.isArray(obj.mcpServers)) {
  obj.mcpServers = {};
}
obj.mcpServers["linkdesk-remote"] = entry;
const tmp = p + ".tmp." + process.pid;
fs.writeFileSync(tmp, JSON.stringify(obj, null, 2) + "\n", "utf8");
fs.renameSync(tmp, p);
'
            if ($LASTEXITCODE -eq 0) { return }
        } finally {
            Remove-Item Env:LD_MERGE_FILE -ErrorAction SilentlyContinue
            Remove-Item Env:LD_MERGE_ENTRY -ErrorAction SilentlyContinue
        }
    }

    $rootObj = [PSCustomObject]@{}
    if (Test-Path $FilePath) {
        $raw = [System.IO.File]::ReadAllText($FilePath, [System.Text.Encoding]::UTF8)
        if (-not [string]::IsNullOrWhiteSpace($raw)) {
            $parsed = $raw | ConvertFrom-Json
            if ($null -ne $parsed) { $rootObj = $parsed }
        }
    }
    $mcpProp = $rootObj.PSObject.Properties["mcpServers"]
    if ($null -eq $mcpProp -or -not ($mcpProp.Value -is [PSCustomObject])) {
        $rootObj | Add-Member -NotePropertyName "mcpServers" -NotePropertyValue ([PSCustomObject]@{}) -Force
    }
    $srvObj = [PSCustomObject]$ServerConfig
    $rootObj.mcpServers | Add-Member -NotePropertyName "linkdesk-remote" -NotePropertyValue $srvObj -Force
    $jsonText = ($rootObj | ConvertTo-Json -Depth 100) + "`n"
    [System.IO.File]::WriteAllText($FilePath, $jsonText, $Utf8NoBom)
}

function Merge-CodexTomlMcpConfig {
    param(
        [string]$FilePath,
        [string]$McpUrl,
        [string]$BearerKey
    )
    $parent = Split-Path -Parent $FilePath
    if ($parent) {
        New-Item -ItemType Directory -Force -Path $parent | Out-Null
    }
    $escUrl = $McpUrl.Replace('\', '\\').Replace('"', '\"')
    $escKey = $BearerKey.Replace('\', '\\').Replace('"', '\"')
    $block = @(
        "# BEGIN linkdesk-remote",
        "[mcp_servers.linkdesk-remote]",
        "url = `"$escUrl`"",
        "http_headers = { Authorization = `"Bearer $escKey`" }",
        "# END linkdesk-remote"
    ) -join "`n"

    $existing = ""
    if (Test-Path $FilePath) {
        $existing = [System.IO.File]::ReadAllText($FilePath, [System.Text.Encoding]::UTF8)
    }

    $nl = "`n"
    $clean = $existing -replace "\r\n", "`n"
    if ($clean -match "(?s)# BEGIN linkdesk-remote.*?# END linkdesk-remote\n?") {
        $clean = [System.Text.RegularExpressions.Regex]::Replace(
            $clean,
            "(?s)# BEGIN linkdesk-remote.*?# END linkdesk-remote\n?",
            ""
        )
    }
    $kept = New-Object System.Collections.Generic.List[string]
    $inTarget = $false
    foreach ($line in ($clean -split "`n")) {
        $trimmed = $line.Trim()
        # Match both [table] and [[array_of_tables]] headers so [[projects]] etc. terminate target cleanly
        if ($trimmed -match '^\[{1,2}\s*([^\]]+?)\s*\]{1,2}\s*(?:#.*)?$') {
            $tbl = $Matches[1].Trim()
            $isArrayHdr = $trimmed.StartsWith('[[')
            $inTarget = (-not $isArrayHdr) -and (
                $tbl -eq 'mcp_servers.linkdesk-remote' -or
                $tbl -eq 'mcp_servers."linkdesk-remote"' -or
                $tbl.StartsWith('mcp_servers.linkdesk-remote.') -or
                $tbl.StartsWith('mcp_servers."linkdesk-remote".')
            )
            if ($inTarget) { continue }
        } elseif ($inTarget) {
            continue
        }
        $kept.Add($line)
    }
    $clean = ($kept -join "`n")

    $clean = $clean.TrimEnd()
    if ([string]::IsNullOrWhiteSpace($clean)) {
        $finalToml = $block + $nl
    } else {
        $finalToml = $clean + $nl + $nl + $block + $nl
    }
    [System.IO.File]::WriteAllText($FilePath, $finalToml, $Utf8NoBom)
}

if (-not $SkipMcp) {
    if ([string]::IsNullOrWhiteSpace($ApiKey) -and -not [Console]::IsInputRedirected) {
        Write-Host ""
        Write-Host "在控制台 $ServerUrl 注册即可免费领取 API Key（形如 ld_live_...）" -ForegroundColor Cyan
        $ApiKey = (Read-Host "请输入 API Key 以自动配置 MCP（直接回车则仅安装 Skill）").Trim()
    }

    if (-not [string]::IsNullOrWhiteSpace($ApiKey)) {
        $CleanUrl = $ServerUrl.TrimEnd('/')
        $McpUrl = "$CleanUrl/mcp"
        $AuthHeaders = @{ Authorization = "Bearer $ApiKey" }
        $Configured = @()

        if ($HasAntigravity) {
            $AgyV2Path = Join-Path $HomeDir ".gemini\config\mcp_config.json"
            Merge-JsonMcpConfig -FilePath $AgyV2Path -ServerConfig @{ url = $McpUrl; headers = $AuthHeaders }
            $AgyPath = Join-Path $HomeDir ".gemini\antigravity\mcp_config.json"
            Merge-JsonMcpConfig -FilePath $AgyPath -ServerConfig @{ serverUrl = $McpUrl; headers = $AuthHeaders }
            $Configured += "Antigravity -> $AgyV2Path (and legacy $AgyPath)"
        }

        if ($HasClaude) {
            $ClaudePath = Join-Path $HomeDir ".claude.json"
            Merge-JsonMcpConfig -FilePath $ClaudePath -ServerConfig @{ type = "http"; url = $McpUrl; headers = $AuthHeaders }
            $Configured += "Claude Code -> $ClaudePath"
        }

        if ($HasCursor) {
            $CursorPath = Join-Path $HomeDir ".cursor\mcp.json"
            Merge-JsonMcpConfig -FilePath $CursorPath -ServerConfig @{ url = $McpUrl; headers = $AuthHeaders }
            $Configured += "Cursor -> $CursorPath"
        }

        if ($HasWindsurf) {
            $WindsurfPath = Join-Path $HomeDir ".codeium\windsurf\mcp_config.json"
            Merge-JsonMcpConfig -FilePath $WindsurfPath -ServerConfig @{ serverUrl = $McpUrl; headers = $AuthHeaders }
            $Configured += "Windsurf -> $WindsurfPath"
        }

        if ($HasCodex) {
            $CodexPath = Join-Path $HomeDir ".codex\config.toml"
            Merge-CodexTomlMcpConfig -FilePath $CodexPath -McpUrl $McpUrl -BearerKey $ApiKey
            $Configured += "Codex -> $CodexPath"
        }

        if ($Configured.Count -eq 0) {
            $DefaultAgyV2Path = Join-Path $HomeDir ".gemini\config\mcp_config.json"
            Merge-JsonMcpConfig -FilePath $DefaultAgyV2Path -ServerConfig @{ url = $McpUrl; headers = $AuthHeaders }
            $DefaultAgyPath = Join-Path $HomeDir ".gemini\antigravity\mcp_config.json"
            Merge-JsonMcpConfig -FilePath $DefaultAgyPath -ServerConfig @{ serverUrl = $McpUrl; headers = $AuthHeaders }
            $Configured += "Antigravity (default) -> $DefaultAgyV2Path"
        }

        Write-Host ""
        foreach ($item in $Configured) {
            Write-Host "[OK] Configured Remote MCP ($item)" -ForegroundColor Green
        }
        Write-Host "[TIP] 请重启/重载你的 AI 客户端使新 MCP 工具立即生效。" -ForegroundColor Yellow
    } else {
        Write-Host ""
        Write-Host "=== 下一步：补充 API Key 自动写入 MCP ===" -ForegroundColor Cyan
        Write-Host "重新运行: .\install.ps1 -ApiKey `"ld_live_你的密钥`""
    }
}

$CleanOut = $ServerUrl.TrimEnd('/')
Write-Host @"

=== 乙方免登录客户端直链 ===
Windows 64位: $CleanOut/download/LinkDesk-Host.exe
macOS Apple:  $CleanOut/download/LinkDesk-Host-mac-arm64
macOS Intel:  $CleanOut/download/LinkDesk-Host-mac-amd64
Linux 64位:   $CleanOut/download/LinkDesk-Host-linux-amd64
"@ -ForegroundColor Cyan
