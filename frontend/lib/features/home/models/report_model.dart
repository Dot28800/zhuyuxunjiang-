import 'package:flutter/cupertino.dart';

class ReportData {
  final int reportId;
  final String title;
  final String content;
  final String? summary;
  final int messageCount;
  final String updatedAt;
  final String reportDate;

  ReportData({
    required this.reportId,
    required this.title,
    required this.content,
    this.summary,
    required this.messageCount,
    required this.updatedAt,
    required this.reportDate,
  });

  factory ReportData.fromJson(Map<String, dynamic> json) {
    // 🔍 增加这一行，打印原始 JSON 内容，查看 key 是否真的叫 'message_count'
    debugPrint("🔍 [ReportModel] 收到原始 JSON 数据: $json");

    final count = json['message_count'];
    debugPrint("📊 [ReportModel] 解析到的 message_count 值: $count (类型: ${count.runtimeType})");

    return ReportData(
      reportId: json['report_id'] ?? 0,
      title: json['title'] ?? "",
      content: json['content'] ?? "",
      summary: json['summary'],
      // 如果后端返回的是字符串类型的数字，这里加上 tryParse 兼容
      messageCount: json['message_count'] ?? 0,
      updatedAt: json['updated_at'] ?? "",
      reportDate: json['report_date'] ?? "",
    );
  }
}