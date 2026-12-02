#!/usr/bin/env node
import readline from 'node:readline';

const SERVER_URL = (process.env.LINKDESK_SERVER_URL || 'http://1.15.173.107:3210').replace(/\/+$/, '');
const API_KEY = process.env.LINKDESK_API_KEY || '';

if (!API_KEY) {
  process.stderr.write(
    '[linkdesk-mcp-bridge] Missing LINKDESK_API_KEY. Get one at http://1.15.173.107:3210 -> AI 接入中心.\n'
  );
}

const rl = readline.createInterface({
  input: process.stdin,
  crlfDelay: Infinity,
});

rl.on('line', async (line) => {
  const trimmed = line.trim();
  if (!trimmed) return;

  let reqObj;
  try {
    reqObj = JSON.parse(trimmed);
  } catch {
    return;
  }

  try {
    const res = await fetch(`${SERVER_URL}/mcp`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${API_KEY}`,
      },
      body: JSON.stringify(reqObj),
    });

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
      if (reqObj.id !== undefined) {
        process.stdout.write(
          JSON.stringify({
            jsonrpc: '2.0',
            id: reqObj.id,
            error: { code: -32001, message: msg },
          }) + '\n'
        );
      }
      return;
    }

    if (text) {
      process.stdout.write(text.replace(/\r?\n/g, ' ') + '\n');
    }
  } catch (err) {
    if (reqObj.id !== undefined) {
      process.stdout.write(
        JSON.stringify({
          jsonrpc: '2.0',
          id: reqObj.id,
          error: { code: -32000, message: `Cloud MCP unreachable: ${err.message}` },
        }) + '\n'
      );
    }
  }
});
