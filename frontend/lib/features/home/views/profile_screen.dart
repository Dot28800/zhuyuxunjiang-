import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/config/app_config.dart';
import '../notifiers/user_notifier.dart';
import '../providers/background_provider.dart';

class ProfilePage extends ConsumerWidget {
  const ProfilePage({super.key});

  // 手机号脱敏
  String _maskPhone(String? phone) {
    if (phone == null || phone.length != 11) return '未绑定手机号';
    return '${phone.substring(0, 3)}****${phone.substring(7)}';
  }

  // Future<void> _pickImage(BuildContext context, WidgetRef ref) async {
  //   final picker = ImagePicker();
  //   final source = await showModalBottomSheet<ImageSource>(
  //     context: context,
  //     builder: (context) => SafeArea(
  //       child: Column(
  //         mainAxisSize: MainAxisSize.min,
  //         children: [
  //           ListTile(
  //             leading: const Icon(Icons.camera_alt),
  //             title: const Text('拍照'),
  //             onTap: () => Navigator.pop(context, ImageSource.camera),
  //           ),
  //           ListTile(
  //             leading: const Icon(Icons.photo_library),
  //             title: const Text('从相册选择'),
  //             onTap: () => Navigator.pop(context, ImageSource.gallery),
  //           ),
  //         ],
  //       ),
  //     ),
  //   );
  //
  //   if (source != null) {
  //     final pickedFile = await picker.pickImage(source: source);
  //     if (pickedFile != null) {
  //       try {
  //         // 调用更新头像，完成后 userNotifierProvider 会自动更新状态并触发 UI 重绘
  //         await ref.read(userNotifierProvider.notifier).updateAvatar(pickedFile.path);
  //         if (context.mounted) {
  //           ScaffoldMessenger.of(context).showSnackBar(
  //             const SnackBar(content: Text('头像更新成功')),
  //           );
  //         }
  //       } catch (e) {
  //         if (context.mounted) {
  //           ScaffoldMessenger.of(context).showSnackBar(
  //             SnackBar(content: Text('头像更新失败：$e')),
  //           );
  //         }
  //       }
  //     }
  //   }
  // }

  Future<void> _pickImage(BuildContext context, WidgetRef ref) async {
    final picker = ImagePicker();
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: const Text('拍照'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('从相册选择'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );

    if (source != null) {
      final pickedFile = await picker.pickImage(source: source);
      if (pickedFile != null) {
        try {
          // 调用更新头像
          await ref.read(userNotifierProvider.notifier).updateAvatar(pickedFile.path);
          // 更新成功后刷新用户数据，确保头像立即显示
          ref.read(userNotifierProvider.notifier).refresh();
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('头像更新成功')),
            );
          }
        } catch (e) {
          // if (context.mounted) {
          //   ScaffoldMessenger.of(context).showSnackBar(
          //     SnackBar(content: Text('头像更新失败：$e')),
          //   );
          // }
        }
      }
    }
  }

  Future<void> _editUsername(BuildContext context, WidgetRef ref, String currentName) async {
    final controller = TextEditingController(text: currentName);
    final newName = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('修改用户名'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(hintText: '请输入新的用户名'),
          autofocus: true,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('确定'),
          ),
        ],
      ),
    );

    if (newName != null && newName.isNotEmpty && newName != currentName) {
      try {
        await ref.read(userNotifierProvider.notifier).updateUsername(newName);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('用户名更新成功')),
          );
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('用户名更新失败：$e')),
          );
        }
      }
    }
  }

  Future<void> _showChangePasswordDialog(BuildContext context, WidgetRef ref) async {
    final oldPasswordController = TextEditingController();
    final newPasswordController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    return showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('修改密码'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: oldPasswordController,
                decoration: const InputDecoration(labelText: '旧密码'),
                obscureText: true,
                validator: (v) => v!.isEmpty ? '请输入旧密码' : null,
              ),
              TextFormField(
                controller: newPasswordController,
                decoration: const InputDecoration(labelText: '新密码'),
                obscureText: true,
                validator: (v) => v!.length < 6 ? '密码长度至少6位' : null,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
          ElevatedButton(
            onPressed: () async {
              if (formKey.currentState!.validate()) {
                try {
                  await ref.read(userNotifierProvider.notifier).changePassword(
                    oldPasswordController.text.trim(),
                    newPasswordController.text.trim(),
                  );
                  if (context.mounted) {
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('密码修改成功')),
                    );
                  }
                } catch (e) {
                  if (context.mounted) {
                    // 这里的 e 会显示“旧密码不正确”等后端提示
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(e.toString().replaceAll('Exception: ', ''))),
                    );
                  }
                }
              }
            },
            child: const Text('确定'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userAsync = ref.watch(userNotifierProvider);

    final bgConfig = ref.watch(backgroundProvider);
    return Scaffold(
      backgroundColor: bgConfig.path.isNotEmpty ? Colors.transparent : null,
      appBar: AppBar(
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              ref.read(userNotifierProvider.notifier).refresh();
            },
          ),
        ],
      ),
      body: userAsync.when(
        data: (user) {
          if (user == null) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text('请先登录'),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () => context.go('/login'),
                    child: const Text('去登录'),
                  ),
                ],
              ),
            );
          }
          return ListView(
            padding: const EdgeInsets.symmetric(vertical: 20),
            children: [
              // 头像
              Center(
                child: GestureDetector(
                  onTap: () => _pickImage(context, ref),
                  child: Stack(
                    children: [
                      CircleAvatar(
                        radius: 50,
                        backgroundColor: Colors.grey[200],
                        // 使用 user.hashCode 作为缓存避障符，确保头像更新后能立即显示新图
                        backgroundImage: (user.avatarUrl != null && user.avatarUrl!.isNotEmpty)
                            ? NetworkImage('${AppConfig.assetRootUrl}${user.avatarUrl}?v=${user.hashCode}')
                            : null,
                        child: (user.avatarUrl == null || user.avatarUrl!.isEmpty)
                            ? const Icon(Icons.person, size: 50, color: Colors.grey)
                            : null,
                      ),
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: Theme.of(context).primaryColor,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.camera_alt, color: Colors.white, size: 16),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 30),

              // 用户名
              ListTile(
                leading: const Icon(Icons.person_outline),
                title: const Text('用户名'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(user.username ?? '未设置', style: const TextStyle(color: Colors.grey)),
                    const Icon(Icons.chevron_right),
                  ],
                ),
                onTap: () => _editUsername(context, ref, user.username ?? ''),
              ),
              const Divider(indent: 16, endIndent: 16),

              // 手机号
              ListTile(
                leading: const Icon(Icons.phone_android),
                title: const Text('绑定手机号'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_maskPhone(user.phone), style: const TextStyle(color: Colors.grey)),
                    const Icon(Icons.chevron_right),
                  ],
                ),
                onTap: () => context.push('/change-phone'),
              ),
              const Divider(indent: 16, endIndent: 16),
              ListTile(
                leading: const Icon(Icons.lock_outline),
                title: const Text('修改密码'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _showChangePasswordDialog(context, ref),
              ),
              const Divider(indent: 16, endIndent: 16),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, stack) => Center(child: Text('加载失败：$err')),
      ),
    );
  }
}