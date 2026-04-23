# 使用手册（Flutter 聊天端）

## 1. 功能概览

Flutter 聊天端支持：

- 普通聊天（发送到 OpenClaw，返回助手回复）
- 会话连续上下文（自动维护 `sessionId`）
- 扫码配对（自动拿到并保存 `apiKey`、`baseUrl`、`agentId`）
- 本地持久化配置（重启 App 后自动恢复）

## 2. 启动前准备

- OpenClaw 已启动
- 插件 `openclaw-flutter-chat-bridge` 已安装并启用
- Flutter 依赖安装完成

## 3. 启动 Flutter

```bash
flutter pub get
flutter run
```

## 4. 两种连接方式

### 方式 A：扫码配对（推荐）

1. 在电脑浏览器打开：
   - `http://127.0.0.1:18789/plugins/flutter-chat/pairing/qr`
2. 在 Flutter 聊天页点击右上角“扫码”图标。
3. 扫描二维码后，App 自动调用配对接口并写入：
   - `OpenClaw 插件地址`
   - `API Key`
   - `Agent`
4. 配置会自动保存到本地。

### 方式 B：手动填写

手动输入：

- `OpenClaw 插件地址`（默认：`http://127.0.0.1:18789/plugins/flutter-chat`）
- `API Key`
- `Agent`（默认建议 `main`）

## 5. 聊天操作

1. 输入消息并点击“发送”。
2. 页面显示用户消息和助手消息。
3. 右上角“刷新”图标可重置会话。

## 6. 常见问题

- `invalid_api_key`：Flutter 的 `API Key` 与插件当前 key 不一致。
- `plugin_api_key_not_configured`：插件未配置 key，先扫码配对或手动配置。
- 扫码失败：可在扫码页下方粘贴配对串手动配对。
