import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:intl/intl.dart';
import '../../../core/services/token_storage.dart';
import '../data/report_repository.dart';
import '../models/report_model.dart';
import '../../auth/notifiers/auth_notifier.dart';

// 1. 管理选中的日期，UI 改变它，报告就会自动刷新
final selectedReportDateProvider = StateProvider<DateTime>((ref) => DateTime.now());

// 2. 自动拉取报告的 Provider
final dailyReportProvider = FutureProvider<ReportData?>((ref) async {
  // 监听日期
  final selectedDate = ref.watch(selectedReportDateProvider);
  final dateStr = DateFormat('yyyy-MM-dd').format(selectedDate);

  // 监听认证状态
  final authStatus = ref.watch(authNotifierProvider);
  if (authStatus.value != AuthStatus.authenticated) return null;

  // 获取 UserId
  final storage = ref.read(tokenStorageProvider);
  final userIdStr = await storage.getUserId();
  if (userIdStr == null) return null;
  final userId = int.tryParse(userIdStr);

  if (userId != null) {
    return ref.read(reportRepositoryProvider).generateDailyReport(
      userId: userId,
      date: dateStr,
      forceRefresh: false,
    );
  }
  return null;
});