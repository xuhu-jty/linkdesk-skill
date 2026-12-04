#!/usr/bin/env node
import readline from 'node:readline';

const SERVER_URL = (process.env.LINKDESK_SERVER_URL || 'http://1.15.173.107:3210').replace(/\/+$/, '');
const API_KEY = process.env.LINKDESK_API_KEY || '';
const REQUEST_TIMEOUT_MS = Number(process.env.LINKDESK_MCP_TIMEOUT_MS || 75000);
let mcpSessionId = '';
const inFlightControllers = new Set();

const READONLY_TOOLS = new Set([
  'remote_sessions',
  'remote_observe',
  'remote_find_elements',
  'remote_windows',
  'remote_observe_region',
  'remote_sense',
]);

const NON_BLOCKING_METHODS = new Set([
  'ping',
  'initialize',
  'tools/list',
  'notifications/cancelled',
  'notifications/initialized',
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

function isNonBlockingRpc(reqObj) {
  if (!reqObj || typeof reqObj !== 'object' || Array.isArray(reqObj)) return false;
  return NON_BLOCKING_METHODS.has(reqObj.method);
}

function extractJsonFromSse(sseText) {
  const events = String(sseText || '').split(/\r?\n\r?\n/);
  let lastJson = '';
  for (const ev of events) {
    const dataLines = [];
    for (const line of ev.split(/\r?\n/)) {
      if (line.startsWith('data:')) {
        dataLines.push(line.slice(5).trimStart());
      }
    }
    if (dataLines.length > 0) {
      lastJson = dataLines.join('\n').trim();
    }
  }
  return lastJson;
}

async function postMcp(payload, timeoutMs = REQUEST_TIMEOUT_MS) {
  const headers = {
    'Content-Type': 'application/json',
    Accept: 'application/json, text/event-stream',
    Authorization: `Bearer ${API_KEY}`,
  };
  if (mcpSessionId) {
    headers['Mcp-Session-Id'] = mcpSessionId;
  }
  const ac = new AbortController();
  const timer = setTimeout(() => ac.abort(new Error(`Request timeout after ${timeoutMs}ms`)), timeoutMs);
  timer.unref?.();
  inFlightControllers.add(ac);
  try {
    const res = await fetch(`${SERVER_URL}/mcp`, {
      method: 'POST',
      headers,
      body: JSON.stringify(payload),
      signal: ac.signal,
    });
    const sid = res.headers.get('mcp-session-id');
    if (sid) mcpSessionId = sid;
    return res;
  } finally {
    clearTimeout(timer);
    inFlightControllers.delete(ac);
  }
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
      params: { protocolVersion: '2025-03-26', clientInfo: { name: 'linkdesk-doctor', version: '1.4' } },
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
      '[linkdesk-mcp-bridge] Missing LINKDESK_API_KEY. Generate one in LinkDesk Web Console -> AI 接入中心.\n'
    );
  }

  const rl = readline.createInterface({
    input: process.stdin,
    crlfDelay: Infinity,
  });

  let mutationQueue = Promise.resolve();
  let closing = false;

  const abortAll = () => {
    closing = true;
    for (const ac of inFlightControllers) {
      try { ac.abort(new Error('stdin closed')); } catch {}
    }
    inFlightControllers.clear();
  };

  rl.on('close', abortAll);
  process.on('SIGINT', () => { abortAll(); process.exit(0); });
  process.on('SIGTERM', () => { abortAll(); process.exit(0); });

  async function handleLine(line) {
    const trimmed = line.trim();
    if (!trimmed || closing) return;

    let reqObj;
    try {
      reqObj = JSON.parse(trimmed);
    } catch {
      return;
    }

    const hasId = !Array.isArray(reqObj) && reqObj?.id !== undefined && reqObj?.id !== null;
    const startedAt = Date.now();
    let lastErr = null;
    const retryable = isRetryableRpc(reqObj);
    const maxAttempts = retryable ? 3 : 2;

    for (let attempt = 1; attempt <= maxAttempts; attempt++) {
      if (closing) return;
      const elapsed = Date.now() - startedAt;
      const remaining = Math.max(2000, REQUEST_TIMEOUT_MS - elapsed);
      try {
        const res = await postMcp(reqObj, remaining);
        if (res.status === 202) {
          return;
        }

        const ctype = String(res.headers.get('content-type') || '').toLowerCase();
        const rawText = await res.text();
        const text = ctype.includes('text/event-stream') ? extractJsonFromSse(rawText) : rawText;

        if (!res.ok) {
          const transientHttp = res.status === 429 || res.status === 502 || res.status === 503 || res.status === 504;
          if (transientHttp && retryable && attempt < maxAttempts && remaining > 3000) {
            await new Promise((r) => setTimeout(r, attempt === 1 ? 300 : 700));
            continue;
          }
          let msg = text || rawText;
          let errCode = res.status === 401 ? -32001 : res.status === 400 ? -32602 : -32002;
          try {
            const parsed = JSON.parse(text);
            msg = parsed.error?.message || parsed.message || msg;
            if (typeof parsed.error?.code === 'number') errCode = parsed.error.code;
          } catch {}
          writeRpcError(reqObj, errCode, msg);
          return;
        }

        if (text && (hasId || Array.isArray(reqObj))) {
          process.stdout.write(text.replace(/\r?\n/g, ' ') + '\n');
        }
        return;
      } catch (err) {
        lastErr = err;
        if (closing) return;
        const canRetryNet = retryable && attempt < maxAttempts && (Date.now() - startedAt) < Math.min(15000, REQUEST_TIMEOUT_MS * 0.5);
        if (canRetryNet) {
          await new Promise((r) => setTimeout(r, 250));
          continue;
        }
        break;
      }
    }

    if (lastErr && !closing) {
      writeRpcError(reqObj, -32000, `Cloud MCP unreachable: ${lastErr.message}`);
    }
  }

  rl.on('line', (line) => {
    const trimmed = line.trim();
    if (!trimmed) return;
    let parsed = null;
    try {
      parsed = JSON.parse(trimmed);
    } catch {
      return;
    }
    if (isNonBlockingRpc(parsed)) {
      handleLine(trimmed).catch(() => {});
    } else {
      mutationQueue = mutationQueue.then(() => handleLine(trimmed)).catch(() => {});
    }
  });
}

if (process.argv.includes('--doctor')) {
  await runDoctor();
} else {
  startBridge();
}
