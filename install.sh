#!/usr/bin/env bash
set -euo pipefail

API_KEY="${LINKDESK_API_KEY:-}"
SERVER_URL="http://1.15.173.107:3210"
SKIP_MCP=0
HOME_DIR="$HOME"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --api-key)
      API_KEY="${2:-}"
      shift 2
      ;;
    --server-url)
      SERVER_URL="${2:-}"
      shift 2
      ;;
    --skip-mcp)
      SKIP_MCP=1
      shift
      ;;
    --home-dir)
      HOME_DIR="${2:-}"
      shift 2
      ;;
    -h|--help)
      cat <<'EOF'
Usage: ./install.sh [--api-key ld_live_...] [--server-url http://1.15.173.107:3210] [--skip-mcp]
EOF
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      exit 1
      ;;
  esac
done

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SKILL_SRC="$SCRIPT_DIR/SKILL.md"
BRIDGE_SRC="$SCRIPT_DIR/mcp-stdio-bridge"
if [[ ! -d "$BRIDGE_SRC" && -d "$SCRIPT_DIR/../mcp-stdio-bridge" ]]; then
  BRIDGE_SRC="$SCRIPT_DIR/../mcp-stdio-bridge"
fi

if [[ ! -f "$SKILL_SRC" ]]; then
  echo "ERROR: SKILL.md not found at $SKILL_SRC" >&2
  exit 1
fi

# Detect installed AI clients BEFORE creating any directories
HAS_ANTIGRAVITY=0
HAS_CLAUDE=0
HAS_CODEX=0
HAS_CURSOR=0
HAS_WINDSURF=0

[[ -d "$HOME_DIR/.gemini/antigravity" || -d "$HOME_DIR/.gemini" ]] && HAS_ANTIGRAVITY=1
[[ -d "$HOME_DIR/.claude" || -f "$HOME_DIR/.claude.json" ]] && HAS_CLAUDE=1
[[ -d "$HOME_DIR/.codex" ]] && HAS_CODEX=1
[[ -d "$HOME_DIR/.cursor" ]] && HAS_CURSOR=1
[[ -d "$HOME_DIR/.codeium/windsurf" ]] && HAS_WINDSURF=1

SKILL_DIRS=("$HOME_DIR/.agents/skills/linkdesk-remote")
[[ "$HAS_CLAUDE" -eq 1 ]] && SKILL_DIRS+=("$HOME_DIR/.claude/skills/linkdesk-remote")
[[ "$HAS_CODEX" -eq 1 ]] && SKILL_DIRS+=("$HOME_DIR/.codex/skills/linkdesk-remote")
[[ "$HAS_CURSOR" -eq 1 ]] && SKILL_DIRS+=("$HOME_DIR/.cursor/skills/linkdesk-remote")

for dir in "${SKILL_DIRS[@]}"; do
  mkdir -p "$dir"
  cp "$SKILL_SRC" "$dir/SKILL.md"
  echo "[OK] Installed SKILL.md -> $dir/SKILL.md"
done

if [[ -d "$BRIDGE_SRC" ]]; then
  BRIDGE_DEST="$HOME_DIR/.linkdesk/mcp-stdio-bridge"
  mkdir -p "$BRIDGE_DEST"
  cp -R "$BRIDGE_SRC/." "$BRIDGE_DEST/"
  chmod +x "$BRIDGE_DEST/index.js" 2>/dev/null || true
  echo "[OK] Installed stdio bridge -> $BRIDGE_DEST"
fi

if [[ "$SKIP_MCP" -eq 0 ]]; then
  if [[ -z "$API_KEY" && -t 0 ]]; then
    echo ""
    echo "在控制台 $SERVER_URL 注册即可免费领取 API Key（形如 ld_live_...）"
    printf "请输入 API Key 以自动配置 MCP（直接回车则仅安装 Skill）: "
    read -r API_KEY || true
  fi

  if [[ -n "$API_KEY" ]]; then
    if command -v node >/dev/null 2>&1; then
      LINKDESK_INSTALL_HOME="$HOME_DIR" \
      LINKDESK_INSTALL_URL="${SERVER_URL%/}/mcp" \
      LINKDESK_INSTALL_KEY="$API_KEY" \
      LINKDESK_HAS_ANTIGRAVITY="$HAS_ANTIGRAVITY" \
      LINKDESK_HAS_CLAUDE="$HAS_CLAUDE" \
      LINKDESK_HAS_CODEX="$HAS_CODEX" \
      LINKDESK_HAS_CURSOR="$HAS_CURSOR" \
      LINKDESK_HAS_WINDSURF="$HAS_WINDSURF" \
      node -e '
const fs = require("fs");
const path = require("path");
const home = process.env.LINKDESK_INSTALL_HOME;
const mcpUrl = process.env.LINKDESK_INSTALL_URL;
const apiKey = process.env.LINKDESK_INSTALL_KEY;
const headers = { Authorization: `Bearer ${apiKey}` };

function mergeJson(filePath, entry) {
  fs.mkdirSync(path.dirname(filePath), { recursive: true });
  let obj = {};
  if (fs.existsSync(filePath)) {
    const raw = fs.readFileSync(filePath, "utf8").trim();
    if (raw) obj = JSON.parse(raw);
  }
  if (!obj.mcpServers || typeof obj.mcpServers !== "object" || Array.isArray(obj.mcpServers)) {
    obj.mcpServers = {};
  }
  obj.mcpServers["linkdesk-remote"] = entry;
  const tmp = filePath + ".tmp." + process.pid;
  fs.writeFileSync(tmp, JSON.stringify(obj, null, 2) + "\n", "utf8");
  fs.renameSync(tmp, filePath);
}

function stripLegacyLinkdeskToml(raw) {
  const lines = raw.split("\n");
  const out = [];
  let inTarget = false;
  for (const line of lines) {
    const trimmed = line.trim();
    const hdr = /^(\[{1,2})\s*([^\]]+?)\s*\]{1,2}\s*(?:#.*)?$/.exec(trimmed);
    if (hdr) {
      const isArrayHdr = hdr[1] === "[[";
      const table = hdr[2].trim();
      inTarget = !isArrayHdr && (
        table === "mcp_servers.linkdesk-remote" ||
        table === "mcp_servers.\"linkdesk-remote\"" ||
        table.startsWith("mcp_servers.linkdesk-remote.") ||
        table.startsWith("mcp_servers.\"linkdesk-remote\".")
      );
      if (inTarget) continue;
    } else if (inTarget) {
      continue;
    }
    out.push(line);
  }
  return out.join("\n");
}

function mergeToml(filePath) {
  fs.mkdirSync(path.dirname(filePath), { recursive: true });
  const esc = (s) => s.replace(/\\/g, "\\\\").replace(/"/g, "\\\"");
  const block = [
    "# BEGIN linkdesk-remote",
    "[mcp_servers.linkdesk-remote]",
    `url = "${esc(mcpUrl)}"`,
    `http_headers = { Authorization = "Bearer ${esc(apiKey)}" }`,
    "# END linkdesk-remote"
  ].join("\n");
  let raw = fs.existsSync(filePath) ? fs.readFileSync(filePath, "utf8").replace(/\r\n/g, "\n") : "";
  if (/# BEGIN linkdesk-remote[\s\S]*?# END linkdesk-remote\n?/.test(raw)) {
    raw = raw.replace(/# BEGIN linkdesk-remote[\s\S]*?# END linkdesk-remote\n?/g, "");
  }
  raw = stripLegacyLinkdeskToml(raw).trimEnd();
  const out = raw ? `${raw}\n\n${block}\n` : `${block}\n`;
  fs.writeFileSync(filePath, out, "utf8");
}

const configured = [];
if (process.env.LINKDESK_HAS_ANTIGRAVITY === "1") {
  const p2 = path.join(home, ".gemini/config/mcp_config.json");
  mergeJson(p2, { url: mcpUrl, headers });
  const p = path.join(home, ".gemini/antigravity/mcp_config.json");
  mergeJson(p, { serverUrl: mcpUrl, headers });
  configured.push(`Antigravity -> ${p2}`);
}
if (process.env.LINKDESK_HAS_CLAUDE === "1") {
  const p = path.join(home, ".claude.json");
  mergeJson(p, { type: "http", url: mcpUrl, headers });
  configured.push(`Claude Code -> ${p}`);
}
if (process.env.LINKDESK_HAS_CURSOR === "1") {
  const p = path.join(home, ".cursor/mcp.json");
  mergeJson(p, { url: mcpUrl, headers });
  configured.push(`Cursor -> ${p}`);
}
if (process.env.LINKDESK_HAS_WINDSURF === "1") {
  const p = path.join(home, ".codeium/windsurf/mcp_config.json");
  mergeJson(p, { serverUrl: mcpUrl, headers });
  configured.push(`Windsurf -> ${p}`);
}
if (process.env.LINKDESK_HAS_CODEX === "1") {
  const p = path.join(home, ".codex/config.toml");
  mergeToml(p);
  configured.push(`Codex -> ${p}`);
}
if (configured.length === 0) {
  const p2 = path.join(home, ".gemini/config/mcp_config.json");
  mergeJson(p2, { url: mcpUrl, headers });
  const p = path.join(home, ".gemini/antigravity/mcp_config.json");
  mergeJson(p, { serverUrl: mcpUrl, headers });
  configured.push(`Antigravity (default) -> ${p2}`);
}
console.log("");
for (const c of configured) console.log(`[OK] Configured Remote MCP (${c})`);
console.log("[TIP] 请重启/重载你的 AI 客户端使新 MCP 工具立即生效。");
'
    elif command -v python3 >/dev/null 2>&1 || command -v python >/dev/null 2>&1; then
      PY_BIN="$(command -v python3 || command -v python)"
      LINKDESK_INSTALL_HOME="$HOME_DIR" \
      LINKDESK_INSTALL_URL="${SERVER_URL%/}/mcp" \
      LINKDESK_INSTALL_KEY="$API_KEY" \
      LINKDESK_HAS_ANTIGRAVITY="$HAS_ANTIGRAVITY" \
      LINKDESK_HAS_CLAUDE="$HAS_CLAUDE" \
      LINKDESK_HAS_CODEX="$HAS_CODEX" \
      LINKDESK_HAS_CURSOR="$HAS_CURSOR" \
      LINKDESK_HAS_WINDSURF="$HAS_WINDSURF" \
      "$PY_BIN" - <<'PY'
import json, os, re
from pathlib import Path

home = Path(os.environ["LINKDESK_INSTALL_HOME"])
mcp_url = os.environ["LINKDESK_INSTALL_URL"]
api_key = os.environ["LINKDESK_INSTALL_KEY"]
headers = {"Authorization": f"Bearer {api_key}"}

def merge_json(path: Path, entry: dict):
    path.parent.mkdir(parents=True, exist_ok=True)
    obj = {}
    if path.exists():
        raw = path.read_text(encoding="utf-8").strip()
        if raw:
            obj = json.loads(raw)
    if not isinstance(obj.get("mcpServers"), dict):
        obj["mcpServers"] = {}
    obj["mcpServers"]["linkdesk-remote"] = entry
    tmp = path.with_suffix(path.suffix + f".tmp.{os.getpid()}")
    tmp.write_text(json.dumps(obj, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    tmp.replace(path)

def strip_legacy_linkdesk_toml(raw: str) -> str:
    kept = []
    in_target = False
    for line in raw.split("\n"):
        trimmed = line.strip()
        m = re.match(r'^(\[{1,2})\s*([^\]]+?)\s*\]{1,2}\s*(?:#.*)?$', trimmed)
        if m:
            is_array_hdr = m.group(1) == "[["
            tbl = m.group(2).strip()
            in_target = (not is_array_hdr) and (
                tbl == 'mcp_servers.linkdesk-remote'
                or tbl == 'mcp_servers."linkdesk-remote"'
                or tbl.startswith('mcp_servers.linkdesk-remote.')
                or tbl.startswith('mcp_servers."linkdesk-remote".')
            )
            if in_target:
                continue
        elif in_target:
            continue
        kept.append(line)
    return "\n".join(kept)

def merge_toml(path: Path):
    path.parent.mkdir(parents=True, exist_ok=True)
    esc = lambda s: s.replace("\\", "\\\\").replace('"', '\\"')
    block = "\n".join([
        "# BEGIN linkdesk-remote",
        "[mcp_servers.linkdesk-remote]",
        f'url = "{esc(mcp_url)}"',
        f'http_headers = {{ Authorization = "Bearer {esc(api_key)}" }}',
        "# END linkdesk-remote",
    ])
    raw = path.read_text(encoding="utf-8").replace("\r\n", "\n") if path.exists() else ""
    if re.search(r"# BEGIN linkdesk-remote[\s\S]*?# END linkdesk-remote\n?", raw):
        raw = re.sub(r"# BEGIN linkdesk-remote[\s\S]*?# END linkdesk-remote\n?", "", raw)
    raw = strip_legacy_linkdesk_toml(raw).rstrip()
    out = f"{raw}\n\n{block}\n" if raw else f"{block}\n"
    path.write_text(out, encoding="utf-8")

configured = []
if os.environ.get("LINKDESK_HAS_ANTIGRAVITY") == "1":
    p2 = home / ".gemini/config/mcp_config.json"
    merge_json(p2, {"url": mcp_url, "headers": headers})
    p = home / ".gemini/antigravity/mcp_config.json"
    merge_json(p, {"serverUrl": mcp_url, "headers": headers})
    configured.append(f"Antigravity -> {p2}")
if os.environ.get("LINKDESK_HAS_CLAUDE") == "1":
    p = home / ".claude.json"
    merge_json(p, {"type": "http", "url": mcp_url, "headers": headers})
    configured.append(f"Claude Code -> {p}")
if os.environ.get("LINKDESK_HAS_CURSOR") == "1":
    p = home / ".cursor/mcp.json"
    merge_json(p, {"url": mcp_url, "headers": headers})
    configured.append(f"Cursor -> {p}")
if os.environ.get("LINKDESK_HAS_WINDSURF") == "1":
    p = home / ".codeium/windsurf/mcp_config.json"
    merge_json(p, {"serverUrl": mcp_url, "headers": headers})
    configured.append(f"Windsurf -> {p}")
if os.environ.get("LINKDESK_HAS_CODEX") == "1":
    p = home / ".codex/config.toml"
    merge_toml(p)
    configured.append(f"Codex -> {p}")
if not configured:
    p2 = home / ".gemini/config/mcp_config.json"
    merge_json(p2, {"url": mcp_url, "headers": headers})
    p = home / ".gemini/antigravity/mcp_config.json"
    merge_json(p, {"serverUrl": mcp_url, "headers": headers})
    configured.append(f"Antigravity (default) -> {p2}")
print("")
for c in configured:
    print(f"[OK] Configured Remote MCP ({c})")
print("[TIP] 请重启/重载你的 AI 客户端使新 MCP 工具立即生效。")
PY
    else
      echo "[WARN] 未检测到 node 或 python3，请手动添加 Remote MCP: ${SERVER_URL%/}/mcp" >&2
    fi
  else
    echo ""
    echo "=== 下一步：补充 API Key 自动写入 MCP ==="
    echo "重新运行: ./install.sh --api-key \"ld_live_你的密钥\""
  fi
fi

CLEAN_URL="${SERVER_URL%/}"
echo ""
echo "=== 乙方免登录客户端直链 ==="
echo "Windows 64位: $CLEAN_URL/download/LinkDesk-Host.exe"
echo "macOS Apple:  $CLEAN_URL/download/LinkDesk-Host-mac-arm64"
echo "macOS Intel:  $CLEAN_URL/download/LinkDesk-Host-mac-amd64"
echo "Linux 64位:   $CLEAN_URL/download/LinkDesk-Host-linux-amd64"
