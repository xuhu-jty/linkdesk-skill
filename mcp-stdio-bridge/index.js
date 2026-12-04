#!/usr/bin/env node
import readline from 'node:readline';

const SERVER_URL = (process.env.LINKDESK_SERVER_URL || 'http://1.15.173.107:3210').replace(/\/+$/, '');
const API_KEY = process.env.LINKDESK_API_KEY || '';
const REQUEST_TIMEOUT_MS = Number(process.env.LINKDESK_MCP_TIMEOUT_MS || 75000);
let mcpSessionId = '';
const READONLY_TOOLS = new Set([
  'remote_sessions',
  'remote_observe',
  'remote_find_elements',
  'remote_windows',
  'remote_observe_region',
]);

function isRetryableRpc(reqObj) {
  if (!reqObj || typeof reqObj !== 'object' || Array.isArray(reqObj)) return false;
  if (reqObj.method === 'initialize' || reqObj.method === 'ping' || reqObj.method === 'tools/list') {
    return true;
  }
  if (reqObj.method === 'tools/call') {
    return READONLY_TOOLS.has(reqObj.params?.name);
  }
  return false;
}

async function postMcp(payload) {
  const headers = {
    'Content-Type': 'application/json',
    Authorization: `Bearer ${API_KEY}`,
  };
  if (mcpSessionId) {
    headers['Mcp-Session-Id'] = mcpSessionId;
  }
  const res = await fetch(`${SERVER_URL}/mcp`, {
    method: 'POST',
    headers,
    body: JSON.stringify(payload),
    signal: AbortSignal.timeout(REQUEST_TIMEOUT_MS),
  });
  const sid = res.headers.get('mcp-session-id');
  if (sid) mcpSessionId = sid;
  return res;
}

function writeRpcError(reqObj, code, message) {
  if (Array.isArray(reqObj)) {
    const errs = reqObj
      .filter((r) => r && typeof r === 'object' && r.id !== undefined && r.id !== null)
      .map((r) => ({ jsonrpc: '2.0', id: r.id, error: { code, message } }));
    if (errs.length > 0) {
      process.stdout.write(JSON.stringify(errs) + '\n');
    }
    return;
  }
  if (reqObj && typeof reqObj === 'object' && reqObj.id !== undefined && reqObj.id !== null) {
    process.stdout.write(JSON.stringify({ jsonrpc: '2.0', id: reqObj.id, error: { code, message } }) + '\n');
  }
}

async function runDoctor() {
  const t0 = performance.now();
  if (!API_KEY) {
    console.error('[FAIL] LINKDESK_API_KEY is not set.');
    process.exitCode = 1;
    return;
  }
  try {
    const hRes = await fetch(`${SERVER_URL}/api/health`, { signal: AbortSignal.timeout(8000) });
    await hRes.body?.cancel?.().catch(() => {});
    if (!hRes.ok) {
      console.error(`[FAIL] Health check HTTP ${hRes.status} at ${SERVER_URL}/api/health`);
      process.exitCode = 1;
      return;
    }
    const initRes = await postMcp({
      jsonrpc: '2.0',
      id: 1,
      method: 'initialize',
      params: { protocolVersion: '2025-03-26', clientInfo: { name: 'linkdesk-doctor', version: '1.0' } },
    });
    if (!initRes.ok) {
      console.error(`[FAIL] MCP initialize HTTP ${initRes.status}: ${await initRes.text()}`);
      process.exitCode = 1;
      return;
    }
    await initRes.body?.cancel?.().catch(() => {});
    const listRes = await postMcp({ jsonrpc: '2.0', id: 2, method: 'tools/list', params: {} });
    if (!listRes.ok) {
      console.error(`[FAIL] MCP tools/list HTTP ${listRes.status}: ${await listRes.text()}`);
      process.exitCode = 1;
      return;
    }
    const listData = await listRes.json();
    const tools = listData?.result?.tools || [];
    const ms = Math.round(performance.now() - t0);
    console.log(`[OK] LinkDesk MCP Doctor passed in ${ms}ms (${tools.length} tools) -> ${SERVER_URL}/mcp`);
    process.exitCode = 0;
  } catch (err) {
    console.error(`[FAIL] MCP Doctor error: ${err.message}`);
    process.exitCode = 1;
  }
}

function startBridge() {
  if (!API_KEY) {
    process.stderr.write(
      '[linkdesk-mcp-bridge] Missing LINKDESK_API_KEY. Get one at http://1.15.173.107:3210 -> AI 接入中心.\n'
    );
  }

  const rl = readline.createInterface({
    input: process.stdin,
    crlfDelay: Infinity,
  });

let queue = Promise.resolve();

async function handleLine(line) {
  const trimmed = line.trim();
  if (!trimmed) return;

  let reqObj;
  try {
    reqObj = JSON.parse(trimmed);
  } catch {
    return;
  }

  const hasId = !Array.isArray(reqObj) && reqObj?.id !== undefined && reqObj?.id !== null;
  let lastErr = null;
  const maxAttempts = isRetryableRpc(reqObj) ? 2 : 1;

  for (let attempt = 1; attempt <= maxAttempts; attempt++) {
    try {
      const res = await postMcp(reqObj);
      if (res.status === 202) {
        return;
      }

      const text = await res.text();
      if (!res.ok) {
        let msg = text;
        try {
          const parsed = JSON.parse(text);
          msg = parsed.error?.message || parsed.message || text;
        } catch {}
        writeRpcError(reqObj, -32001, msg);
        return;
      }

      if (text && (hasId || Array.isArray(reqObj))) {
        process.stdout.write(text.replace(/\r?\n/g, ' ') + '\n');
      }
      return;
    } catch (err) {
      lastErr = err;
      if (attempt < maxAttempts) {
        await new Promise((r) => setTimeout(r, 250));
      }
    }
  }

  if (lastErr) {
    writeRpcError(reqObj, -32000, `Cloud MCP unreachable: ${lastErr.message}`);
  }
}

  rl.on('line', (line) => {
    queue = queue.then(() => handleLine(line)).catch(() => {});
  });
}

if (process.argv.includes('--doctor')) {
  await runDoctor();
} else {
  startBridge();
}
