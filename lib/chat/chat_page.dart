import 'package:flutter/material.dart';
import 'package:proj/chat/chat_message.dart';
import 'package:proj/chat/chat_settings_store.dart';
import 'package:proj/chat/openclaw_chat_client.dart';
import 'package:proj/chat/qr_pairing_page.dart';

class ChatPage extends StatefulWidget {
  const ChatPage({super.key});

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final List<ChatMessage> _messages = <ChatMessage>[
    ChatMessage(
      role: ChatRole.assistant,
      text: '欢迎使用 OpenClaw Chat。可直接聊天，或先点击右上角扫码配对。',
      timestamp: DateTime.now(),
    ),
  ];
  final TextEditingController _inputController = TextEditingController();
  final TextEditingController _baseUrlController = TextEditingController(
    text: 'http://127.0.0.1:18789/plugins/flutter-chat',
  );
  final TextEditingController _apiKeyController = TextEditingController();
  final TextEditingController _agentIdController = TextEditingController(
    text: 'main',
  );
  final ScrollController _scrollController = ScrollController();

  String? _sessionId;
  bool _isSending = false;
  bool _isLoadingSettings = true;

  @override
  void initState() {
    super.initState();
    _loadSavedSettings();
  }

  Future<void> _loadSavedSettings() async {
    try {
      final ChatSettings settings = await ChatSettingsStore.load();
      if (!mounted) {
        return;
      }
      setState(() {
        if (settings.baseUrl.trim().isNotEmpty) {
          _baseUrlController.text = settings.baseUrl.trim();
        }
        _apiKeyController.text = settings.apiKey;
        if (settings.agentId.trim().isNotEmpty) {
          _agentIdController.text = settings.agentId.trim();
        }
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingSettings = false;
        });
      }
    }
  }

  Future<void> _saveSettings() async {
    await ChatSettingsStore.save(
      baseUrl: _baseUrlController.text.trim(),
      apiKey: _apiKeyController.text.trim(),
      agentId: _agentIdController.text.trim().isEmpty
          ? 'main'
          : _agentIdController.text.trim(),
    );
  }

  Future<void> _sendMessage() async {
    final String text = _inputController.text.trim();
    if (text.isEmpty || _isSending) {
      return;
    }

    setState(() {
      _messages.add(
        ChatMessage(
          role: ChatRole.user,
          text: text,
          timestamp: DateTime.now(),
        ),
      );
      _isSending = true;
      _inputController.clear();
    });
    _scrollToBottom();

    try {
      await _saveSettings();
      final OpenClawChatClient client = OpenClawChatClient(
        baseUrl: _baseUrlController.text.trim(),
        apiKey: _apiKeyController.text.trim(),
        defaultAgentId: _agentIdController.text.trim().isEmpty
            ? 'main'
            : _agentIdController.text.trim(),
      );
      final ChatReply reply = await client.sendMessage(
        message: text,
        sessionId: _sessionId,
      );
      client.dispose();

      if (!mounted) {
        return;
      }

      setState(() {
        _sessionId = reply.sessionId.isEmpty ? _sessionId : reply.sessionId;
        _messages.add(
          ChatMessage(
            role: ChatRole.assistant,
            text: reply.reply,
            timestamp: DateTime.now(),
          ),
        );
      });
      _scrollToBottom();
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _messages.add(
          ChatMessage(
            role: ChatRole.assistant,
            text: '请求失败：$error',
            timestamp: DateTime.now(),
          ),
        );
      });
      _scrollToBottom();
    } finally {
      if (mounted) {
        setState(() {
          _isSending = false;
        });
      }
    }
  }

  Future<void> _scanAndPair() async {
    final PairingResult? result = await Navigator.of(context).push<PairingResult>(
      MaterialPageRoute<PairingResult>(
        builder: (_) => const QrPairingPage(),
      ),
    );
    if (!mounted || result == null) {
      return;
    }
    setState(() {
      _baseUrlController.text = result.baseUrl;
      _apiKeyController.text = result.apiKey;
      _agentIdController.text = result.agentId;
      _messages.add(
        ChatMessage(
          role: ChatRole.assistant,
          text: '扫码配对成功，已自动保存连接参数与 API Key。',
          timestamp: DateTime.now(),
        ),
      );
    });
    await _saveSettings();
    _scrollToBottom();
  }

  void _resetSession() {
    setState(() {
      _sessionId = null;
      _messages.add(
        ChatMessage(
          role: ChatRole.assistant,
          text: '会话已重置。',
          timestamp: DateTime.now(),
        ),
      );
    });
    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) {
        return;
      }
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  void dispose() {
    _inputController.dispose();
    _baseUrlController.dispose();
    _apiKeyController.dispose();
    _agentIdController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoadingSettings) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('OpenClaw Chat'),
        actions: <Widget>[
          IconButton(
            tooltip: '扫码配对',
            onPressed: _isSending ? null : _scanAndPair,
            icon: const Icon(Icons.qr_code_scanner),
          ),
          IconButton(
            tooltip: '重置会话',
            onPressed: _isSending ? null : _resetSession,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: <Widget>[
            _buildConfigPanel(context),
            const Divider(height: 1),
            Expanded(
              child: ListView.builder(
                controller: _scrollController,
                itemCount: _messages.length,
                itemBuilder: (BuildContext context, int index) {
                  return _ChatBubble(message: _messages[index]);
                },
              ),
            ),
            const Divider(height: 1),
            _buildComposer(),
          ],
        ),
      ),
    );
  }

  Widget _buildConfigPanel(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: <Widget>[
          TextField(
            controller: _baseUrlController,
            decoration: const InputDecoration(
              labelText: 'OpenClaw 插件地址',
              hintText: 'http://127.0.0.1:18789/plugins/flutter-chat',
              border: OutlineInputBorder(),
            ),
            onChanged: (_) {
              _saveSettings();
            },
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  controller: _apiKeyController,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'API Key',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (_) {
                    _saveSettings();
                  },
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 120,
                child: TextField(
                  controller: _agentIdController,
                  decoration: const InputDecoration(
                    labelText: 'Agent',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (_) {
                    _saveSettings();
                  },
                ),
              ),
            ],
          ),
          if (_sessionId != null && _sessionId!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Session: $_sessionId',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildComposer() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      child: Row(
        children: <Widget>[
          Expanded(
            child: TextField(
              controller: _inputController,
              minLines: 1,
              maxLines: 5,
              enabled: !_isSending,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _sendMessage(),
              decoration: const InputDecoration(
                hintText: '输入消息...',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: _isSending ? null : _sendMessage,
            child: _isSending
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('发送'),
          ),
        ],
      ),
    );
  }
}

class _ChatBubble extends StatelessWidget {
  const _ChatBubble({required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final bool isUser = message.role == ChatRole.user;
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        constraints: const BoxConstraints(maxWidth: 560),
        decoration: BoxDecoration(
          color: isUser
              ? colorScheme.primaryContainer
              : colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: SelectableText(message.text),
      ),
    );
  }
}
