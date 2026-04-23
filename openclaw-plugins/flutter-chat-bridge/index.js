import { randomBytes, randomUUID } from "node:crypto";
import os from "node:os";
import path from "node:path";
import QRCode from "qrcode";
import { definePluginEntry } from "openclaw/plugin-sdk/plugin-entry";

const PLUGIN_ID = "openclaw-flutter-chat-bridge";
const DEFAULT_ROUTE_PREFIX = "/plugins/flutter-chat";
const DEFAULT_AGENT_ID = "main";
const DEFAULT_TIMEOUT_MS = 90000;
const DEFAULT_PAIRING_TTL_SEC = 300;
const MAX_BODY_BYTES = 128 * 1024;

function normalizeConfig(api) {
  const pluginConfig = api.pluginConfig ?? {};
  const routePrefix =
    typeof pluginConfig.routePrefix === "string" && pluginConfig.routePrefix.trim()
      ? pluginConfig.routePrefix.trim().replace(/\/+$/, "")
      : DEFAULT_ROUTE_PREFIX;
  return {
    apiKey:
      typeof pluginConfig.apiKey === "string" ? pluginConfig.apiKey.trim() : "",
    defaultAgentId:
      typeof pluginConfig.defaultAgentId === "string" && pluginConfig.defaultAgentId.trim()
        ? pluginConfig.defaultAgentId.trim()
        : DEFAULT_AGENT_ID,
    defaultModelRef:
      typeof pluginConfig.defaultModelRef === "string"
        ? pluginConfig.defaultModelRef.trim()
        : "",
    routePrefix,
    timeoutMs:
      typeof pluginConfig.timeoutMs === "number" && Number.isFinite(pluginConfig.timeoutMs)
        ? Math.max(1000, Math.min(300000, Math.floor(pluginConfig.timeoutMs)))
        : DEFAULT_TIMEOUT_MS,
    pairingTtlSec:
      typeof pluginConfig.pairingTtlSec === "number" && Number.isFinite(pluginConfig.pairingTtlSec)
        ? Math.max(30, Math.min(3600, Math.floor(pluginConfig.pairingTtlSec)))
        : DEFAULT_PAIRING_TTL_SEC,
  };
}

function parseModelRef(modelRef) {
  if (typeof modelRef !== "string") {
    return null;
  }
  const value = modelRef.trim();
  if (!value) {
    return null;
  }
  const parts = value.split("/");
  if (parts.length < 2) {
    return null;
  }
  const provider = parts.shift()?.trim() ?? "";
  const model = parts.join("/").trim();
  if (!provider || !model) {
    return null;
  }
  return { provider, model };
}

function sendJson(res, statusCode, body) {
  applyCorsHeaders(res);
  res.statusCode = statusCode;
  res.setHeader("content-type", "application/json; charset=utf-8");
  res.end(JSON.stringify(body));
}

function sendHtml(res, statusCode, html) {
  applyCorsHeaders(res);
  res.statusCode = statusCode;
  res.setHeader("content-type", "text/html; charset=utf-8");
  res.end(html);
}

function sendSvg(res, statusCode, svg) {
  applyCorsHeaders(res);
  res.statusCode = statusCode;
  res.setHeader("content-type", "image/svg+xml; charset=utf-8");
  res.end(svg);
}

function applyCorsHeaders(res) {
  res.setHeader("access-control-allow-origin", "*");
  res.setHeader(
    "access-control-allow-headers",
    "content-type, authorization, x-openclaw-plugin-key",
  );
  res.setHeader("access-control-allow-methods", "GET, POST, OPTIONS");
}

function handleOptions(req, res) {
  if (req.method !== "OPTIONS") {
    return false;
  }
  applyCorsHeaders(res);
  res.statusCode = 204;
  res.end();
  return true;
}

function getApiKey(req) {
  const authorization = req.headers.authorization;
  if (typeof authorization === "string" && authorization.startsWith("Bearer ")) {
    return authorization.slice("Bearer ".length).trim();
  }
  const headerValue = req.headers["x-openclaw-plugin-key"];
  if (typeof headerValue === "string") {
    return headerValue.trim();
  }
  if (Array.isArray(headerValue) && headerValue.length > 0) {
    return String(headerValue[0]).trim();
  }
  return "";
}

