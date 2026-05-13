import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/assistant_provider.dart';
import '../notifiers/user_notifier.dart';
import '../models/chat_session.dart';
import '../providers/background_provider.dart';
import 'widgets/chat_bubble.dart';
import 'widgets/parameter_settings.dart';
import 'widgets/session_drawer.dart';
import 'widgets/source_viewer.dart';
import 'dart:io';
import 'package:image_picker/image_picker.dart';

class AssistantScreen extends ConsumerStatefulWidget {
  const AssistantScreen({super.key});

  @override
  ConsumerState<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends ConsumerState<AssistantScreen> {
  String _selectedMode = '规范标准';
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final ImagePicker _picker = ImagePicker();
  final FocusNode _focusNode = FocusNode(); // [新增]
  bool _showPasteHint = false;              // [新增] 用于控制粘贴提示显示

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(assistantProvider.notifier).init());

    // 监听输入，实时重绘发送按钮状态
    _controller.addListener(() => setState(() {}));
    _focusNode.addListener(() {
      setState(() {
        _showPasteHint = _focusNode.hasFocus;
      });
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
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

  Future<void> _handlePaste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text != null) {
      final text = data!.text!;
      // 在当前光标位置插入或直接替换
      _controller.text = _controller.text + text;
      _controller.selection = TextSelection.fromPosition(
        TextPosition(offset: _controller.text.length),
      );
      _focusNode.requestFocus(); // 粘贴后保持焦点
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final XFile? pickedFile = await _picker.pickImage(
        source: source,
        imageQuality: 80,
      );

      if (pickedFile != null) {
        ref.read(assistantProvider.notifier).setImage(pickedFile.path);
        if (_selectedMode != '智能判断' && _selectedMode != '识图鉴别') {
          setState(() => _selectedMode = '智能判断');
        }
      }
    } catch (e) {
      debugPrint("❌ 选取图片失败: $e");
    }
  }

