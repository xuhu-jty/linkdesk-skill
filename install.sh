#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SKILL_SRC="$SCRIPT_DIR/SKILL.md"

for dir in "$HOME/.agents/skills/linkdesk-remote" "$HOME/.claude/skills/linkdesk-remote" "$HOME/.codex/skills/linkdesk-remote"; do
  mkdir -p "$dir"
  cp "$SKILL_SRC" "$dir/SKILL.md"
  echo "[OK] Installed SKILL.md -> $dir/SKILL.md"
done

echo ""
echo "=== 下一步：在 AI 客户端添加 Remote MCP ==="
echo "URL: http://1.15.173.107:3210/mcp"
echo "Header: Authorization: Bearer <在 http://1.15.173.107:3210 领取的 API Key>"
echo "乙方客户端下载地址: http://1.15.173.107:3210/download/LinkDesk-Host.exe"