async function readJsonBody(req) {
  return await new Promise((resolve, reject) => {
    const chunks = [];
    let total = 0;

    req.on("data", (chunk) => {
      total += chunk.length;
      if (total > MAX_BODY_BYTES) {
        reject(new Error("body_too_large"));
        return;
      }
      chunks.push(chunk);
    });
    req.on("error", reject);
    req.on("end", () => {
      try {
        const raw = Buffer.concat(chunks).toString("utf-8").trim();
        if (!raw) {
          resolve({});
          return;
        }
        resolve(JSON.parse(raw));
      } catch {
        reject(new Error("invalid_json"));
      }
    });
  });
}

function extractTextFromPayload(payload) {
  if (typeof payload?.text === "string" && payload.text.trim()) {
    return payload.text.trim();
  }
  if (Array.isArray(payload?.content)) {
    const textParts = payload.content
      .map((item) => {
        if (typeof item === "string") {
          return item;
        }
        if (typeof item?.text === "string") {
          return item.text;
        }
        return "";
      })
      .filter(Boolean);
    if (textParts.length > 0) {
      return textParts.join("\n").trim();
    }
  }
  return "";
}

function extractReply(runResult) {
  if (typeof runResult?.meta?.finalAssistantVisibleText === "string") {
    const text = runResult.meta.finalAssistantVisibleText.trim();
    if (text) {
      return text;
    }
  }

  if (Array.isArray(runResult?.payloads)) {
    const visibleTexts = runResult.payloads
      .map(extractTextFromPayload)
      .filter(Boolean);
    if (visibleTexts.length > 0) {
      return visibleTexts.join("\n\n");
    }
  }

  return "";
}

function buildSessionId(provided) {
  if (typeof provided === "string") {
    const value = provided.trim();
    if (value) {
      return value;
    }
  }
  if (provided != null) {
    const value = String(provided).trim();
    if (value && value !== "[object Object]") {
      return value;
    }
  }
  return `flutter-${randomUUID()}`;
}

function buildUrl(req, path) {
  const host = req.headers.host ?? "127.0.0.1:18789";
  const protoHeader = req.headers["x-forwarded-proto"];
  const protocol =
    typeof protoHeader === "string" && protoHeader.trim()
      ? protoHeader.trim()
      : "http";
  return `${protocol}://${host}${path}`;
}

function generateApiKey() {
  return `ocf_${randomBytes(24).toString("base64url")}`;
}

function createPairToken() {
  return randomBytes(18).toString("base64url");
}

function getQueryParams(req) {
  const parsed = new URL(req.url ?? "/", "http://127.0.0.1");
  return parsed.searchParams;
}

function cleanupExpiredPairings(pairings) {
  const now = Date.now();
  for (const [token, value] of pairings.entries()) {
    if (value.expiresAt <= now) {
      pairings.delete(token);
    }
  }
}

async function runAgent(api, params) {
  const safeSessionId = buildSessionId(params.sessionId);
  const safeAgentId =
    typeof params.agentId === "string" && params.agentId.trim()
      ? params.agentId.trim()
      : DEFAULT_AGENT_ID;

  let workspaceDir;
  if (api.runtime.agent?.resolveAgentWorkspaceDir) {
    try {
      workspaceDir = await api.runtime.agent.resolveAgentWorkspaceDir(
        api.config,
        safeAgentId,
      );
    } catch {
      try {
        workspaceDir = await api.runtime.agent.resolveAgentWorkspaceDir(api.config);
      } catch {
        workspaceDir = undefined;
      }
    }
  }
  if (typeof workspaceDir !== "string" || !workspaceDir.trim()) {
    workspaceDir = path.join(os.homedir(), ".openclaw", "workspace");
  }

  let sessionFile;
  if (api.runtime.agent?.session?.resolveSessionFilePath) {
    const resolver = api.runtime.agent.session.resolveSessionFilePath;
    try {
      sessionFile = await resolver(api.config, {
        sessionId: safeSessionId,
        agentId: safeAgentId,
      });
    } catch {
      try {
        sessionFile = await resolver(
          api.config,
          safeSessionId,
          safeAgentId,
        );
      } catch {
        sessionFile = undefined;
      }
    }
  }
  if (typeof sessionFile !== "string" || !sessionFile.trim()) {
    sessionFile = path.join(
      os.homedir(),
      ".openclaw",
      "agents",
      safeAgentId,
      "sessions",
      `${safeSessionId}.jsonl`,
    );
  }

  const runInput = {
    prompt: params.message,
    config: api.config,
    workspaceDir,
    sessionId: safeSessionId,
    runId: randomUUID(),
    timeoutMs: params.timeoutMs,
    agentId: safeAgentId,
  };
  if (typeof sessionFile === "string" && sessionFile.trim()) {
    runInput.sessionFile = sessionFile;
  }
  if (params.modelProvider && params.modelId) {
    runInput.provider = params.modelProvider;
    runInput.model = params.modelId;
  }

  return await api.runtime.agent.runEmbeddedPiAgent(runInput);
}

