// lib/features/home/views/report_screen.dart

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../providers/report_provider.dart';
import '../data/report_repository.dart';
import '../../../core/services/token_storage.dart';
import '../models/report_model.dart';

class ReportScreen extends ConsumerStatefulWidget {
  const ReportScreen({super.key});

  @override
  ConsumerState<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends ConsumerState<ReportScreen> {
  late DateTime _tempDate;
  bool _isManualRefreshing = false; // ✅ 专门用于控制手动点击“重新生成”时的全局转圈

  @override
  void initState() {
    super.initState();
    _tempDate = ref.read(selectedReportDateProvider);
  }

  // ✅ 核心交互：确认查询
  void _handleSearch() {
    ref.read(selectedReportDateProvider.notifier).state = _tempDate;
  }

  // ✅ 核心逻辑：内容不满意时强制重新生成
  Future<void> _handleReGenerate() async {
    setState(() => _isManualRefreshing = true); // 触发前端转圈
    try {
      final storage = ref.read(tokenStorageProvider);
      final userIdStr = await storage.getUserId();
      final userId = int.tryParse(userIdStr ?? "1") ?? 1;
      final dateStr = DateFormat('yyyy-MM-dd').format(_tempDate);

      // 调用后端接口，设置 forceRefresh 为 true
      await ref.read(reportRepositoryProvider).generateDailyReport(
        userId: userId,
        date: dateStr,
        forceRefresh: true,
      );

      // 成功或回滚返回旧版后，通知 Provider 刷新 UI 内容
      ref.invalidate(dailyReportProvider);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("日报已完成重新分析")));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("生成失败，已为您保留当前版本: $e")));
    } finally {
      if (mounted) setState(() => _isManualRefreshing = false); // 停止转圈
    }
  }

  @override
  Widget build(BuildContext context) {
    final reportAsync = ref.watch(dailyReportProvider);

    return Scaffold(
      backgroundColor: const Color(0xFFF3F4F6), // 清新浅灰背景
      appBar: AppBar(
        title: const Text("AI 巡检日报", style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
      ),
      body: Column(
        children: [
          _buildControlPanel(context),
          const Divider(height: 1),
          Expanded(
            child: _isManualRefreshing
                ? _buildFullLoading("AI 正在重新归纳${_tempDate}素材...") // 强制转圈状态
                : reportAsync.when(
              data: (report) => report == null
                  ? _buildEmptyState(context, _tempDate)
                  : _buildReportContent(context, ref, report),
              loading: () => _buildFullLoading("正在获取最新报告..."),
              error: (err, stack) => Center(child: Text("加载失败: $err")),
            ),
          ),
        ],
      ),
      floatingActionButton: reportAsync.maybeWhen(
        data: (report) => report != null
            ? FloatingActionButton.extended(
          onPressed: () => _handleExport(context, ref, report),
          label: const Text("分享导出"),
          icon: const Icon(Icons.share_rounded),
          backgroundColor: Colors.blueAccent,
        )
            : null,
        orElse: () => null,
      ),
    );
  }

  Widget _buildFullLoading(String tip) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const CircularProgressIndicator(strokeWidth: 3),
          const SizedBox(height: 20),
          Text(tip, style: const TextStyle(color: Colors.grey)),
        ],
      ),
    );
  }

  Widget _buildControlPanel(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      color: Colors.white,
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _tempDate,
                  firstDate: DateTime(2023),
                  lastDate: DateTime.now(),
                  locale: const Locale('zh', 'CN'),
                );
                if (picked != null) setState(() => _tempDate = picked);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.blue.shade100),
                  borderRadius: BorderRadius.circular(8),
                  color: Colors.blue.shade50.withOpacity(0.3),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.calendar_today, size: 18, color: Colors.blue),
                    const SizedBox(width: 12),
                    Text(DateFormat('yyyy-MM-dd').format(_tempDate),
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    const Spacer(),
                    const Icon(Icons.arrow_drop_down, color: Colors.blue),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          ElevatedButton(
            onPressed: _handleSearch,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.blue,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: const Text("确认日期"),
          ),
        ],
      ),
    );
  }

  Widget _buildReportContent(BuildContext context, WidgetRef ref, ReportData report) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: Column(
        children: [
          // 信息汇总栏
          _buildSummaryHeader(report),
          const SizedBox(height: 20),
          // ✅ 模拟白纸容器：清新风格
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24), // 👈 充足边距解决文字贴边
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 12, offset: const Offset(0, 4)),
              ],
            ),
            child: MarkdownBody(
              data: report.content,
              selectable: true,
              styleSheet: MarkdownStyleSheet(
                h2: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.blue, height: 2),
                p: const TextStyle(fontSize: 15, height: 1.7, color: Color(0xFF374151)),
                listBullet: const TextStyle(color: Colors.blueAccent),
              ),
            ),
          ),
          const SizedBox(height: 20),
          // ✅ 恢复重新生成按钮，放在纸张下方
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _handleReGenerate,
              icon: const Icon(Icons.auto_awesome_rounded, size: 18),
              label: const Text("结果不满意？尝试重新分析生成"),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
                side: BorderSide(color: Colors.blue.shade200),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
          const SizedBox(height: 100),
        ],
      ),
    );
  }

  Widget _buildSummaryHeader(ReportData report) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.blue.withOpacity(0.1)),
      ),
      child: Row(
        children: [
          const Icon(Icons.description_outlined, color: Colors.blue, size: 32),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(report.title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                Text("基于当日 ${report.messageCount} 条对话汇总 \n更新于 ${report.updatedAt}",
                    style: const TextStyle(fontSize: 11, color: Colors.grey)),
              ],
            ),
          )
        ],
      ),
    );
  }

  // 其他组件保持（_buildEmptyState, _handleExport）...
  Widget _buildEmptyState(BuildContext context, DateTime date) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.history_edu_rounded, size: 80, color: Colors.grey.shade300),
          const SizedBox(height: 16),
          Text("${DateFormat('yyyy-MM-dd').format(date)} 暂无巡检对话记录",
              style: const TextStyle(color: Colors.grey, fontSize: 16)),
        ],
      ),
    );
  }

  Future<void> _handleExport(BuildContext context, WidgetRef ref, ReportData report) async {
    try {
      final directory = await getTemporaryDirectory();
      final String reportDateStr = DateFormat('yyyyMMdd').format(_tempDate);
      final String fileTimestamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
      final fileName = "${reportDateStr}_${fileTimestamp}_巡检日报.md";

      final file = File('${directory.path}/$fileName');
      // 组装完整的 MD 内容
      final fullMd = "# ${report.title}\n\n"
          "> 报告日期：${DateFormat('yyyy-MM-dd').format(_tempDate)}\n"
          "> 生成时间：${DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now())}\n"
          "> 消息依据：基于当日 ${report.messageCount} 条记录分析\n\n"
          "${report.content}";

      await file.writeAsString(fullMd);

      if (!context.mounted) return;

      // ✅ 调用分享并获取结果
      final result = await Share.shareXFiles(
          [XFile(file.path)],
          text: '筑语巡匠 - $reportDateStr 巡检日报'
      );

      // ✅ 如果用户完成了分享动作（或至少关闭了分享窗口）
      if (result.status == ShareResultStatus.success || result.status == ShareResultStatus.dismissed) {
        if (!context.mounted) return;
        _showPostShareDialog(context);
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("导出失败: $e")));
      }
    }
  }

  // ✅ 新增：分享后的选择弹窗
  void _showPostShareDialog(BuildContext context) {
    showDialog(
      context: context,
      barrierDismissible: false, // 强制用户选择
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.check_circle, color: Colors.green),
            SizedBox(width: 8),
            Text("导出完成"),
          ],
        ),
        content: const Text("巡检日报已成功导出。您现在想做什么？"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context), // 留在当前页
            child: const Text("留在报告页"),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context); // 关弹窗
              Navigator.pop(context); // 返回上一页（工具箱）
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.blue),
            child: const Text("返回工具箱"),
          ),
        ],
      ),
    );
  }
}