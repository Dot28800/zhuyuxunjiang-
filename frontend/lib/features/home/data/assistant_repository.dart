import 'dart:convert'; // 必须
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../../../core/api/dio_client.dart';
import '../models/chat_session.dart';
import '../models/chat_message.dart';

class AssistantRepository {
  final DioClient _dioClient;
  CancelToken? _currentCancelToken;
  AssistantRepository(this._dioClient);
  static const String pathNormative = '/assistant/chat/normative';
  static const String pathRelational = '/assistant/chat/process'; // 模式二：关联工法接口
  static const String pathVision='/assistant/chat/vision';
  static const String pathAuto = '/assistant/chat/auto'; // 预留智能判断

  // 2. 建立哈希映射表 (模式名 -> 路径)
  static const Map<String, String> modePathMap = {
    '规范标准': pathNormative,
    '流程关联': pathRelational,
    '识图鉴别': pathVision,
    '智能判断': pathAuto,
  };
  void _log(String tag, String message) {
    debugPrint('🚀 [AssistantRepo] [$tag] -> $message');
  }

  // --- 1-3 及 5 方法完全保留原样 ---
  Future<int> createSession(int userId) async {
    final response = await _dioClient.post<Map<String, dynamic>>(
      '/assistant/sessions/new',
      data: {'user_id': userId},
      fromJsonT: (json) => json as Map<String, dynamic>,
    );
    if (response.success && response.data != null) {
      return response.data!['session_id'] as int;
    }
    throw Exception('创建会话失败: ${response.message}');
  }

  Future<List<ChatSession>> getSessions(int userId) async {
    final response = await _dioClient.post<List<dynamic>>(
      '/assistant/sessions/display',
      data: {'user_id': userId},
      fromJsonT: (json) => json as List<dynamic>,
    );
    if (response.success && response.data != null) {
      return response.data!.map((s) => ChatSession.fromJson(s as Map<String, dynamic>)).toList();
    }
    return [];
  }

  Future<List<ChatMessage>> getChatHistory(int sessionId) async {
    final response = await _dioClient.post<List<dynamic>>(
      '/assistant/history/show_chats',
      data: {'session_id': sessionId},
      fromJsonT: (json) => json as List<dynamic>,
    );
    print("===== 原始历史接口返回 =====");
    print(response.data);
    if (response.success && response.data != null) {
      return response.data!.map((m) => ChatMessage.fromJson(m as Map<String, dynamic>)).toList();
    }
    return [];
  }

  // --- 4. 修改后的原 sendMessage (保留非流式逻辑) ---
  // --- 新增：流式输出接口 ---
  Stream<Map<String, dynamic>> sendMessageStream({
    required int sessionId,
    required String message,
    required Map<String, dynamic> llmConfig,
    required String mode, // ✅ 新增参数：当前选择的模式 (如: '规范标准' 或 '流程关联')
  }) async* {
    try {
      // ✅ 逻辑：根据模式决定请求的后端路由
      cancelCurrentRequest();
      _currentCancelToken = CancelToken();
      final String requestPath = modePathMap[mode] ?? pathAuto;

      _log('StreamRequest', 'Mode: $mode -> Calling: $requestPath');

      final response = await _dioClient.postStream(
        requestPath,
        data: {
          'session_id': sessionId,
          'message': message,
          ...llmConfig,
          'app_mode': mode, // 将模式也传给后端，方便后端做逻辑记录
          'stream': true,
        },
        cancelToken: _currentCancelToken,
      );

      // 保持原有的数据转换逻辑
      yield* response.data!.stream
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .where((line) => line.trim().isNotEmpty)
          .map((line) {
        try {
          return jsonDecode(line) as Map<String, dynamic>;
        } catch (e) {
          _log('JSONDecodeError', 'Line: $line, Error: $e');
          return {};
        }
      })
          .where((e) => e.isNotEmpty)
          .cast<Map<String, dynamic>>();
    } catch (e) {
      if (e is DioException && CancelToken.isCancel(e)) {
        debugPrint("✅ 业务层捕获：请求已成功取消");
        yield {"type": "info", "content": "已停止回答"};
      } else {
        // 2. 其他真正的错误再往上抛
        _log('StreamError', e.toString());
        rethrow;
      }
    }
  }

  void cancelCurrentRequest() {

    if (_currentCancelToken != null && !_currentCancelToken!.isCancelled) {
      _currentCancelToken!.cancel("用户取消了对话");
      _currentCancelToken = null; // 重置
    }
  }

