import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart';
import 'package:zhuyu_ui/core/api/dio_client.dart';
import '../models/user.dart';

class UserRepository {
  final DioClient _dioClient;

  UserRepository(this._dioClient);

  Future<User> getCurrentUser() async {
    final response = await _dioClient.get(
      '/me',
      fromJsonT: (json) {
        // 【修复】fromJsonT 已经自动接收 json['data']，不需要再提取
        debugPrint('>>> [UserRepository] fromJsonT 接收到的数据：$json');

        if (json == null) {
          throw Exception('响应 data 字段为空');
        }

        // 直接转换为 Map<String, dynamic> 并创建 User 对象
        final dataMap = json as Map<String, dynamic>;
        return User.fromJson(dataMap);
      },
    );

    if (response.success && response.data != null) {
      debugPrint('>>> [UserRepository] 获取用户信息成功：${response.data}');
      return response.data as User;
    } else {
      throw Exception('获取用户信息失败：${response.message}');
    }
  }

  // 在 UserRepository 类中添加
  Future<void> changePassword(String oldPassword, String newPassword) async {
    final response = await _dioClient.post(
      '/password/change',
      data: {
        'old_password': oldPassword,
        'new_password': newPassword,
      },
      fromJsonT: (json) => null,
    );

    if (!response.success) {
      // 这里会抛出后端返回的“旧密码不正确”等错误信息
      throw Exception(response.message ?? '修改密码失败');
    }
  }

  // 【修改】更新用户名 - 使用 /me/username 接口
  Future<User> updateUsername(String username) async {
    // 【修复 4】移除泛型<User>
    final response = await _dioClient.post(
      '/me/username',
      data: {'username': username},
      fromJsonT: (json) => null,
    );

    if (!response.success) {
      throw Exception('更新用户名失败：${response.message}');
    }

    // 重新获取最新用户信息
    return await getCurrentUser();
  }

  // 【修改】更新头像 - 使用 /me/avatar 接口
// updateAvatar 方法中的 fromJsonT 也需要修复
  Future<User> updateAvatar(String imagePath) async {
    final formData = FormData.fromMap({
      'avatar': await MultipartFile.fromFile(imagePath),
    });

    final response = await _dioClient.postMultipart(
      '/me/avatar',
      data: formData,
      fromJsonT: (json) {
        debugPrint('>>> [UserRepository] updateAvatar fromJsonT: $json');

        if (json == null) {
          return null;
        }

        final dataMap = json as Map<String, dynamic>;
        return User.fromJson({
          'avatar_url': dataMap['avatar_url'],
        });
      },
    );

    if (!response.success) {
      throw Exception('更新头像失败：${response.message}');
    }

    return await getCurrentUser();
  }
  // 【修改】发送更换手机号验证码 - 使用通用 /code 接口
  Future<void> requestChangePhoneCode(String newPhone) async {
    final response = await _dioClient.post(
      '/code',
      data: {'phone': newPhone},
      fromJsonT: (json) => null,
    );

    if (!response.success) {
      throw Exception('发送验证码失败：${response.message}');
    }
  }

  // 【修改】验证并更换手机号 - 使用 /phone/change 接口
  Future<User> verifyAndChangePhone(String newPhone, String code) async {
    // 【修复 7】移除泛型<User>
    final response = await _dioClient.post(
      '/phone/change',
      data: {
        'new_phone': newPhone,
        'code': code,
      },
      fromJsonT: (json) => null,
    );

    if (!response.success) {
      throw Exception('更换手机号失败：${response.message}');
    }

    // 重新获取最新用户信息
    return await getCurrentUser();
  }
}