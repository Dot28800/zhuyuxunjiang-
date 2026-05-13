import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:zhuyu_ui/features/home/views/widgets/source_viewer.dart';
import '../../models/chat_message.dart';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:photo_view/photo_view.dart';
import 'package:zhuyu_ui/core/config/app_config.dart';
/// =============================
/// 全局 TTS 管理器（单例）
/// =============================
class _TtsManager {
  static final FlutterTts _tts = FlutterTts();
  static bool _initialized = false;
  static String? _currentMessageId;
  static VoidCallback? _onStopCallback;

  static Future<void> init() async {
    if (_initialized) return;

    await _tts.setLanguage("zh-CN");
    await _tts.setSpeechRate(0.5);
    await _tts.setVolume(1.0);
    await _tts.setPitch(1.0);

    _tts.setCompletionHandler(() {
      _currentMessageId = null;
      _onStopCallback?.call();
    });

    _initialized = true;
  }



  static Future<void> speak({
    required String messageId,
    required String text,
    required VoidCallback onStop,
  }) async {
    await init();

    // 如果当前有播放的，先停止
    if (_currentMessageId != null) {
      await _tts.stop();
    }

    _currentMessageId = messageId;
    _onStopCallback = onStop;

    await _tts.speak(text);
  }

  static Future<void> stop() async {
    await _tts.stop();
    _currentMessageId = null;
    _onStopCallback?.call();
  }

  static bool isSpeaking(String messageId) {
    return _currentMessageId == messageId;
  }
}

/// =============================
/// ChatBubble
/// =============================
class ChatBubble extends StatefulWidget {
  final ChatMessage message;
  final VoidCallback? onShowSources;
  final bool isLast;
  final String? userAvatar; // [新增] 用户头像地址

  const ChatBubble({
    super.key,
    required this.message,
    this.onShowSources,
    this.isLast = false,
    this.userAvatar, // [新增]
  });

  @override
  State<ChatBubble> createState() => _ChatBubbleState();
}

class _ChatBubbleState extends State<ChatBubble> {
  bool _isSpeaking = false;

  String get _messageId =>
      "${widget.message.hashCode}_${widget.message.content.hashCode}";

  @override
  void initState() {
    super.initState();
    _TtsManager.init();
  }

