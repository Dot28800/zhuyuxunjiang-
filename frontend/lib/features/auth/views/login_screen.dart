import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../notifiers/auth_notifier.dart';
import 'dart:ui';
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  // 状态控制：true 为密码登录，false 为验证码登录
  bool _isPasswordLogin = true;

  Timer? _timer;
  int _countdown = 0;

  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _codeController = TextEditingController();

  @override
  void dispose() {
    _timer?.cancel();
    _phoneController.dispose();
    _passwordController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  void _startCountdown() {
    setState(() => _countdown = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_countdown == 0) {
        timer.cancel();
      } else {
        setState(() => _countdown--);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    // 监听登录状态跳转
    ref.listen<AsyncValue<AuthStatus>>(authNotifierProvider, (previous, next) {
      next.whenData((status) {
        if (status == AuthStatus.authenticated) context.go('/home');
      });
    });

    final authState = ref.watch(authNotifierProvider);

    return Scaffold(
      // 1. 关键：不要用 extendBody: true，它在没有底部导航栏时会产生黑色占位
      extendBodyBehindAppBar: true,
      backgroundColor: Colors.transparent, // 确保背景透明
      resizeToAvoidBottomInset: false, // 防止键盘弹出时背景图被压缩
      body: Stack(
        children: [
          // --- 第一层：全景背景图 ---
          Positioned.fill(
            child: Image.asset(
              'assets/images/login_bg.png',
              fit: BoxFit.fill, // 强行拉伸铺满全屏
            ),
          ),

          // --- 第二层：半透明蒙层 (IDE风格) ---
          Positioned.fill(
            child: Container(
              color: Colors.white.withOpacity(0.8), // 调节这里的 0.8 来控制背景清晰度
            ),
          ),

          // --- 第三层：内容交互层 ---
          SafeArea(
            top: true,    // 保护状态栏
            bottom: false, // 核心修改：设为 false 允许背景图延伸到屏幕最底端
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 30),
              child: Column(
                children: [
                  const SizedBox(height: 60),
                  // --- 1. Logo & 标题区 ---
                  _buildHeader(),
                  const SizedBox(height: 40),

                  // --- 2. 登录切换器 ---
                  _buildTypeSwitcher(),
                  const SizedBox(height: 25),

                  // --- 3. 输入表单卡片 ---
                  _buildFormCard(authState),

                  const SizedBox(height: 20),

                  // --- 4. 底部跳转 ---
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text("没有账号？", style: TextStyle(color: Colors.grey)),
                      TextButton(
                        onPressed: () => context.go('/register'),
                        child: const Text("立即注册",
                            style: TextStyle(color: Color(0xFF1976D2), fontWeight: FontWeight.bold)
                        ),
                      ),
                    ],
                  ),

                  // --- 5. 关键修改：手动添加底部安全间距 ---
                  // 这样既能让背景图到底，又能让文字和手机底部的返回键保持优雅距离
                  SizedBox(height: MediaQuery.of(context).padding.bottom + 20),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Column(
      children: [
        Container(
          width: 80,
          height: 80,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            boxShadow: [BoxShadow(color: Colors.blue.withOpacity(0.1), blurRadius: 20, offset: const Offset(0, 10))],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Image.asset('assets/images/app_icon.png', fit: BoxFit.cover),
          ),
        ),
        const SizedBox(height: 15),
        const Text(
          "筑语巡匠",
          style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Color(0xFF263238), letterSpacing: 1.5),
        ),
        const Text(
          "工程装配精细化助手",
          style: TextStyle(fontSize: 13, color: Color(0xFF616161), letterSpacing: 2),
        ),
      ],
    );
  }

  Widget _buildTypeSwitcher() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _switcherButton("密码登录", _isPasswordLogin, () => setState(() => _isPasswordLogin = true)),
        Container(width: 1, height: 12, color: Colors.grey[300], margin: const EdgeInsets.symmetric(horizontal: 15)),
        _switcherButton("快捷登录", !_isPasswordLogin, () => setState(() => _isPasswordLogin = false)),
      ],
    );
  }

  Widget _switcherButton(String title, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Text(
        title,
        style: TextStyle(
          fontSize: 16,
          fontWeight: active ? FontWeight.bold : FontWeight.normal,
          color: active ? const Color(0xFF1976D2) : Colors.grey[400],
        ),
      ),
    );
  }

  Widget _buildFormCard(AsyncValue<AuthStatus> authState) {
    return Container(
      padding: const EdgeInsets.all(25),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.7),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.2)),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 15, offset: const Offset(0, 8))],
      ),
      child: Column(
        children: [
          // 手机号输入
          _buildTextField(_phoneController, "请输入手机号", Icons.phone_iphone),
          const SizedBox(height: 15),

          // 动态显示 密码 或 验证码
          if (_isPasswordLogin)
            _buildTextField(_passwordController, "请输入密码", Icons.lock_outline, isPassword: true)
          else
            Row(
              children: [
                Expanded(child: _buildTextField(_codeController, "验证码", Icons.verified_user_outlined)),
                const SizedBox(width: 10),
                _buildVerifyCodeBtn(),
              ],
            ),

          if (_isPasswordLogin || true)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => context.go('/forgot-password'),
                child: const Text("忘记密码？", style: TextStyle(color: Colors.grey, fontSize: 12)),
              ),
            )
          else
            const SizedBox(height: 30),

          const SizedBox(height: 10),

          // 登录按钮
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: authState.isLoading ? null : _handleLogin,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1976D2),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                elevation: 0,
              ),
              child: authState.isLoading
                  ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                  : const Text("进 入 系 统", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTextField(TextEditingController controller, String hint, IconData icon, {bool isPassword = false}) {
    return TextField(
      controller: controller,
      obscureText: isPassword,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Colors.grey, fontSize: 14),
        prefixIcon: Icon(icon, size: 20, color: const Color(0xFF1976D2)),
        filled: true,
        fillColor: Colors.white.withOpacity(0.8),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      ),
    );
  }

  Widget _buildVerifyCodeBtn() {
    return InkWell(
      // 1. 增加 async 异步处理
      onTap: _countdown > 0 ? null : () async {
        if (_phoneController.text.length == 11) {
          try {
            // --- 关键修复：调用后端发码接口 ---
            await ref.read(authNotifierProvider.notifier).requestSmsCode(_phoneController.text);

            // 发送成功后提示并开始倒计时
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('验证码发送成功！')),
              );
              _startCountdown();
            }
          } catch (e) {
            // 发送失败时的处理
            if (mounted) {
              showDialog(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('发送失败'),
                  content: Text(e.toString().replaceAll('Exception: ', '')),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(context), child: const Text('确定')),
                  ],
                ),
              );
            }
          }
        } else {
          // 手机号长度不对的提示
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('请输入正确的11位手机号')),
          );
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 15),
        decoration: BoxDecoration(
          border: Border.all(color: _countdown > 0 ? Colors.grey : const Color(0xFF1976D2)),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          _countdown > 0 ? "${_countdown}s" : "获取验证码",
          style: TextStyle(fontSize: 13, color: _countdown > 0 ? Colors.grey : const Color(0xFF1976D2)),
        ),
      ),
    );
  }

  void _handleLogin() {
    final notifier = ref.read(authNotifierProvider.notifier);
    if (_isPasswordLogin) {
      notifier.loginWithPassword(_phoneController.text, _passwordController.text);
    } else {
      notifier.loginWithCode(_phoneController.text, _codeController.text);
    }
  }
}