class LoginData {
  final String token;
  final int userId; // 必须与后端返回的 "user_id" 键名对应

  LoginData({required this.token, required this.userId});

  factory LoginData.fromJson(Map<String, dynamic> json) {
    return LoginData(
      token: json['token'],
      userId: json['user_id'],
    );
  }
}