async function persistApiKeyToOpenClawConfig(api, apiKey) {
  const loaded = await api.runtime.config.loadConfig();
  const next =
    loaded && typeof loaded === "object" ? structuredClone(loaded) : {};

  if (!next.plugins || typeof next.plugins !== "object") {
    next.plugins = {};
  }
  if (!next.plugins.entries || typeof next.plugins.entries !== "object") {
    next.plugins.entries = {};
  }

  const pluginEntry = next.plugins.entries[PLUGIN_ID] ?? {};
  const pluginEntryConfig =
    pluginEntry.config && typeof pluginEntry.config === "object"
      ? pluginEntry.config
      : {};

  pluginEntry.enabled = true;
  pluginEntry.config = {
    ...pluginEntryConfig,
    apiKey,
  };

  next.plugins.entries[PLUGIN_ID] = pluginEntry;
  await api.runtime.config.writeConfigFile(next);
}

function renderQrPageHtml(params) {
  const escapedText = params.payload
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;");

  return `<!doctype html>
<html lang="zh-CN">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>OpenClaw Flutter 配对二维码</title>
  <style>
    body { font-family: system-ui, sans-serif; margin: 24px; color: #111; }
    .card { max-width: 560px; border: 1px solid #ddd; border-radius: 12px; padding: 16px; }
    .meta { color: #666; font-size: 14px; margin-top: 8px; }
    .code { word-break: break-all; background: #f7f7f7; border-radius: 8px; padding: 10px; font-size: 12px; margin-top: 12px; }
  </style>
</head>
<body>
  <div class="card">
    <h2>OpenClaw Flutter 配对二维码</h2>
    <p>使用 Flutter 聊天应用扫码后，会自动生成并保存 API Key。</p>
    <div>${params.qrSvg}</div>
    <div class="meta">令牌有效期：${params.ttlSec} 秒</div>
    <div class="meta">过期时间：${new Date(params.expiresAt).toISOString()}</div>
    <div class="code">${escapedText}</div>
  </div>
</body>
</html>`;
}

