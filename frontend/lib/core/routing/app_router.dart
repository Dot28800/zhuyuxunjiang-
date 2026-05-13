import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/auth/notifiers/auth_notifier.dart';
import '../../features/auth/views/login_screen.dart';
import '../../features/auth/views/register_screen.dart';
import '../../features/auth/views/splash_screen.dart';
import '../../features/auth/views/forgot_password_screen.dart';
import '../../features/home/views/change_phone_screen.dart';
import '../../features/home/views/home_screen.dart';
import '../../features/home/views/report_screen.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final authState = ref.watch(authNotifierProvider);

  return GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(path: '/', builder: (context, state) => const SplashScreen()),
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      GoRoute(
        path: '/register',
        builder: (context, state) => const RegisterScreen(),
      ),
      GoRoute(
        path: '/forgot-password',
        builder: (context, state) => const ForgotPasswordScreen(),
      ),
      GoRoute(path: '/home', builder: (context, state) => const HomeScreen()),
      GoRoute(
        path: '/change-phone',
        builder: (context, state) => const ChangePhoneScreen(),
      ),
      GoRoute(
        path: '/home',
        builder: (context, state) => const HomeScreen(),
        routes: [
          GoRoute(
            path: 'report',
            builder: (context, state) => const ReportScreen(),
          ),
        ],
      ),
    ],
    redirect: (context, state) {
      final location = state.matchedLocation;
      final isAuthPage = location == '/login' || 
                         location == '/register' || 
                         location == '/' || 
                         location == '/forgot-password';

      return authState.when(
        data: (status) {
          debugPrint('>>> [路由中心] 状态: $status, 当前位置: $location');
          if (status == AuthStatus.authenticated) {
            return isAuthPage ? '/home' : null;
          } else {
            return (location == '/login' || 
                    location == '/register' || 
                    location == '/forgot-password') ? null : '/login';
          }
        },
        loading: () {
          debugPrint('>>> [路由中心] 正在认证，留在原地转圈');
          return null; 
        },
        error: (err, stack) => '/login',
      );
    },
  );
});
