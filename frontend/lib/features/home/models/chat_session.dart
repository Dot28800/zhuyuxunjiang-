// lib/features/home/models/chat_session.dart

class ChatSession {
  final int sessionId;   // 对应后端 ChatSession.session_id
  final String title;     // 对应后端 ChatSession.title
  final String mode;      // 对应后端 ChatSession.mode (规范/流程等)
  final DateTime createdAt; // 对应后端 ChatSession.created_at

  ChatSession({
    required this.sessionId,
    required this.title,
    required this.mode,
    required this.createdAt,
  });

  factory ChatSession.fromJson(Map<String, dynamic> json) {
    return ChatSession(
      // 这里的键名必须与后端 routes.py 中 list_sessions 返回的键名一致
      sessionId: json['session_id'] as int,
      title: json['title'] as String? ?? '新会话',
      mode: json['mode'] as String? ?? 'normative',
      // 解析后端传来的时间字符串
      createdAt: DateTime.parse(json['created_at']),
    );
  }
}