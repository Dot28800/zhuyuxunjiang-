import 'dart:convert';
import 'package:flutter/material.dart';

void showSourceViewer(BuildContext context, List<String> sources) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) => Container(
      height: MediaQuery.of(context).size.height * 0.75, // 稍微调高，因为内容变厚了
      decoration: const BoxDecoration(
        color: Color(0xFFF8FAFC),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 12),
          Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(2))),
          const Padding(
            padding: EdgeInsets.all(20),
            child: Text('知识溯源与依据', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              itemCount: sources.length,
              itemBuilder: (context, i) => _buildSourceCard(sources[i]),
            ),
          ),
        ],
      ),
    ),
  );
}

Widget _buildSourceCard(String sourceRaw) {
  Map<String, dynamic>? jsonContent;
  try {
    // 尝试解析是否为富 JSON 格式
    jsonContent = jsonDecode(sourceRaw);
  } catch (e) {
    // 解析失败说明是模式一的纯文本
    jsonContent = null;
  }

  return Container(
    margin: const EdgeInsets.only(bottom: 16),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      boxShadow: [
        BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 10, offset: const Offset(0, 4))
      ],
      border: Border.all(color: Colors.blueAccent.withOpacity(0.1)),
    ),
    child: jsonContent == null
        ? Text(sourceRaw, style: const TextStyle(fontSize: 14, height: 1.6, color: Colors.black87))
        : _buildStructuredContent(jsonContent),
  );
}

Widget _buildStructuredContent(Map<String, dynamic> data) {
  final title = data['title'] ?? "关联工法节点";
  final hierarchy = data['hierarchy'] ?? "";
  final fullText = data['content'] ?? "";
  final List<dynamic> expertTips = data['expert_tips'] ?? [];

  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      // 1. 标题与层级
      Row(
        children: [
          const Icon(Icons.account_tree_outlined, size: 16, color: Colors.blueAccent),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              hierarchy,
              style: TextStyle(fontSize: 12, color: Colors.grey[600], fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      Text(
        title,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black),
      ),
      const Divider(height: 24),

      // 2. 完整正文内容
      const Text(
        "工法详情：",
        style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.blueAccent),
      ),
      const SizedBox(height: 6),
      Text(
        fullText,
        style: const TextStyle(fontSize: 14, height: 1.6, color: Colors.black87),
      ),

      // 3. 专家提醒 (如果有)
      if (expertTips.isNotEmpty) ...[
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.orange[50],
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.orange[100]!),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.lightbulb_outline, size: 16, color: Colors.orange[800]),
                  const SizedBox(width: 6),
                  Text("专家提醒", style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.orange[800])),
                ],
              ),
              const SizedBox(height: 8),
              ...expertTips.map((tip) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text("• ", style: TextStyle(fontWeight: FontWeight.bold)),
                    Expanded(child: Text(tip.toString(), style: TextStyle(fontSize: 13, color: Colors.orange[900]))),
                  ],
                ),
              )),
            ],
          ),
        ),
      ],
    ],
  );
}