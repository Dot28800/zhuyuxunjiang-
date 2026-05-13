import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../core/config/app_config.dart';
import '../models/chat_session.dart';
import '../models/chat_message.dart';
import '../data/assistant_repository.dart';
import '../../../core/services/token_storage.dart';
import '../../../core/api/dio_client.dart';
import 'package:state_notifier/state_notifier.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
// 1. 完整的 UI 状态模型
class AssistantUIState {
  final List<ChatSession> sessions;
  final List<ChatMessage> messages;
  final int? currentSessionId;
  final bool isSessionLoading; // 侧边栏加载状态
  final bool isChatLoading;    // 聊天框加载状态
  final Map<String, dynamic> llmConfig;
  final String? selectedImagePath;
  AssistantUIState({
    this.sessions = const [],
    this.messages = const [],
    this.currentSessionId,
    this.isSessionLoading = false,
    this.isChatLoading = false,
    this.llmConfig = const {
      "model": "gpt-4.1-free",
      "temperature": 0.5,
      "max_tokens": 4096,
    },
    this.selectedImagePath,
  });

  AssistantUIState copyWith({
    List<ChatSession>? sessions,
    List<ChatMessage>? messages,
    int? currentSessionId,
    bool? isSessionLoading,
    bool? isChatLoading,
    Map<String, dynamic>? llmConfig,
    String? selectedImagePath,
    bool resetSession = false,
  }) {
    return AssistantUIState(
      sessions: sessions ?? this.sessions,
      messages: messages ?? this.messages,
      currentSessionId: resetSession ? null : (currentSessionId ?? this.currentSessionId),
      isSessionLoading: isSessionLoading ?? this.isSessionLoading,
      isChatLoading: isChatLoading ?? this.isChatLoading,
      llmConfig: llmConfig ?? this.llmConfig,
      selectedImagePath: selectedImagePath,
    );
  }
}

// 2. Notifier 管理逻辑
class AssistantNotifier extends StateNotifier<AssistantUIState> {
  final AssistantRepository _repository;
  final TokenStorage _tokenStorage = TokenStorage();
  AssistantNotifier(this._repository) : super(AssistantUIState());

  Future<int?> _getCurrentUserId() async {
    final String? uidStr = await _tokenStorage.getUserId();
    return uidStr != null ? int.tryParse(uidStr) : null;
  }

  // --- 初始化：加载会话列表 ---
  Future<void> init() async {
    final userId = await _getCurrentUserId();
    if (userId == null) return; // 未登录则不加载

    state = state.copyWith(isSessionLoading: true);
    try {
      final sessions = await _repository.getSessions(userId);
      state = state.copyWith(sessions: sessions, isSessionLoading: false);
    } catch (e) {
      state = state.copyWith(isSessionLoading: false);
    }
  }

  // --- 选择会话：加载历史记录 ---
  Future<void> selectSession(int? sessionId) async {
    if (sessionId == null) {
      // 关键修改：直接创建一个新状态，显式指定 currentSessionId 为 null
      state = AssistantUIState(
          sessions: state.sessions, // 保留现有的会话列表
          messages: [],           // 清空消息
          currentSessionId: null, // 显式重置为 null
          isChatLoading: false,
          llmConfig: state.llmConfig,
          selectedImagePath: null
      );
      debugPrint("✅ 状态已重置为：新对话模式 (ID: null)");
      return;
    }

    state = state.copyWith(currentSessionId: sessionId, isChatLoading: true);
    try {
      final messages = await _repository.getChatHistory(sessionId);
      state = state.copyWith(messages: messages, isChatLoading: false);
    } catch (e) {
      debugPrint("获取历史失败: $e");
      state = state.copyWith(isChatLoading: false);
    }
  }



