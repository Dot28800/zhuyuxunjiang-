import 'package:json_annotation/json_annotation.dart';

part 'user.g.dart';

@JsonSerializable()
class User {
  // 后端返回 user_id → 前端用 id 接收（通过 @JsonKey 映射）
  @JsonKey(name: 'user_id')
  final int id;

  // 后端返回 username（可为空）→ 前端改为 String?
  final String? username;

  // 后端返回 phone_number → 前端用 phone 接收（映射）
  @JsonKey(name: 'phone_number')
  final String? phone;

  // 后端返回 avatar_url → 字段名一致，保持 nullable
  final String? avatarUrl;

  // 构造函数：id 必传，其他字段可选
  User({
    required this.id,
    this.username,
    this.phone,
    this.avatarUrl,
  });

  // 序列化/反序列化方法（自动生成）
  factory User.fromJson(Map<String, dynamic> json) => _$UserFromJson(json);
  Map<String, dynamic> toJson() => _$UserToJson(this);

  // 【新增】兜底方法：避免UI显示空值
  String get displayName => username ?? '未设置昵称';
  String get displayPhone => phone ?? '未绑定手机号';

  // 拷贝方法（用于更新用户信息）
  User copyWith({
    int? id,
    String? username,
    String? phone,
    String? avatarUrl,
  }) {
    return User(
      id: id ?? this.id,
      username: username ?? this.username,
      phone: phone ?? this.phone,
      avatarUrl: avatarUrl ?? this.avatarUrl,
    );
  }
}