// lib/features/home/providers/theme_provider.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../core/services/token_storage.dart';

/// 单个主题选项的数据结构
class AppThemeOption {
  final String label;   // 显示名称
  final Color seed;     // colorSchemeSeed，驱动 Material3 整套配色

  const AppThemeOption({required this.label, required this.seed});
}

class ThemeIndexNotifier extends StateNotifier<int> {
  final TokenStorage _storage;

  ThemeIndexNotifier(this._storage) : super(0) {
    _loadTheme(); // 初始化时从本地加载
  }

  // 从本地存储恢复
  Future<void> _loadTheme() async {
    final savedIndex = await _storage.getThemeIndex();
    if (savedIndex != null && savedIndex < kThemeOptions.length) {
      state = savedIndex;
    }
  }

  // 修改主题并同步到本地
  void setTheme(int index) {
    state = index;
    _storage.saveThemeIndex(index);
  }
}
/// 预设主题列表（顺序即 index）
const List<AppThemeOption> kThemeOptions = [
  AppThemeOption(label: '默认紫色', seed: Color(0xFF6750A4)),  // M3 官方默认紫
  AppThemeOption(label: '淡蓝色',   seed: Color(0xFF1976D2)),
  AppThemeOption(label: '淡绿色',   seed: Color(0xFF2E7D32)),
  AppThemeOption(label: '浅黄色',   seed: Color(0xFFF9A825)),
  AppThemeOption(label: '橙色',     seed: Color(0xFFE64A19)),
  AppThemeOption(label: '玫瑰红',   seed: Color(0xFFC2185B)),
];

/// 当前选中的主题 index（默认 0 = 紫色）
/// 放在顶层，main.dart 的 MyApp 和 HomeScreen 都可以 watch/read
final themeIndexProvider = StateNotifierProvider<ThemeIndexNotifier, int>((ref) {
  final storage = ref.watch(tokenStorageProvider);
  return ThemeIndexNotifier(storage);
});

/// 当前 ThemeData，供 main.dart 的 MaterialApp 直接使用
final appThemeProvider = Provider<ThemeData>((ref) {
  final idx = ref.watch(themeIndexProvider);
  final option = kThemeOptions[idx];
  return ThemeData(
    useMaterial3: true,
    colorSchemeSeed: option.seed,       // 替换原来的 primarySwatch
    visualDensity: VisualDensity.adaptivePlatformDensity,
  );
});