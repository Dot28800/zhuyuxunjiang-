import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../views/tool_screen.dart'; // 引用对应的 enum
enum ToolMode { level, compass, weather,noise,report }
final toolSubModeProvider = StateProvider<ToolMode>((ref) => ToolMode.level);
final currentNoiseProvider = StateProvider<double>((ref) => 0.0);