  // --- 创建新会话 ---
  Future<void> createNewSession() async {
    debugPrint("📡 [Provider] 进入 createNewSession...");
    final userId = await _getCurrentUserId();
    if (userId == null) return;

    try {
      // 1. 调用后端接口
      final newSessionId = await _repository.createSession(userId);
      debugPrint("📡 [Provider] 后端创建成功, ID: $newSessionId");

      // 2. 立即构造一个新的会话对象塞进列表，不要等 init()
      final newSession = ChatSession(
        sessionId: newSessionId,
        title: "新对话",
        createdAt: DateTime.now(),
        mode: 'normative',
      );

      // 3. 核心：同步更新 sessions 列表和当前 ID
      state = state.copyWith(
        sessions: [newSession, ...state.sessions],
        currentSessionId: newSessionId,
        messages: [],
        isChatLoading: false, // 确保创建完后不卡死
      );
      debugPrint("📡 [Provider] 状态已更新，当前 ID: ${state.currentSessionId}");
    } catch (e) {
      debugPrint("❌ [Provider] 创建会话异常: $e");
    }
  }
  // ✅ 新增：设置选中的图片路径（供 UI 调用）
  void setImage(String? path) {
    state = state.copyWith(selectedImagePath: path);
  }

  // ✅ 新增：清空当前选中的图片
  void clearImage() {
    state = state.copyWith(selectedImagePath: null);
  }
  // --- 发送消息 (流式) ---
  Future<void> sendMessage(String message, String mode, String? imagePath) async {
    final sessionId = state.currentSessionId;
    if (sessionId == null) return;

    debugPrint("🧠 [Assistant] Sending message. Mode: $mode, Image: $imagePath");

    // 1. 构造初始用户消息（模式三显示本地预览图）
    final userMsg = ChatMessage(
      role: 'user',
      content: message,
      timestamp: DateTime.now(),
      inputImageUrl: imagePath, // 👈 关键：这里保存本地路径供预览
    );

    // 2. 预设一条空的 AI 消息准备接收流
    final assistantMsg = ChatMessage(
      role: 'assistant',
      content: '',
      timestamp: DateTime.now(),
    );

    state = state.copyWith(
      messages: [...state.messages, userMsg, assistantMsg],
      isChatLoading: true,
      selectedImagePath: null, // ✅ 发送后清空选择框
    );

    try {
      Stream<Map<String, dynamic>> stream;

      // --- 核心切换逻辑 ---
      if (mode == '智能判断') {
        debugPrint("🤖 [Assistant] Calling Auto API...");
        stream = _repository.sendAutoStreamMessage(
          sessionId: sessionId!,
          message: message,
          imagePath: imagePath,
          llmConfig: state.llmConfig,
        );
      }else if (mode == '识图鉴别' && imagePath != null) {
        debugPrint("📸 [Assistant] Calling Vision API...");
        stream = _repository.sendVisionStreamMessage(
          sessionId: sessionId,
          message: message,
          imagePath: imagePath,
          llmConfig: state.llmConfig,
        );
      } else {
        // 模式一、二 或无图的模式三，调用通用流接口
        stream = _repository.sendMessageStream(
          sessionId: sessionId,
          message: message,
          llmConfig: state.llmConfig,
          mode: mode,
        );
      }

      // --- 解析流内容 (保持你原有的逻辑，补充字段解析) ---
      String fullAnswer = "";
      List<String> accumulatedSources = [];
      String? currentOutputImageUrl;
      String? currentInputImageUrl;

      await for (final data in stream) {
        if (!data.containsKey('type')) continue;

        final type = data['type'];
        final content = data['content'];
        if (type == 'info' && content == '已停止回答') {
          debugPrint("Provider 捕获到终止信号，跳出循环");
          break; // 退出流监听循环
        }
        if (type == 'content') {
          fullAnswer += content as String;
        } else if (type == 'sources') {
          final List<dynamic> raw = content as List;
          accumulatedSources = raw.map((e) => e['content']?.toString() ?? e.toString()).toList();
        } else if (type == 'input_image_url') {
          currentInputImageUrl = "${AppConfig.assetRootUrl}/assets/uploads/$content"; // 后端返回的正式文件名
          debugPrint("输入图片路径：$currentInputImageUrl");

        } else if (type == 'output_image_url') {
          // ✅ 核心：拼接完整的静态资源路径
          currentOutputImageUrl = "${AppConfig.assetRootUrl}/assets/images/$content";
        }

        // 实时更新 AI 气泡
        final currentMessages = List<ChatMessage>.from(state.messages);
        if (currentMessages.isNotEmpty && currentMessages.last.role == 'assistant') {
          currentMessages[currentMessages.length - 1] = currentMessages.last.copyWith(
            content: fullAnswer,
            sources: accumulatedSources,
            inputImageUrl: currentInputImageUrl,
            outputImageUrl: currentOutputImageUrl,
          );
          state = state.copyWith(messages: currentMessages);
        }
      }
    } catch (e) {
      // 增强错误捕获
      if (e.toString().contains("cancel") || e.toString().contains("取消")) {
        debugPrint("🔔 流式传输已被用户主动取消");
      } else {
        debugPrint("❌ [Assistant] Stream Error: $e");
      }
    } finally {
      // 确保无论如何最后都停止转圈
      state = state.copyWith(isChatLoading: false);
    }
  }

