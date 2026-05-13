import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:state_notifier/state_notifier.dart';

// 背景模型
class BackgroundConfig {
  final String path;    // 图片路径，为空则代表不使用背景图
  final double opacity; // 蒙层透明度

  BackgroundConfig({this.path = '', this.opacity = 0.8});

  BackgroundConfig copyWith({String? path, double? opacity}) {
    return BackgroundConfig(
      path: path ?? this.path,
      opacity: opacity ?? this.opacity,
    );
  }
}

// 预设图片列表
final List<Map<String, String>> bgOptions = [
  {'label': '默认主题', 'path': ''},
  {'label': '晴天白日', 'path': 'assets/images/login_bg.png'},
  {'label': '残阳如血', 'path': 'assets/images/register_bg.png'},
  {'label': '空天之下', 'path': 'assets/images/forgetpwd_bg.png'},
];

// ── 持久化 Notifier ──────────────────────────────────────
class BackgroundNotifier extends StateNotifier<BackgroundConfig> {
  static const _storage = FlutterSecureStorage();
  static const _keyPath    = 'bg_path';
  static const _keyOpacity = 'bg_opacity';

  BackgroundNotifier() : super(BackgroundConfig()) {
    _load(); // 构造时立即从存储读取
  }

  Future<void> _load() async {
    final path    = await _storage.read(key: _keyPath)    ?? '';
    final opacity = double.tryParse(
        await _storage.read(key: _keyOpacity) ?? '') ?? 0.8;
    state = BackgroundConfig(path: path, opacity: opacity);
  }

  Future<void> setPath(String path) async {
    await _storage.write(key: _keyPath, value: path);
    state = state.copyWith(path: path);
  }

  Future<void> setOpacity(double opacity) async {
    await _storage.write(key: _keyOpacity, value: opacity.toString());
    state = state.copyWith(opacity: opacity);
  }
}

// 全局 Provider（替换原来的 StateProvider）
final backgroundProvider =
StateNotifierProvider<BackgroundNotifier, BackgroundConfig>(
      (ref) => BackgroundNotifier(),
);