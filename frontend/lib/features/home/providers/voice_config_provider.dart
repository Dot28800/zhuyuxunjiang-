import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:state_notifier/state_notifier.dart';
class VoiceConfig {
  final double vadThreshold;
  final double silenceThreshold;
  final int vadTriggerFrames;
  final int silenceStopFrames;
  // 新增：最短/最长录音时间（单位：秒，精度0.1s）
  final double minRecordTime;  // 1.0 - 3.0 秒
  final double maxRecordTime;  // 3.0 - 5.0 秒

  VoiceConfig({
    this.vadThreshold = -35.0,
    this.silenceThreshold = -45.0,
    this.vadTriggerFrames = 5,
    this.silenceStopFrames = 10,
    this.minRecordTime = 2.0,  // 默认最短2秒
    this.maxRecordTime = 4.0,  // 默认最长4秒
  });

  // 更新 toJson
  Map<String, dynamic> toJson() => {
    'vadThreshold': vadThreshold,
    'silenceThreshold': silenceThreshold,
    'vadTriggerFrames': vadTriggerFrames,
    'silenceStopFrames': silenceStopFrames,
    'minRecordTime': minRecordTime,
    'maxRecordTime': maxRecordTime,
  };

  // 更新 fromJson
  factory VoiceConfig.fromJson(Map<String, dynamic> json) {
    return VoiceConfig(
      vadThreshold: json['vadThreshold'] ?? -20.0,
      silenceThreshold: json['silenceThreshold'] ?? -45.0,
      vadTriggerFrames: json['vadTriggerFrames'] ?? 5,
      silenceStopFrames: json['silenceStopFrames'] ?? 10,
      minRecordTime: json['minRecordTime'] ?? 2.0,
      maxRecordTime: json['maxRecordTime'] ?? 4.0,
    );
  }

  // 更新 copyWith
  VoiceConfig copyWith({
    double? vadThreshold,
    double? silenceThreshold,
    int? vadTriggerFrames,
    int? silenceStopFrames,
    double? minRecordTime,  // 新增
    double? maxRecordTime,  // 新增
  }) {
    return VoiceConfig(
      vadThreshold: vadThreshold ?? this.vadThreshold,
      silenceThreshold: silenceThreshold ?? this.silenceThreshold,
      vadTriggerFrames: vadTriggerFrames ?? this.vadTriggerFrames,
      silenceStopFrames: silenceStopFrames ?? this.silenceStopFrames,
      minRecordTime: minRecordTime ?? this.minRecordTime,
      maxRecordTime: maxRecordTime ?? this.maxRecordTime,
    );
  }
}


// 核心：带持久化功能的 Notifier
class VoiceConfigNotifier extends StateNotifier<VoiceConfig> {
  final _storage = const FlutterSecureStorage();
  final _storageKey = 'user_voice_settings';

  VoiceConfigNotifier() : super(VoiceConfig()) {
    _loadSettings(); // 初始化时自动加载
  }

  // 从磁盘读取
  Future<void> _loadSettings() async {
    try {
      final jsonString = await _storage.read(key: _storageKey);
      if (jsonString != null) {
        state = VoiceConfig.fromJson(jsonDecode(jsonString));
      }
    } catch (e) {
      print("加载语音配置失败: $e");
    }
  }

  // 更新并保存
  Future<void> updateConfig({
    double? vad,
    double? silence,
    int? frames,
    int? silenceStopFrames,
    double? minRecordTime,  // 新增
    double? maxRecordTime,  // 新增
  }) async {
    final newState = state.copyWith(
      vadThreshold: vad,
      silenceThreshold: silence,
      vadTriggerFrames: frames,
      silenceStopFrames: silenceStopFrames,
      minRecordTime: minRecordTime,
      maxRecordTime: maxRecordTime,
    );
    state = newState;
    await _storage.write(key: _storageKey, value: jsonEncode(newState.toJson()));
  }
}

// 定义 Provider
final voiceConfigProvider = StateNotifierProvider<VoiceConfigNotifier, VoiceConfig>((ref) {
  return VoiceConfigNotifier();
});