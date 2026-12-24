import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../core/theme.dart';

class AIStudyAssistantScreen extends StatefulWidget {
  const AIStudyAssistantScreen({super.key});

  @override
  State<AIStudyAssistantScreen> createState() => _AIStudyAssistantScreenState();
}

class ChatMessage {
  final String text;
  final bool isUser;
  final DateTime timestamp;

  /// Error/info bubbles are shown to the user but never sent to Gemini.
  final bool isError;

  ChatMessage({
    required this.text,
    required this.isUser,
    required this.timestamp,
    this.isError = false,
  });
}

class _AIStudyAssistantScreenState extends State<AIStudyAssistantScreen> {
  final TextEditingController _messageController = TextEditingController();
  final TextEditingController _apiKeyController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<ChatMessage> _messages = [];
  bool _isLoading = false;
  String _customApiKey = '';

  // Gemini model, overridable at build time (gemini-1.5-* models were retired).
  static const String _model = String.fromEnvironment('GEMINI_MODEL', defaultValue: 'gemini-2.5-flash');

  // Active Gemini API key: the user's own key first, then a build-time key
  // passed with --dart-define=GEMINI_API_KEY=... (never committed).
  String get _apiKey {
    if (_customApiKey.isNotEmpty) return _customApiKey;
    return const String.fromEnvironment('GEMINI_API_KEY');
  }

  // Pre-defined study prompt suggestions
  final List<Map<String, String>> _suggestions = [
    {
      'title': 'Explain a Concept',
      'prompt': 'Can you explain the difference between synchronous and asynchronous programming in simple terms?'
    },
    {
      'title': 'Study Schedule',
      'prompt': 'Help me create a 4-week study schedule for an upcoming final exam in Data Structures.'
    },
    {
      'title': 'Generate Quiz',
      'prompt': 'Generate 5 multiple-choice questions with answers to test my knowledge on Flutter and Riverpod.'
    },
    {
      'title': 'Summarize Topic',
      'prompt': 'Provide a summary of key concepts in database normalization (1NF, 2NF, 3NF).'
    },
  ];

  @override
  void initState() {
    super.initState();
    // Add welcome message from Gemini
    _messages.add(
      ChatMessage(
        text: "Hi! I am your AI Study Assistant powered by Gemini. How can I help you study today?",
        isUser: false,
        timestamp: DateTime.now(),
      ),
    );
  }

  @override
  void dispose() {
    _messageController.dispose();
    _apiKeyController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage(String text) async {
    if (text.trim().isEmpty) return;

    final userMessage = ChatMessage(
      text: text,
      isUser: true,
      timestamp: DateTime.now(),
    );

    setState(() {
      _messages.add(userMessage);
      _isLoading = true;
    });
    _messageController.clear();
    _scrollToBottom();

    if (_apiKey.isEmpty) {
      setState(() {
        _isLoading = false;
        _messages.add(
          ChatMessage(
            text: "No API key yet. Tap the key icon at the top to add your Gemini API key and start chatting.",
            isUser: false,
            timestamp: DateTime.now(),
            isError: true,
          ),
        );
      });
      _scrollToBottom();
      return;
    }

    try {
      // Build Google Gemini request payload containing the conversation history
      final history = _messages.skip(1).where((m) => !m.isError).map((msg) {
        return {
          'role': msg.isUser ? 'user' : 'model',
          'parts': [{'text': msg.text}],
        };
      }).toList();

      final response = await http.post(
        Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/$_model:generateContent'),
        headers: {
          'content-type': 'application/json',
          // Header instead of ?key= so the key never ends up in URL logs.
          'x-goog-api-key': _apiKey,
        },
        body: jsonEncode({
          'contents': history,
          'systemInstruction': {
            'parts': [{'text': 'You are an intelligent, friendly, and expert AI Study Assistant. Help the student understand academic topics, write study guides, explain code, and structure their study time efficiently.'}]
          }
        }),
      ).timeout(const Duration(seconds: 60));

      if (!mounted) return;
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final parts = (data['candidates']?[0]?['content']?['parts'] as List?) ?? const [];
        final replyText = parts
            .map((p) => (p is Map ? p['text'] : null) as String?)
            .whereType<String>()
            .join('\n')
            .trim();

        setState(() {
          _messages.add(
            ChatMessage(
              text: replyText.isEmpty ? "I couldn't come up with an answer to that. Try rephrasing?" : replyText,
              isUser: false,
              timestamp: DateTime.now(),
              isError: replyText.isEmpty,
            ),
          );
        });
      } else {
        String errMsg = 'Unknown API error';
        try {
          errMsg = (jsonDecode(response.body)['error']?['message'] as String?) ?? errMsg;
        } catch (_) {}
        setState(() {
          _messages.add(
            ChatMessage(
              text: "API Error (${response.statusCode}): $errMsg",
              isUser: false,
              timestamp: DateTime.now(),
              isError: true,
            ),
          );
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _messages.add(
          ChatMessage(
            text: "Failed to connect to Gemini. Please check your internet connection.",
            isUser: false,
            timestamp: DateTime.now(),
            isError: true,
          ),
        );
      });
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
        _scrollToBottom();
      }
    }
  }

