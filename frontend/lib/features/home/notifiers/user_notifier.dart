import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api/dio_client.dart';
import '../../../core/services/token_storage.dart';
import '../data/user_repository.dart';
import '../models/user.dart';
import 'package:flutter/foundation.dart';

class UserNotifier extends AsyncNotifier<User?> {
  // 【修复】移除 late final，改为普通字段
  UserRepository? _userRepository;
  TokenStorage? _tokenStorage;

  @override
  Future<User?> build() async {
    debugPrint('>>> [UserNotifier] 开始构建...');
    // 【修复】每次 build 时重新创建实例
    _userRepository = UserRepository(ref.watch(dioClientProvider));
    _tokenStorage = TokenStorage();
    return _loadUser();
  }

  Future<User?> _loadUser() async {
    debugPrint('>>> [UserNotifier] 开始加载用户信息...');

    // 【修复】添加空值检查
    final tokenStorage = _tokenStorage;
    final userRepository = _userRepository;

    if (tokenStorage == null || userRepository == null) {
      debugPrint('>>> [UserNotifier] 初始化未完成');
      return null;
    }

    // 步骤 1：检查 Token
    final token = await tokenStorage.getToken();
    debugPrint('>>> [UserNotifier] Token 状态：${token != null ? "存在 (${token.substring(0, 20)}...)" : "null"}');

    if (token == null) {
      debugPrint('>>> [UserNotifier] 未找到 Token，返回 null');
      return null;
    }

    // 步骤 2：调用 /me 接口
    try {
      debugPrint('>>> [UserNotifier] 调用 /me 接口...');
      final user = await userRepository.getCurrentUser();
      debugPrint('>>> [UserNotifier] 成功！用户 ID: ${user.id}, 用户名：${user.username}');
      return user;
    } catch (e, stack) {
      debugPrint('>>> [UserNotifier] 失败：$e');
      debugPrint('>>> [UserNotifier] 堆栈：$stack');
      return null;
    }
  }

  Future<void> changePassword(String oldPassword, String newPassword) async {
    // 修改密码通常不需要进入全局 loading 状态，除非你想让整个页面转圈
    // 我们直接调用 repository
    final userRepository = _userRepository;
    if (userRepository == null) {
      throw Exception('UserRepository 未初始化');
    }
    await userRepository.changePassword(oldPassword, newPassword);
  }

  Future<void> updateUsername(String username) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final userRepository = _userRepository;
      if (userRepository == null) {
        throw Exception('UserRepository 未初始化');
      }
      final updatedUser = await userRepository.updateUsername(username);
      return updatedUser;
    });
  }

  Future<void> updateAvatar(String imagePath) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final userRepository = _userRepository;
      if (userRepository == null) {
        throw Exception('UserRepository 未初始化');
      }
      final updatedUser = await userRepository.updateAvatar(imagePath);
      return updatedUser;
    });
  }

  Future<void> changePhone(String newPhone, String code) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final userRepository = _userRepository;
      if (userRepository == null) {
        throw Exception('UserRepository 未初始化');
      }
      final updatedUser = await userRepository.verifyAndChangePhone(newPhone, code);
      return updatedUser;
    });
  }

  Future<void> requestChangePhoneCode(String phone) async {
    final userRepository = _userRepository;
    if (userRepository == null) {
      throw Exception('UserRepository 未初始化');
    }
    await userRepository.requestChangePhoneCode(phone);
  }

  void refresh() {
    debugPrint('>>> [UserNotifier] 手动刷新...');
    ref.invalidateSelf();
  }
}

final userNotifierProvider = AsyncNotifierProvider<UserNotifier, User?>(() => UserNotifier());