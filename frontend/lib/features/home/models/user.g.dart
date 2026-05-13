// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'user.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

User _$UserFromJson(Map<String, dynamic> json) => User(
  id: (json['user_id'] as num).toInt(), // 映射后端 user_id
  username: json['username'] as String?, // 改为 nullable
  phone: json['phone_number'] as String?, // 映射后端 phone_number
  avatarUrl: json['avatar_url'] as String?,
);

Map<String, dynamic> _$UserToJson(User instance) => <String, dynamic>{
  'user_id': instance.id,
  'username': instance.username,
  'phone_number': instance.phone,
  'avatar_url': instance.avatarUrl,
};