  void _showSettingsDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: const ParameterSettingsSheet(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // 1. 原有业务逻辑变量
    final state = ref.watch(assistantProvider);
    final notifier = ref.read(assistantProvider.notifier);
    final cs = Theme.of(context).colorScheme;

    // 2. 新增背景配置逻辑
    final bgConfig = ref.watch(backgroundProvider);
    final bool hasBg = bgConfig.path.isNotEmpty; // 修复：原逻辑自相矛盾，永远为 false

    return Scaffold(
      // 动态切换背景色：有图透明，无图保持原样
      backgroundColor: hasBg ? Colors.transparent : const Color(0xFFF5F7FA),
      drawer: const SessionDrawer(),
      appBar: AppBar(
        elevation: hasBg ? 0 : 0.5, // 有背景时去掉阴影更通透
        backgroundColor: hasBg ? Colors.transparent : Colors.white,
        leading: Builder(
          builder: (context) => IconButton(
            icon: const Icon(Icons.menu_open_rounded, color: Colors.black87),
            onPressed: () => Scaffold.of(context).openDrawer(),
          ),
        ),
        title: Consumer(
          builder: (context, ref, child) {
            final currentId = ref.watch(assistantProvider.select((s) => s.currentSessionId));
            if (currentId == null) {
              return const Text(
                  '筑语巡匠智能助手',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.black87)
              );
            }
            final sessions = ref.watch(assistantProvider.select((s) => s.sessions));
            final currentSession = sessions.firstWhere(
                  (s) => s.sessionId == currentId,
              orElse: () => ChatSession(sessionId: -1, title: '新对话', mode: '', createdAt: DateTime.now()),
            );
            return Text(
                currentSession.title,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.black87)
            );
          },
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_input_component_outlined, color: Colors.black87, size: 20),
            onPressed: () => _showSettingsDialog(context),
          ),
        ],
      ),
      // 使用 Stack 实现分层：背景图 -> 蒙层 -> 业务内容
      body: Stack(
        children: [
          // 背景图层：仅在 hasBg 为 true 时渲染
          if (hasBg) ...[
            Positioned.fill(
              child: Image.asset(
                bgConfig.path,
                fit: BoxFit.fill,
              ),
            ),
            // 蒙层：控制背景图的清晰度
            Positioned.fill(
              child: Container(
                color: Colors.white.withOpacity(bgConfig.opacity),
              ),
            ),
          ],

          // 业务内容层：完全保留你提供的 Column 结构
          Column(
            children: [
              Expanded(
                child: (state.messages.isEmpty && state.currentSessionId == null)
                    ? _buildEmptyState(context, notifier)
                    : _buildMessageList(state),
              ),
              if (state.isChatLoading)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8.0),
                  child: Center(
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(25),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.redAccent.withOpacity(0.2),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          )
                        ],
                      ),
                      child: ActionChip(
                        onPressed: () => notifier.cancelAndRemoveLastMessage(),
                        backgroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        shape: StadiumBorder(
                          side: BorderSide(color: Colors.redAccent.withOpacity(0.5)),
                        ),
                        avatar: const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(Colors.redAccent),
                          ),
                        ),
                        label: const Text(
                          "终止回答并删除提问",
                          style: TextStyle(
                              color: Colors.redAccent,
                              fontSize: 13,
                              fontWeight: FontWeight.w600
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              if (state.isChatLoading && state.messages.isNotEmpty && state.messages.last.content.isEmpty)
                LinearProgressIndicator(minHeight: 2, color: cs.primary),
              _buildInputArea(context, state, notifier),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInputArea(BuildContext context, AssistantUIState state, AssistantNotifier notifier) {
    final cs = Theme.of(context).colorScheme;
    final attachmentBtn = _buildAttachmentButton();

    return Container(
      // 关键修改 1：通过增加上边距 (12) 来让白色边界下降，视觉上更开阔
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        // 优化阴影，让白色边界下降时过渡更自然
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, -1),
          ),
        ],
        border: Border(top: BorderSide(color: Colors.grey.withOpacity(0.1))),
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_showPasteHint)
              Padding(
                padding: const EdgeInsets.only(bottom: 8.0),
                child: GestureDetector(
                  onTap: _handlePaste,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: cs.primary.withOpacity(0.9),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 4)],
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.content_paste_rounded, color: Colors.white, size: 14),
                        SizedBox(width: 6),
                        Text("点击粘贴剪贴板内容", style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                ),
              ),
            if (state.selectedImagePath != null)
              _buildImagePreview(context, notifier, state.selectedImagePath!),
            Row(
              // 底部对齐：输入框多行增高时，左侧按钮贴底保持稳定
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (attachmentBtn != null) ...[
                  // 关键修改 3：对加号进行微调，抵消 PopupMenuButton 的内部偏移
                  Padding(
                    padding: const EdgeInsets.only(top: 2), // 视情况微调 1-2 像素
                    child: attachmentBtn,
                  ),
                  const SizedBox(width: 4),
                ],
                _buildModeSelectorTrigger(context),
                const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F3F5),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: TextField(
                      controller: _controller,
                      focusNode: _focusNode,
                      enabled: !state.isChatLoading,
                      minLines: 1,   // 初始 1 行高度
                      maxLines: 5,   // 最多撑到 5 行，超出后内部滚动
                      keyboardType: TextInputType.multiline,
                      style: const TextStyle(fontSize: 14),
                      decoration: InputDecoration(
                        hintText: '描述问题...',
                        hintStyle: const TextStyle(color: Colors.grey, fontSize: 13),
                        border: InputBorder.none,
                        isDense: true,
                        // 垂直 padding 保证单行时光标居中
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        // 限制清空按钮宽度，避免挤压输入区域
                        suffixIconConstraints: const BoxConstraints(
                          minWidth: 28, maxWidth: 32,
                          minHeight: 28, maxHeight: 32,
                        ),
                        suffixIcon: _controller.text.isNotEmpty
                            ? GestureDetector(
                          onTap: () => _controller.clear(),
                          child: const Padding(
                            padding: EdgeInsets.only(right: 8),
                            child: Icon(Icons.cancel_rounded, size: 16, color: Colors.grey),
                          ),
                        )
                            : null,
                      ),
                      onChanged: (val) => setState(() {}),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _buildSendButton(context, state, notifier),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSendButton(BuildContext context, AssistantUIState state, AssistantNotifier notifier) {
    final cs = Theme.of(context).colorScheme;
    final text = _controller.text.trim();
    final hasText = text.isNotEmpty;
    final hasImage = state.selectedImagePath != null;

    // --- 核心校验逻辑 ---
    bool isContentValid = false;

    switch (_selectedMode) {
      case '规范标准':
      case '流程关联':
      // 逻辑：仅输入文字即可发送
        isContentValid = hasText;
        break;
      case '识图鉴别':
      // 逻辑：文字和图像必须同时具备
        isContentValid = hasText && hasImage;
        break;
      case '智能判断':
      // 逻辑：文字或图像至少有一个
        isContentValid = hasText || hasImage;
        break;
      default:
      // 其他情况均不允许发送
        isContentValid = false;
    }

    bool isActive = !state.isChatLoading && isContentValid;

    return GestureDetector(
      onTap: isActive ? () => _handleSend(notifier, state) : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: isActive ? cs.primary : Colors.grey[300],
          shape: BoxShape.circle,
        ),
        child: const Icon(Icons.send_rounded, color: Colors.white, size: 18),
      ),
    );
  }

  // 辅助组件逻辑保持不变（_buildAttachmentButton, _buildImagePreview, _buildModeSelectorTrigger 等...）
  // 为了简洁，此处略去重复代码，建议保留你原来的实现

  Widget? _buildAttachmentButton() {
    if (_selectedMode != '识图鉴别' && _selectedMode != '智能判断') return null;

    return PopupMenuButton<ImageSource>(
      padding: EdgeInsets.zero,
      // 关键修复：上拉弹出效果
      offset: const Offset(0, -90),
      constraints: const BoxConstraints(minWidth: 110, maxWidth: 110),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      icon: Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          border: Border.all(color: Colors.grey.withOpacity(0.3)),
          shape: BoxShape.circle,
        ),
        child: Icon(Icons.add_rounded, color: Colors.grey[600], size: 20),
      ),
      onSelected: _pickImage,
      itemBuilder: (context) => [
        PopupMenuItem(
          value: ImageSource.camera,
          height: 40,
          child: Row(
            children: [
              Icon(Icons.camera_alt_outlined, size: 16, color: Colors.grey[700]),
              const SizedBox(width: 8),
              const Text("拍照识别", style: TextStyle(fontSize: 13)),
            ],
          ),
        ),
        const PopupMenuDivider(height: 1), // 加一条极细的分隔线
        PopupMenuItem(
          value: ImageSource.gallery,
          height: 40,
          child: Row(
            children: [
              Icon(Icons.photo_library_outlined, size: 16, color: Colors.grey[700]),
              const SizedBox(width: 8),
              const Text("相册选取", style: TextStyle(fontSize: 13)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildImagePreview(BuildContext context, AssistantNotifier notifier, String path) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Stack(
          children: [
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: cs.primary.withOpacity(0.3)),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.file(File(path), height: 70, width: 70, fit: BoxFit.cover),
              ),
            ),
            Positioned(
              right: -2,
              top: -2,
              child: GestureDetector(
                onTap: () => notifier.clearImage(),
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: const BoxDecoration(color: Colors.red, shape: BoxShape.circle),
                  child: const Icon(Icons.close, size: 12, color: Colors.white),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModeSelectorTrigger(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const double buttonWidth = 95; // 稍微增加 5px，给图标预留呼吸空间

    // 定义模式与图标的映射关系
    final Map<String, IconData> modeIcons = {
      '规范标准': Icons.gavel_rounded,      // 法规、标准感
      '流程关联': Icons.account_tree_rounded, // 逻辑、流程感
      '识图鉴别': Icons.remove_red_eye_rounded, // 视觉、查看感
      '智能判断': Icons.psychology_rounded,   // AI、大脑感
    };

    return PopupMenuButton<String>(
      onSelected: (val) => setState(() => _selectedMode = val),
      // 关键：-180 像素偏移，实现优雅的“整体上拉悬浮”效果
      offset: const Offset(0, -180),
      elevation: 3,
      constraints: const BoxConstraints(minWidth: buttonWidth, maxWidth: buttonWidth),
      padding: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: cs.primary.withOpacity(0.1)),
      ),
      itemBuilder: (context) => ['规范标准', '流程关联', '识图鉴别', '智能判断']
          .map((m) {
        final isSelected = _selectedMode == m;
        return PopupMenuItem(
          value: m,
          height: 42, // 增加一点高度，让图标不显拥挤
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              Icon(
                  modeIcons[m],
                  size: 16,
                  color: isSelected ? cs.primary : Colors.grey[600]
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  m,
                  style: TextStyle(
                    fontSize: 13,
                    color: isSelected ? cs.primary : Colors.black87,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
              ),
            ],
          ),
        );
      })
          .toList(),
      child: Container(
        width: buttonWidth,
        height: 36, // 精致对齐高度
        decoration: BoxDecoration(
          color: cs.primary.withOpacity(0.05),
          border: Border.all(color: cs.primary.withOpacity(0.2)),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // 首页按钮图标随模式变化
            Icon(modeIcons[_selectedMode], size: 14, color: cs.primary),
            const SizedBox(width: 4),
            Text(
                _selectedMode,
                style: TextStyle(color: cs.primary, fontSize: 11, fontWeight: FontWeight.bold)
            ),
            Icon(Icons.arrow_drop_up_rounded, color: cs.primary, size: 18),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageList(AssistantUIState state) {
    // [新增] 获取用户头像
    final userAsync = ref.watch(userNotifierProvider);
    final userAvatar = userAsync.value?.avatarUrl;

    _scrollToBottom();
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      itemCount: state.messages.length,
      itemBuilder: (context, index) {
        final msg = state.messages[index];
        return ChatBubble(
          message: msg,
          isLast: index == state.messages.length - 1,
          userAvatar: userAvatar, // [新增] 传入头像
          onShowSources: () => showSourceViewer(context, msg.sources),
        );
      },
    );
  }

  Widget _buildEmptyState(BuildContext context, AssistantNotifier notifier) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.auto_awesome, size: 40, color: cs.primary.withOpacity(0.5)),
            const SizedBox(height: 20),
            const Text('筑语巡匠智能助手', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black87)),
            const SizedBox(height: 12),
            Text(
              '开始提问，为您检索相关工程规范',
              style: TextStyle(color: Colors.grey[750], fontSize: 14),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  // 关键点 3：重构发送逻辑，实现自动静默建档
  void _handleSend(AssistantNotifier notifier, AssistantUIState oldState) async {
    // 1. 立即获取输入框内容
    final text = _controller.text.trim();

    // 2. 关键：直接读取 Provider 的最新实时状态，而不是用传进来的 oldState
    final currentState = ref.read(assistantProvider);
    final imagePath = currentState.selectedImagePath;

    if (text.isNotEmpty || imagePath != null) {
      debugPrint("🚀 [UI] 开始处理发送逻辑...");
      _controller.clear();

      // 3. 如果当前是新会话模式 (ID 为 null)
      if (ref.read(assistantProvider).currentSessionId == null) {
        debugPrint("🚀 [UI] 检测到新对话，正在静默创建会话...");
        await notifier.createNewSession();
      }

      // 4. 再次获取最新 ID (此时 createNewSession 应该已经更新了 state)
      final latestState = ref.read(assistantProvider);
      if (latestState.currentSessionId != null) {
        debugPrint("🚀 [UI] 准备发送消息，SessionID: ${latestState.currentSessionId}");
        notifier.sendMessage(text, _selectedMode, imagePath);
      } else {
        debugPrint("❌ [UI] 会话创建失败，无法发送消息");
      }
    }
  }
}