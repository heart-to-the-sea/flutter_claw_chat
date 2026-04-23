# 插件安装手册（openclaw-flutter-chat-bridge）

## 1. 插件目录

- `openclaw-plugins/flutter-chat-bridge`

关键文件：

- `openclaw.plugin.json`
- `package.json`
- `index.js`

## 2. 安装插件

```bash
openclaw plugins install /absolute/path/to/proj/openclaw-plugins/flutter-chat-bridge
```

> 把路径替换成你的真实绝对路径。

## 3. 在 OpenClaw 配置中启用

`~/.openclaw/openclaw.json`（或你的实际配置文件）里加入：

```json
{
  "plugins": {
    "entries": {
      "openclaw-flutter-chat-bridge": {
        "enabled": true,
        "config": {
          "apiKey": "replace-with-your-secret",
          "defaultAgentId": "main",
          "routePrefix": "/plugins/flutter-chat",
          "timeoutMs": 90000,
          "pairingTtlSec": 300
        }
      }
    }
  }
}
```

然后重启 OpenClaw。

## 4. 核心接口

- 健康检查：`GET /plugins/flutter-chat/health`
- 聊天接口：`POST /plugins/flutter-chat/message`
- 二维码配对页：`GET /plugins/flutter-chat/pairing/qr`
- 配对认领：`POST /plugins/flutter-chat/pairing/claim`

## 5. 二维码配对机制

1. 访问 `pairing/qr` 页面会生成一次性配对二维码（带过期时间）。
2. Flutter 扫码后调用 `pairing/claim`。
3. 插件自动：
   - 生成并下发 `apiKey`
   - 将 `apiKey` 写回 OpenClaw 配置
   - 返回 `baseUrl`、`agentId` 给 Flutter
4. Flutter 自动保存这些参数到本地。

## 6. 排查

- 提示 `must have required property 'apiKey'`：插件配置里补上 `apiKey`。
- `401 invalid_api_key`：Flutter 与插件 key 不一致，重新扫码配对。
- `token_not_found_or_expired`：二维码过期，重新打开 `pairing/qr` 获取新码。