  void _showFullScreenImage(BuildContext context, String urlOrPath) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            actions: [
              IconButton(
                icon: const Icon(Icons.download, color: Colors.white),
                onPressed: () => _saveImageToLocal(urlOrPath), // 调用保存逻辑
              ),
            ],
          ),
          body: Center(
            child: GestureDetector(
              onTap: () => Navigator.pop(context),
              child: urlOrPath.startsWith('/') || urlOrPath.contains('cache')
                  ? Image.file(File(urlOrPath))
                  : Image.network(urlOrPath),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _saveImageToLocal(String urlOrPath) async {
    // 这里可以使用 你已经导入的 path_provider 和 File 操作
    // 提示：实际保存到相册建议使用 image_gallery_saver 插件
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("正在保存图片...")),
    );
    // 逻辑实现略...
  }

  Widget _buildImage(String urlOrPath, {bool isStandard = false}) {
    bool isLocal = urlOrPath.startsWith('/') || urlOrPath.contains('cache');
    String finalUrl = urlOrPath;

    // 如果是网络图片名，则拼接完整路径
    if (!isLocal && !urlOrPath.startsWith('http')) {
      final String baseUrl = AppConfig.baseUrl.replaceAll('/api', '');
      finalUrl = isStandard
          ? "$baseUrl/static/assets/images/$urlOrPath"
          : "$baseUrl/static/uploads/$urlOrPath";
    }

    return GestureDetector(
      onTap: () => _showFullScreenImage(context, finalUrl), // 点击全屏预览
      child: Container(
        margin: const EdgeInsets.only(bottom: 10), // 确保在文字上方时有间距
        constraints: const BoxConstraints(maxHeight: 220, maxWidth: 260),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey.withOpacity(0.2)),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(11),
          child: isLocal
              ? Image.file(File(finalUrl), fit: BoxFit.cover)
              : Image.network(
            finalUrl,
            fit: BoxFit.cover,
            errorBuilder: (context, e, s) => const Icon(Icons.broken_image, size: 50),
          ),
        ),
      ),
    );
  }

  /// 播放 / 停止
  Future<void> _toggleSpeak() async {
    if (_TtsManager.isSpeaking(_messageId)) {
      await _TtsManager.stop();
      setState(() => _isSpeaking = false);
    } else {
      setState(() => _isSpeaking = true);

      await _TtsManager.speak(
        messageId: _messageId,
        text: _buildSpeakText(widget.message.content),
        onStop: () {
          if (mounted) {
            setState(() => _isSpeaking = false);
          }
        },
      );
    }
  }

  String _buildSpeakText(String raw) {
    String text = raw;

    // 1️⃣ 去掉 [来源：....]
    text = text.replaceAll(
      RegExp(r'\[来源：.*?\]', dotAll: true),
      '',
    );

    // 2️⃣ 去掉 Markdown 链接 (只保留文字)
    text = text.replaceAllMapped(
      RegExp(r'\[(.*?)\]\(.*?\)'),
          (match) => match.group(1) ?? '',
    );

    // 3️⃣ 去掉多余空行
    text = text.replaceAll(RegExp(r'\n{2,}'), '\n');

    return text.trim();
  }

  /// 复制
  void _copyToClipboard(BuildContext context) {
    Clipboard.setData(ClipboardData(text: widget.message.content)).then((_) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('内容已复制到剪贴板'),
          duration: Duration(seconds: 1),
        ),
      );
    });
  }

  /// 导出
  Future<void> _exportAsMarkdown(BuildContext context) async {
    try {
      final directory = await getTemporaryDirectory();

      final fileName =
          "AI回答_${DateTime.now().millisecondsSinceEpoch}.md";

      final file = File('${directory.path}/$fileName');

      await file.writeAsString(widget.message.content);

      // 调用系统分享
      await Share.shareXFiles(
        [XFile(file.path)],
        text: "工程规范 AI 回答导出文件",
      );

    } catch (e,stack) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('导出失败: $e')),
      );
      debugPrint("====== 导出MD失败 ======");
      debugPrint(e.toString());
      debugPrintStack(stackTrace: stack);
    }
  }

  @override
  Widget build(BuildContext context) {
    print("===== ChatBubble 构建 =====");
    print("role: ${widget.message.role}");
    print("inputImageUrl: ${widget.message.inputImageUrl}");
    print("outputImageUrl: ${widget.message.outputImageUrl}");
    final isAi = widget.message.isAssistant;
    bool hasInputImage =
        widget.message.inputImageUrl != null &&
            widget.message.inputImageUrl!.trim().isNotEmpty;

    bool hasOutputImage =
        widget.message.outputImageUrl != null &&
            widget.message.outputImageUrl!.trim().isNotEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment:
        isAi ? CrossAxisAlignment.start : CrossAxisAlignment.end,
        children: [
          Row(
            mainAxisAlignment:
            isAi ? MainAxisAlignment.start : MainAxisAlignment.end,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (isAi)
                const CircleAvatar(
                  radius: 16,
                  backgroundColor: Colors.blueAccent,
                  child:
                  Icon(Icons.smart_toy, size: 18, color: Colors.white),
                ),
              const SizedBox(width: 8),
              Flexible(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isAi ? Colors.white : Colors.blueAccent,
                    borderRadius: BorderRadius.circular(16).copyWith(
                      topLeft: isAi
                          ? const Radius.circular(0)
                          : const Radius.circular(16),
                      bottomRight: isAi
                          ? const Radius.circular(16)
                          : const Radius.circular(0),
                    ),
                    boxShadow: [
                      if (isAi)
                        BoxShadow(
                          color: Colors.black.withOpacity(0.03),
                          blurRadius: 5,
                          offset: const Offset(0, 2),
                        )
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (!isAi && widget.message.inputImageUrl != null)
                        _buildImage(widget.message.inputImageUrl!),

                      // AI 匹配的标准图 (模式二/模式三)
                      if (isAi && widget.message.outputImageUrl != null)
                        _buildImage(widget.message.outputImageUrl!, isStandard: true),

                      /// 文字内容在图片下方
                      isAi
                          ? MarkdownBody(
                        data: widget.message.content,
                        styleSheet: MarkdownStyleSheet(
                          p: const TextStyle(color: Colors.black87, fontSize: 14),
                        ),
                      )
                          : Text(
                        widget.message.content,
                        style: const TextStyle(color: Colors.white, fontSize: 14),
                      ),
                      if (isAi && widget.message.hasSources) ...[
                        const SizedBox(height: 12),
                        const Divider(height: 1, thickness: 0.5),
                        const SizedBox(height: 8),
                        _buildSourceButton(context), // 我们封装一个方法更整洁
                      ],
                    ],
                  ),
                ),
              ),
              if (!isAi) const SizedBox(width: 8),
              if (!isAi)
                CircleAvatar(
                  radius: 16,
                  backgroundColor: Colors.orangeAccent,
                  backgroundImage: (widget.userAvatar != null && widget.userAvatar!.isNotEmpty)
                      ? NetworkImage('${AppConfig.assetRootUrl}${widget.userAvatar}')
                      : null,
                  child: (widget.userAvatar == null || widget.userAvatar!.isEmpty)
                      ? const Icon(Icons.person, size: 18, color: Colors.white)
                      : null,
                ),
            ],
          ),


          /// ===== AI 操作区 =====
          if (isAi)
            Padding(
              padding: const EdgeInsets.only(left: 40, top: 6),
              child: Row(
                children: [
                  _buildActionButton(
                    _isSpeaking
                        ? Icons.stop_circle_outlined
                        : Icons.volume_up_rounded,
                    _isSpeaking ? "停止" : "朗读",
                    _toggleSpeak,
                  ),
                  const SizedBox(width: 12),
                  _buildActionButton(
                      Icons.copy_rounded, "复制",
                          () => _copyToClipboard(context)),
                  const SizedBox(width: 12),
                  _buildActionButton(Icons.download_rounded,
                      "导出MD", () => _exportAsMarkdown(context)),
                ],
              ),
            ),
          if (!isAi)
            Padding(
              padding: const EdgeInsets.only(right: 40, top: 6), // 这里的 right: 40 是为了避开用户头像
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end, // 靠右对齐
                children: [
                  // 既然代码里播报逻辑是通用的，我也帮你把朗读带上了
                  _buildActionButton(
                    _isSpeaking
                        ? Icons.stop_circle_outlined
                        : Icons.volume_up_rounded,
                    _isSpeaking ? "停止" : "朗读",
                    _toggleSpeak,
                  ),
                  const SizedBox(width: 12),
                  _buildActionButton(
                      Icons.copy_rounded,
                      "复制",
                          () => _copyToClipboard(context)
                  ),
                ],
              ),
            ),

        ],
      ),
    );
  }

  Widget _buildActionButton(
      IconData icon, String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Padding(
        padding:
        const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
        child: Row(
          children: [
            Icon(icon, size: 13, color: Colors.grey[500]),
            const SizedBox(width: 4),
            Text(label,
                style: TextStyle(
                    fontSize: 11, color: Colors.grey[500])),
          ],
        ),
      ),
    );
  }

  Widget _buildSourceButton(BuildContext context) {
    return InkWell(
      onTap: () => showSourceViewer(context, widget.message.sources),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.menu_book_rounded, size: 14, color: Colors.blueAccent.withOpacity(0.8)),
            const SizedBox(width: 6),
            Text(
              "查看依据 (${widget.message.sources.length})",
              style: TextStyle(
                color: Colors.blueAccent.withOpacity(0.8),
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
            const Spacer(),
            Icon(Icons.chevron_right_rounded, size: 16, color: Colors.blueAccent.withOpacity(0.5)),
          ],
        ),
      ),
    );
  }
}