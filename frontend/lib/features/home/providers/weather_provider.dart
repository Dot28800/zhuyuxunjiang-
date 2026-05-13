// lib/features/home/providers/weather_provider.dart
import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import '../../../core/api/dio_client.dart';

// 定义气象数据模型
class WeatherData {
  final String temp;
  final String humidity;
  final String windDir;
  final String windScale;
  final String windSpeed;
  final String condition;
  final String advice;
  final String location; // 新增：城市名
  final String coords;   // 新增：经纬度字符串

  WeatherData({
    required this.temp, required this.humidity, required this.windDir,
    required this.windScale, required this.windSpeed, required this.condition,
    required this.advice, required this.location, required this.coords,
  });

  factory WeatherData.fromJson(Map<String, dynamic> json) {
    return WeatherData(
      location: json['location'] ?? "未知地点",
      coords: json['coords'] ?? "0.000, 0.000",
      temp: json['temp'] ?? "--",
      humidity: json['humidity'] ?? "--",
      windDir: json['windDir'] ?? "未知",
      windScale: json['windScale'] ?? "0",
      windSpeed: json['windSpeed'] ?? "0",
      condition: json['condition'] ?? "未知",
      advice: json['advice'] ?? "",
    );
  }
}


final weatherDataProvider = FutureProvider<WeatherData>((ref) async {
  final dioClient = ref.read(dioClientProvider);

  // 1. 权限与定位获取逻辑
  debugPrint('📡 [Weather] 检查定位权限...');
  LocationPermission permission = await Geolocator.checkPermission();

  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission(); // 申请权限
    if (permission == LocationPermission.denied) throw '需要定位权限以提供气象建议';
  }

  debugPrint('📍 [Weather] 正在获取经纬度...');
  Position pos = await Geolocator.getCurrentPosition(
    desiredAccuracy: LocationAccuracy.low,
    timeLimit: const Duration(seconds: 10),
  );

  // 2. 调用后端接口 (完全匹配你的 DioClient 架构)
  debugPrint('🌐 [Weather] 请求后端: /weather/info');
  // AppConfig.baseUrl 已含 /api，所以这里只需 /weather/info
  final response = await dioClient.get<Map<String, dynamic>>(
    '/weather/info',
    queryParameters: {
      'lng': pos.longitude.toString(),
      'lat': pos.latitude.toString(),
    },
    fromJsonT: (json) => json as Map<String, dynamic>,
  );

  if (response.success && response.data != null) {
    // ✅ 直接使用 response.data，不要再加 ['data']
    return WeatherData.fromJson(response.data!);
  } else {
    throw Exception(response.message ?? "气象数据解析失败");
  }
});