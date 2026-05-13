import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../home/providers/assistant_provider.dart';
import '../data/auth_repository.dart';
import '../../home/notifiers/user_notifier.dart';  // ← 新增导入
import 'package:flutter/foundation.dart';

enum AuthStatus { authenticated, unauthenticated, unknown }

class AuthNotifier extends AsyncNotifier<AuthStatus> {
  late final AuthRepository _authRepository;

  @override
  Future<AuthStatus> build() async {
    debugPrint('>>> [AuthNotifier] 开始构建...');
    _authRepository = AuthRepository();

    try {
      debugPrint('>>> [AuthNotifier] 正在尝试读取 Token (限时 2 秒)...');

      final token = await _authRepository.getToken().timeout(
        const Duration(seconds: 2),
        onTimeout: () {
          debugPrint('>>> [警告] Token 读取超时，可能环境不兼容，跳过读取');
          return null;
        },
      );

      debugPrint('>>> [AuthNotifier] Token 最终结果：$token');
      return token != null
          ? AuthStatus.authenticated
          : AuthStatus.unauthenticated;
    } catch (e) {
      debugPrint('>>> [AuthNotifier] 读取出错：$e');
      return AuthStatus.unauthenticated;
    }
  }

  Future<void> loginWithPassword(String phone, String password) async {
    state = const AsyncValue.loading();
    try {
      await _authRepository.loginWithPassword(phone, password);
      state = const AsyncValue.data(AuthStatus.authenticated);
      debugPrint('>>> [状态更新] 密码登录成功，已切换至 authenticated');
      // 【新增】登录后刷新 user_notifier
      ref.invalidate(userNotifierProvider);
    } catch (e) {
      state = AsyncValue.error(e, StackTrace.current);
    }
  }

  Future<void> loginWithCode(String phone, String code) async {
    state = const AsyncValue.loading();
    try {
      await _authRepository.loginWithCode(phone, code);
      state = const AsyncValue.data(AuthStatus.authenticated);
      debugPrint('>>> [状态更新] 验证码登录成功，已切换至 authenticated');
      // 【新增】登录后刷新 user_notifier
      ref.invalidate(userNotifierProvider);
    } catch (e) {
      state = AsyncValue.error(e, StackTrace.current);
    }
  }

  Future<void> register({
    required String phone,
    required String password,
    required String code,
  }) async {
    state = const AsyncValue.loading();
    try {
      await _authRepository.register(
        phone: phone,
        password: password,
        code: code,
      );
      state = const AsyncValue.data(AuthStatus.authenticated);
      debugPrint('>>> [状态更新] 注册成功，已自动切换至 authenticated');
      // 【新增】注册后刷新 user_notifier
      ref.invalidate(userNotifierProvider);
    } catch (e) {
      state = AsyncValue.error(e, StackTrace.current);
    }
  }

  Future<void> resetPassword({
    required String phone,
    required String password,
    required String code,
  }) async {
    state = const AsyncValue.loading();
    try {
      await _authRepository.resetPassword(
        phone: phone,
        password: password,
        code: code,
      );
      state = const AsyncValue.data(AuthStatus.unauthenticated);
      debugPrint('>>> [状态更新] 密码重置成功');
    } catch (e) {
      state = AsyncValue.error(e, StackTrace.current);
    }
  }

  Future<void> requestSmsCode(String phone) async {
    try {
      await _authRepository.requestSmsCode(phone);
    } catch (e) {
      rethrow;
    }
  }

  Future<void> logout() async {
    state = const AsyncValue.loading();
    try {
      await _authRepository.logout();
      state = const AsyncValue.data(AuthStatus.unauthenticated);
      debugPrint('>>> [状态更新] 已退出登录，状态重置为 unauthenticated');
      ref.invalidate(assistantProvider);
      // 【新增】退出后也刷新 user_notifier
      ref.invalidate(userNotifierProvider);
    } catch (e) {
      state = const AsyncValue.data(AuthStatus.unauthenticated);
      ref.invalidate(userNotifierProvider);
    }
  }
}

final authNotifierProvider = AsyncNotifierProvider<AuthNotifier, AuthStatus>(
      () => AuthNotifier(),
);