export default definePluginEntry({
  id: PLUGIN_ID,
  register(api) {
    const pluginSettings = normalizeConfig(api);
    const basePath = pluginSettings.routePrefix || DEFAULT_ROUTE_PREFIX;
    const pairings = new Map();
    let activeApiKey = pluginSettings.apiKey;

    api.registerHttpRoute({
      path: `${basePath}/health`,
      auth: "plugin",
      match: "exact",
      handler: async (req, res) => {
        if (handleOptions(req, res)) {
          return true;
        }
        sendJson(res, 200, {
          ok: true,
          plugin: PLUGIN_ID,
          routePrefix: basePath,
          pairingEnabled: true,
        });
        return true;
      },
    });

    api.registerHttpRoute({
      path: `${basePath}/pairing/qr`,
      auth: "plugin",
      match: "exact",
      handler: async (req, res) => {
        if (handleOptions(req, res)) {
          return true;
        }
        if (req.method !== "GET") {
          sendJson(res, 405, { error: "method_not_allowed" });
          return true;
        }

        cleanupExpiredPairings(pairings);
        const token = createPairToken();
        const expiresAt = Date.now() + pluginSettings.pairingTtlSec * 1000;
        const apiKey = generateApiKey();
        pairings.set(token, { token, apiKey, expiresAt });

        const claimUrl = buildUrl(req, `${basePath}/pairing/claim`);
        const payloadUri = new URL("openclaw-chat://pair");
        payloadUri.searchParams.set("token", token);
        payloadUri.searchParams.set("claim", claimUrl);
        const payload = payloadUri.toString();

        const qrSvg = await QRCode.toString(payload, {
          type: "svg",
          margin: 1,
          width: 320,
        });

        const mode = getQueryParams(req).get("format") ?? "html";
        if (mode === "svg") {
          sendSvg(res, 200, qrSvg);
          return true;
        }
        if (mode === "json") {
          sendJson(res, 200, {
            ok: true,
            token,
            expiresAt,
            ttlSec: pluginSettings.pairingTtlSec,
            claimUrl,
            payload,
            qrSvg,
          });
          return true;
        }

        sendHtml(
          res,
          200,
          renderQrPageHtml({
            payload,
            qrSvg,
            ttlSec: pluginSettings.pairingTtlSec,
            expiresAt,
          }),
        );
        return true;
      },
    });

    api.registerHttpRoute({
      path: `${basePath}/pairing/claim`,
      auth: "plugin",
      match: "exact",
      handler: async (req, res) => {
        if (handleOptions(req, res)) {
          return true;
        }
        if (req.method !== "POST") {
          sendJson(res, 405, { error: "method_not_allowed" });
          return true;
        }

        cleanupExpiredPairings(pairings);

        try {
          const body = await readJsonBody(req);
          const token = typeof body?.token === "string" ? body.token.trim() : "";
          if (!token) {
            sendJson(res, 400, { error: "token_required" });
            return true;
          }

          const pairing = pairings.get(token);
          if (!pairing) {
            sendJson(res, 404, { error: "token_not_found_or_expired" });
            return true;
          }
          if (pairing.expiresAt <= Date.now()) {
            pairings.delete(token);
            sendJson(res, 410, { error: "token_expired" });
            return true;
          }

          await persistApiKeyToOpenClawConfig(api, pairing.apiKey);
          activeApiKey = pairing.apiKey;
          pairings.delete(token);

          sendJson(res, 200, {
            ok: true,
            apiKey: pairing.apiKey,
            baseUrl: buildUrl(req, basePath),
            agentId: pluginSettings.defaultAgentId,
            timeoutMs: pluginSettings.timeoutMs,
          });
          return true;
        } catch (error) {
          const message =
            error instanceof Error && error.message ? error.message : "unknown_error";
          sendJson(res, 500, { error: message });
          return true;
        }
      },
    });

    api.registerHttpRoute({
      path: `${basePath}/message`,
      auth: "plugin",
      match: "exact",
      handler: async (req, res) => {
        if (handleOptions(req, res)) {
          return true;
        }
        if (req.method !== "POST") {
          sendJson(res, 405, { error: "method_not_allowed" });
          return true;
        }

        if (!activeApiKey) {
          sendJson(res, 500, { error: "plugin_api_key_not_configured" });
          return true;
        }

        const providedKey = getApiKey(req);
        if (providedKey !== activeApiKey) {
          sendJson(res, 401, { error: "invalid_api_key" });
          return true;
        }

        try {
          const body = await readJsonBody(req);
          const message =
            typeof body?.message === "string" ? body.message.trim() : "";
          if (!message) {
            sendJson(res, 400, { error: "message_required" });
            return true;
          }

          const sessionId = buildSessionId(body?.sessionId);
          const agentId =
            typeof body?.agentId === "string" && body.agentId.trim()
              ? body.agentId.trim()
              : pluginSettings.defaultAgentId;
          const timeoutMs =
            typeof body?.timeoutMs === "number" && Number.isFinite(body.timeoutMs)
              ? Math.max(1000, Math.min(300000, Math.floor(body.timeoutMs)))
              : pluginSettings.timeoutMs;
          const requestModelRef =
            typeof body?.modelRef === "string" ? body.modelRef.trim() : "";
          const parsedModelRef =
            parseModelRef(requestModelRef) ??
            parseModelRef(pluginSettings.defaultModelRef);
          const modelProvider =
            typeof body?.provider === "string" && body.provider.trim()
              ? body.provider.trim()
              : parsedModelRef?.provider ?? "";
          const modelId =
            typeof body?.model === "string" && body.model.trim()
              ? body.model.trim()
              : parsedModelRef?.model ?? "";

          const runResult = await runAgent(api, {
            message,
            sessionId,
            timeoutMs,
            agentId,
            modelProvider,
            modelId,
          });

          const reply = extractReply(runResult);
          sendJson(res, 200, {
            ok: true,
            sessionId,
            agentId,
            provider: modelProvider || undefined,
            model: modelId || undefined,
            reply,
            meta: runResult?.meta ?? {},
          });
          return true;
        } catch (error) {
          const message =
            error instanceof Error && error.message ? error.message : "unknown_error";
          sendJson(res, 500, { error: message });
          return true;
        }
      },
    });

    return {};
  },
});
