// lib/features/home/providers/torch_provider.dart
import 'package:flutter_riverpod/legacy.dart';

// 定义全局手电筒状态
final torchProvider = StateProvider<bool>((ref) => false);