  Future<bool> deleteLastMessage(int sessionId) async {
    try {
      final response = await _dioClient.post<Map<String, dynamic>>(
        '/assistant/chat/delete_last',
        data: {'session_id': sessionId},
        fromJsonT: (json) => json as Map<String, dynamic>,
      );

      // 根据后端返回的字段判断，你的 routes.py 返回的是 {"success": True}
      return response.success == true;
    } catch (e) {
      debugPrint("❌ 删除后端消息失败: $e");
      return false;
    }
  }

  Stream<Map<String, dynamic>> sendAutoStreamMessage({
    required int sessionId,
    required String message,
    String? imagePath, // 可选：auto 模式可以不带图
    required Map<String, dynamic> llmConfig,
  }) async* {
    try {
      cancelCurrentRequest();
      _currentCancelToken = CancelToken();
      _log('AutoStreamRequest', 'Session: $sessionId, HasImage: ${imagePath != null}');

      // 1. 构造 FormData (因为 auto 模式支持图片，必须用 multipart)
      final Map<String, dynamic> map = {
        'session_id': sessionId,
        'message': message,
        ...llmConfig,
        'stream': true,
      };

      if (imagePath != null && imagePath.isNotEmpty) {
        map['image'] = await MultipartFile.fromFile(
          imagePath,
          filename: imagePath.split('/').last,
        );
      }

      final formData = FormData.fromMap(map);

      // 2. 调用支持文件的流式接口
      final response = await _dioClient.postStreamWithFile(
        pathAuto, // 对应你定义的 '/assistant/chat/auto'
        data: formData,
        cancelToken: _currentCancelToken,
      );

      // 3. 解析流 (复用你现有的解析逻辑)
      yield* response.data!.stream
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .where((line) => line.trim().isNotEmpty)
          .map((line) {
        try {
          return jsonDecode(line) as Map<String, dynamic>;
        } catch (e) {
          _log('JSONDecodeError', 'Line: $line, Error: $e');
          return {};
        }
      })
          .where((e) => e.isNotEmpty)
          .cast<Map<String, dynamic>>();

    } catch (e) {
      if (e is DioException && CancelToken.isCancel(e)) {
        debugPrint("✅ 业务层捕获：请求已成功取消");
        yield {"type": "info", "content": "已停止回答"};
      } else {
        // 2. 其他真正的错误再往上抛
        _log('StreamError', e.toString());
        rethrow;
      }
    }
  }

  Stream<Map<String, dynamic>> sendVisionStreamMessage({
    required int sessionId,
    required String message,
    required String imagePath, // 外部传入的本地图片路径
    required Map<String, dynamic> llmConfig,
  }) async* {
    try {
      cancelCurrentRequest();
      _currentCancelToken = CancelToken();
      _log('VisionStreamRequest', 'Session: $sessionId, Image: $imagePath');

      // 2. 构造 FormData
      // 注意：这里的 key 'image' 必须与后端 request.files['image'] 保持一致
      // 这里的 key 'message' 和 'session_id' 必须与后端 request.form 保持一致
      final formData = FormData.fromMap({
        'session_id': sessionId,
        'message': message,
        'image': await MultipartFile.fromFile(
          imagePath,
          filename: imagePath.split('/').last, // 提取文件名
        ),
        ...llmConfig, // 展开模型配置参数（model, temperature等）
        'stream': true,
      });

      // 3. 调用 DioClient 新增的 postStreamWithFile 方法
      final response = await _dioClient.postStreamWithFile(
        pathVision,
        data: formData,
        cancelToken: _currentCancelToken,
      );

      // 4. 复用你原有的流解析逻辑
      yield* response.data!.stream
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .where((line) => line.trim().isNotEmpty)
          .map((line) {
        try {
          return jsonDecode(line) as Map<String, dynamic>;
        } catch (e) {
          _log('JSONDecodeError', 'Line: $line, Error: $e');
          return {};
        }
      })
          .where((e) => e.isNotEmpty)
          .cast<Map<String, dynamic>>();

    } catch (e) {
      if (e is DioException && CancelToken.isCancel(e)) {
        debugPrint("✅ 业务层捕获：请求已成功取消");
        yield {"type": "info", "content": "已停止回答"};
      } else {
        // 2. 其他真正的错误再往上抛
        _log('StreamError', e.toString());
        rethrow;
      }
    }
  }

  Future<bool> deleteSession(int sessionId) async {
    final response = await _dioClient.post<Map<String, dynamic>>(
      '/assistant/sessions/delete',
      data: {'session_id': sessionId},
      fromJsonT: (json) => json as Map<String, dynamic>,
    );
    return response.success;
  }
}