import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart';
import 'package:zhuyu_ui/core/api/dio_client.dart';
import 'package:zhuyu_ui/core/services/token_storage.dart';
// 假设API成功响应时返回一个包含token的JSON对象, e.g., {"token": "your_jwt_token"}
class LoginResponse {
  final String token;
  final int userId;
  LoginResponse({required this.token, required this.userId});

  factory LoginResponse.fromJson(Map<String, dynamic> json) {
    final data = json['data'] as Map<String, dynamic>? ?? json;
    return LoginResponse(
      token: data['token'] as String,
      userId: data['user_id'] as int,
    );
  }
}

class AuthRepository {
  final DioClient _dioClient = DioClient(Dio());
  final TokenStorage _tokenStorage = TokenStorage();

  Future<String?> getToken() => _tokenStorage.getToken();
  Future<void> logout() => _tokenStorage.deleteToken();

  Future<void> requestSmsCode(String phone) async {
    final response = await _dioClient.post(
      '/code',
      data: {'phone': phone},
      fromJsonT: (json) => null,
    ); // 对于不需要数据的响应，fromJsonT 可以返回 null

    if (!response.success) {
      throw Exception('Failed to send verification code: ${response.message}');
    }
    // 如果 response.success 为 true，则什么也不做
  }

  Future<void> register({
    required String phone,
    required String password,
    required String code,
  }) async {
    final response = await _dioClient.post<LoginResponse>(
      '/register/phone',
      data: {'phone': phone, 'password': password, 'code': code},
      fromJsonT: (json) => LoginResponse.fromJson(json as Map<String, dynamic>),
    );

    if (response.success && response.data != null) {
      await _tokenStorage.saveToken(response.data!.token);
    } else {
      throw Exception('Failed to register: ${response.message}');
    }
  }

  Future<void> loginWithPassword(String phone, String password) async {
    final response = await _dioClient.post<LoginResponse>(
      '/login/password',
      data: {'phone': phone, 'password': password},
      fromJsonT: (json) => LoginResponse.fromJson(json as Map<String, dynamic>),
    );

    if (response.success && response.data != null) {
      debugPrint('>>> [AuthRepository] 登录成功，保存 Token: ${response.data!.token.substring(0, 20)}...');
      await _tokenStorage.saveToken(response.data!.token);
      await _tokenStorage.saveUserId(response.data!.userId);
      debugPrint('>>> [AuthRepository] Token 和 UserId 已保存');
    } else {
      throw Exception('Failed to login: ${response.message}');
    }
  }

  Future<void> loginWithCode(String phone, String code) async {
    final response = await _dioClient.post<LoginResponse>(
      '/login/code',
      data: {'phone': phone, 'code': code},
      fromJsonT: (json) => LoginResponse.fromJson(json as Map<String, dynamic>),
    );

    if (response.success && response.data != null) {
      await _tokenStorage.saveToken(response.data!.token);
      await _tokenStorage.saveUserId(response.data!.userId);
    } else {
      throw Exception('Failed to login: ${response.message}');
    }
  }

  Future<void> resetPassword({
    required String phone,
    required String password,
    required String code,
  }) async {
    // print('重置密码请求参数：phone=$phone, new_password=$password, code=$code'); // 新增日志132
    final response = await _dioClient.post(
      '/password/reset',
      data: {'phone': phone, 'new_password': password, 'code': code},
      fromJsonT: (json) => null,
    );

    if (!response.success) {
      throw Exception('Failed to reset password: ${response.message}');
    }
  }
}