  void _showApiKeyDialog() {
    _apiKeyController.text = _customApiKey;
    showDialog(
      context: context,
      builder: (dialogContext) => PremiumDialog(
        title: 'Gemini API key',
        icon: Icons.key,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Enter your personal Google Gemini API Key below. This key will be saved for this session.',
              style: TextStyle(fontSize: 14, color: Colors.white70),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _apiKeyController,
              decoration: const InputDecoration(
                labelText: 'API key',
                hintText: 'AIza…',
                prefixIcon: Icon(Icons.vpn_key_rounded),
              ),
              obscureText: true,
            ),
            const SizedBox(height: 12),
            const Text(
              'Tip: You can also bake the key into your build permanently using:',
              style: TextStyle(fontSize: 11, color: Colors.white38),
            ),
            Container(
              margin: const EdgeInsets.only(top: 4),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.black26,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                '--dart-define=GEMINI_API_KEY=your_key',
                style: TextStyle(fontFamily: 'monospace', fontSize: 10, color: Colors.amber),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel', style: TextStyle(color: AppTheme.textMuted)),
          ),
          const SizedBox(width: 8),
          ElevatedButton(
            onPressed: () {
              setState(() {
                _customApiKey = _apiKeyController.text.trim();
              });
              Navigator.pop(dialogContext);
              showMeetraSnack(context, 'API key saved for this session.', type: SnackType.success);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final keyActive = _apiKey.isNotEmpty;
    final text = Theme.of(context).textTheme;

    return Column(
      children: [
        // Connection status pill
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: GlassCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            borderRadius: 18,
            child: Row(
              children: [
                AnimatedContainer(
                  duration: AppTheme.medium,
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: keyActive ? AppTheme.success : AppTheme.warning,
                    boxShadow: [
                      BoxShadow(
                        color: (keyActive ? AppTheme.success : AppTheme.warning).withValues(alpha: 0.7),
                        blurRadius: 8,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    keyActive ? 'Gemini is ready to help' : 'Add a Gemini API key to start',
                    style: text.bodySmall?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                GlassIconButton(
                  icon: Icons.key_rounded,
                  size: 36,
                  tooltip: 'API key settings',
                  onPressed: _showApiKeyDialog,
                ),
              ],
            ),
          ),
        ),

        // Messages
        Expanded(
          child: ListView.builder(
            controller: _scrollController,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            itemCount: _messages.length,
            itemBuilder: (context, index) => FadeSlideIn(
              key: ValueKey(_messages[index].timestamp.microsecondsSinceEpoch ^ index),
              beginOffset: Offset(_messages[index].isUser ? 24 : -24, 8),
              child: _buildMessageBubble(_messages[index]),
            ),
          ),
        ),

        // Starter prompts (only before the first question)
        AnimatedSize(
          duration: AppTheme.medium,
          curve: Curves.easeOutCubic,
          child: (_messages.length == 1 && !_isLoading)
              ? SizedBox(
                  height: 112,
                  child: ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    scrollDirection: Axis.horizontal,
                    itemCount: _suggestions.length,
                    itemBuilder: (context, index) {
                      final suggestion = _suggestions[index];
                      return FadeSlideIn.staggered(
                        index: index,
                        child: Container(
                          width: 176,
                          margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                          child: GlassCard(
                            padding: const EdgeInsets.all(12),
                            borderRadius: 18,
                            onTap: () => _sendMessage(suggestion['prompt']!),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Row(
                                  children: [
                                    const Icon(Icons.bolt_rounded, size: 16, color: AppTheme.secondaryTeal),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        suggestion['title']!,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  suggestion['prompt']!,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),

        // Typing indicator
        AnimatedSwitcher(
          duration: AppTheme.fast,
          child: _isLoading
              ? const Padding(
                  key: ValueKey('typing'),
                  padding: EdgeInsets.fromLTRB(20, 2, 20, 6),
                  child: Align(alignment: Alignment.centerLeft, child: _TypingBubble()),
                )
              : const SizedBox.shrink(key: ValueKey('idle')),
        ),

        // Input bar
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
          child: GlassCard(
            padding: const EdgeInsets.fromLTRB(16, 4, 6, 4),
            borderRadius: 28,
            child: Row(
              children: [
                const Icon(Icons.auto_awesome, size: 18, color: AppTheme.secondaryTeal),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _messageController,
                    textInputAction: TextInputAction.send,
                    minLines: 1,
                    maxLines: 4,
                    onSubmitted: _sendMessage,
                    decoration: const InputDecoration(
                      hintText: 'Ask a study question…',
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                    ),
                  ),
                ),
                PressableScale(
                  pressedScale: 0.85,
                  onTap: _isLoading ? null : () => _sendMessage(_messageController.text),
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: AppTheme.brandGradient,
                      boxShadow: [
                        BoxShadow(color: AppTheme.primaryBlue.withValues(alpha: 0.5), blurRadius: 14),
                      ],
                    ),
                    child: const Icon(Icons.arrow_upward_rounded, color: Colors.white, size: 22),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMessageBubble(ChatMessage message) {
    final isUser = message.isUser;
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!isUser) ...[
            GlowIconBadge(
              icon: message.isError ? Icons.info_outline_rounded : Icons.auto_awesome,
              size: 30,
              gradient: message.isError ? AppTheme.warmGradient : AppTheme.brandGradient,
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Container(
              margin: const EdgeInsets.symmetric(vertical: 6.0),
              constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.74),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                gradient: isUser ? AppTheme.brandGradient : null,
                color: isUser
                    ? null
                    : (message.isError
                        ? AppTheme.warning.withValues(alpha: 0.12)
                        : Colors.white.withValues(alpha: 0.08)),
                border: isUser ? null : Border.all(color: Colors.white.withValues(alpha: 0.1)),
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(20),
                  topRight: const Radius.circular(20),
                  bottomLeft: Radius.circular(isUser ? 20 : 6),
                  bottomRight: Radius.circular(isUser ? 6 : 20),
                ),
                boxShadow: isUser
                    ? [BoxShadow(color: AppTheme.primaryBlue.withValues(alpha: 0.35), blurRadius: 16, spreadRadius: -4)]
                    : null,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SelectableText(
                    message.text,
                    style: const TextStyle(color: Colors.white, fontSize: 14.5, height: 1.4),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    TimeOfDay.fromDateTime(message.timestamp).format(context),
                    style: TextStyle(fontSize: 10, color: Colors.white.withValues(alpha: 0.6)),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Three bouncing dots inside a glass bubble.
class _TypingBubble extends StatefulWidget {
  const _TypingBubble();

  @override
  State<_TypingBubble> createState() => _TypingBubbleState();
}

class _TypingBubbleState extends State<_TypingBubble> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) => Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (i) {
            final phase = (_c.value - i * 0.15) % 1.0;
            double lift = 0;
            if (phase < 0.4) {
              lift = (1 - (phase - 0.2).abs() / 0.2).clamp(0.0, 1.0);
            }
            return Container(
              margin: const EdgeInsets.symmetric(horizontal: 3),
              transform: Matrix4.translationValues(0, -6 * lift, 0),
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Color.lerp(AppTheme.textMuted, AppTheme.secondaryTeal, lift),
              ),
            );
          }),
        ),
      ),
    );
  }
}