  // --- 动态修改 LLM 配置 (支持 UI 调节) ---
  void updateConfig(String key, dynamic value) {
    final newConfig = Map<String, dynamic>.from(state.llmConfig);
    newConfig[key] = value;
    state = state.copyWith(llmConfig: newConfig);
    // 提示：这里不需要 state = ... 因为 copyWith 已经处理了
  }

  void cancelAndRemoveLastMessage() {
    // 1. 核心：通过 repository 触发 Dio 的 cancel
    _repository.cancelCurrentRequest();
    final sessionId = state.currentSessionId;
    // 2. 更新 UI 状态
    if (state.messages.isNotEmpty) {
      final lastMessages = List<ChatMessage>.from(state.messages);

      // 判断逻辑：如果最后一条是 assistant 的残缺回答，删两条（问+答）
      // 如果只有用户的提问，删一条
      if (lastMessages.last.role == 'assistant') {
        lastMessages.removeLast(); // 删掉 AI 回答
        if (lastMessages.isNotEmpty) lastMessages.removeLast(); // 删掉用户提问
      } else if (lastMessages.last.role == 'user') {
        lastMessages.removeLast(); // 只删提问
      }

      if (lastMessages.isEmpty) {
        final newSessions = state.sessions.where((s) => s.sessionId != sessionId).toList();
        state = state.copyWith(
          messages: [],
          sessions: newSessions,
          currentSessionId: null, // 重置当前会话，回到欢迎页
          isChatLoading: false,
        );
      } else {
        state = state.copyWith(messages: lastMessages, isChatLoading: false);
      }
    } else {
      state = state.copyWith(isChatLoading: false);
    }
    if (sessionId != null) {
      // 这种操作不需要 await，让它在后台跑完即可
      _repository.deleteLastMessage(sessionId).then((success) {
        if (success) debugPrint("✅ 后端同步删除成功");
      });
    }
    debugPrint("✅ 已终止请求并清理 UI 记录");
  }

  // --- 删除会话 ---
  Future<void> deleteSession(int sessionId) async {
    try {
      final success = await _repository.deleteSession(sessionId);
      if (success) {
        final newSessions = state.sessions.where((s) => s.sessionId != sessionId).toList();
        state = state.copyWith(
          sessions: newSessions,
          // 如果删的是当前会话，清空对话框
          currentSessionId: state.currentSessionId == sessionId ? null : state.currentSessionId,
          messages: state.currentSessionId == sessionId ? [] : state.messages,
        );
      }
    } catch (e) {
      print("删除会话失败: $e");
    }
  }
}

// 3. Provider 定义
final assistantProvider = StateNotifierProvider<AssistantNotifier, AssistantUIState>((ref) {
  final repository = AssistantRepository(ref.watch(dioClientProvider));
  return AssistantNotifier(repository);
});