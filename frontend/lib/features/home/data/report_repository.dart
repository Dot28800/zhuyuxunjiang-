import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api/dio_client.dart';
import '../models/report_model.dart';

final reportRepositoryProvider = Provider<ReportRepository>((ref) {
  final dioClient = ref.read(dioClientProvider);
  return ReportRepository(dioClient);
});

class ReportRepository {
  final DioClient _dioClient;
  ReportRepository(this._dioClient);

  Future<ReportData?> generateDailyReport({
    required int userId,
    required String date,
    bool forceRefresh = false,
  }) async {
    // 这里使用普通 post，因为后端是通过 request.json 获取参数的
    final response = await _dioClient.post<Map<String, dynamic>>(
      '/assistant/report/generate',
      data: {
        'user_id': userId,
        'date': date,
        'force_refresh': forceRefresh,
      },
      fromJsonT: (json) => json as Map<String, dynamic>,
    );

    if (response.success && response.data != null) {
      return ReportData.fromJson(response.data!);
    }
    return null; // 代表当天无数据
  }
}