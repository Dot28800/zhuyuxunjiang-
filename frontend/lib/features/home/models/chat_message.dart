// lib/features/home/models/chat_message.dart

import '../../../core/config/app_config.dart';

class ChatMessage {
  final int? msgId;        // 对应后端 ChatMessage.msg_id
  final String role;       // 'user' 或 'assistant'
  final String content;    // 消息文本内容
  final List<String> sources; // 对应后端的 search_sources (参考资料)
  final String? inputImageUrl;  // 对应后端的 input_image_url (如果是识图模式)
  final String? outputImageUrl;
  final DateTime timestamp; // 对应后端的 created_at

  ChatMessage({
    this.msgId,
    required this.role,
    required this.content,
    this.sources = const [],
    this.inputImageUrl,
    this.outputImageUrl,
    required this.timestamp,
  });

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    // 处理 sources：如果后端返回的是对象列表，我们需要提取其中的文本内容
    final dynamic rawSources = json['sources'];
    List<String> parsedSources = [];
    String? inputImage = json['input_image_url'];

    if (inputImage != null && inputImage.trim().isNotEmpty) {
      // 💡 关键：如果后端返回的是文件名，且不带 http，则手动拼接
      if (!inputImage.startsWith('http')) {
        // 这里的路径需要对应你后端存放上传图片的静态目录
        // 假设是 AppConfig.assetRootUrl + /assets/uploads/
        inputImage = "${AppConfig.assetRootUrl}/assets/uploads/$inputImage";
      }
    } else {
      inputImage = null;
    }

    String? outputImage = json['output_image_url'];
    if (outputImage != null && outputImage.trim().isNotEmpty) {
      outputImage =
      "${AppConfig.assetRootUrl}/assets/images/${outputImage.trim()}";
      print("重置输出路径成功\n");
    } else {
      outputImage = null;
    }

    if (rawSources != null) {
      if (rawSources is List) {
        // 如果是列表（新数据），正常转换
        parsedSources = rawSources.map((e) => e.toString()).toList();
      } else if (rawSources is String && rawSources.isNotEmpty) {
        // 如果是字符串（旧的脏数据），按分号拆分
        parsedSources = rawSources.split("; ").where((s) => s.isNotEmpty).toList();
      }
    }
    /*print("===== fromJson 解析 =====");
    print("input_image_url 原始值: ${json['input_image_url']}");
    print("output_image_url 原始值: ${json['output_image_url']}");
    print("解析后 inputImageUrl: $inputImage");
    print("解析后 outputImageUrl: $outputImage");*/
    return ChatMessage(
      msgId: json['msg_id'] as int?,
      role: json['role'] as String,
      content: json['content'] as String? ?? json['answer'] as String? ?? "", // 兼容 answer 键名
      sources: parsedSources,
      inputImageUrl: inputImage,
      outputImageUrl: outputImage,
      timestamp: json['timestamp'] != null
          ? DateTime.parse(json['timestamp'])
          : DateTime.now(),
    );
  }

  // 辅助方法：判断是否是 AI 发的消息，方便 UI 渲染不同头像
  bool get isAssistant => role == 'assistant';

  // 辅助方法：判断是否有参考来源，方便显示“查看依据”按钮
  bool get hasSources => sources.isNotEmpty;

  ChatMessage copyWith({
    int? msgId,
    String? role,
    String? content,
    List<String>? sources,
    String? inputImageUrl, // 👈 必须在这里定义这个参数
    String? outputImageUrl,
    DateTime? timestamp,
  }) {
    return ChatMessage(
      msgId: msgId ?? this.msgId,
      role: role ?? this.role,
      content: content ?? this.content,
      sources: sources ?? this.sources,
      inputImageUrl: inputImageUrl?? this.inputImageUrl,
      outputImageUrl: outputImageUrl?? this.outputImageUrl,
      timestamp: timestamp ?? this.timestamp,
    );
  }

}