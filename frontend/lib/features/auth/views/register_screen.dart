import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../notifiers/auth_notifier.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _codeController = TextEditingController();

  Timer? _timer;
  int _countdown = 0;

  @override
  void dispose() {
    _timer?.cancel();
    _phoneController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  // 倒计时逻辑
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

  // 统一的弹窗提示
  void _showResultDialog(String title, String message, {bool isError = true}) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        title: Text(title, style: TextStyle(color: isError ? Colors.orange : const Color(0xFF1976D2), fontWeight: FontWeight.bold)),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('确定'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authNotifierProvider);

    return Scaffold(
      // 1. 关键配置：移除 extendBody: true (防止产生黑块)
      extendBodyBehindAppBar: true,
      backgroundColor: Colors.transparent, // 确保 Scaffold 本身透明
      resizeToAvoidBottomInset: false,      // 防止键盘弹出时背景图被挤压
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, color: Color(0xFF1976D2), size: 20),
          onPressed: () => context.go('/login'),
        ),
      ),
      body: Stack(
        children: [
          // --- 第一层：全屏背景图 (强制拉伸填充) ---
          Positioned.fill(
            child: Image.asset(
              'assets/images/register_bg.png',
              fit: BoxFit.fill,
            ),
          ),

          // --- 第二层：半透明蒙层 (调节清晰度/透明度) ---
          Positioned.fill(
            child: Container(
              // 0.8 是调节背景清晰度的核心参数，数值越大背景越淡
              color: Colors.white.withOpacity(0.8),
            ),
          ),

          // --- 第三层：内容区 ---
          SafeArea(
            top: true,    // 保护状态栏
            bottom: false, // 核心修改：允许内容和背景延伸到屏幕最底部，消除白边
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 30),
              child: Column(
                children: [
                  const SizedBox(height: 10),
                  // --- 1. 标题区 ---
                  _buildHeader(),
                  const SizedBox(height: 40),

                  // --- 2. 注册表单卡片 ---
                  _buildRegisterCard(authState),

                  const SizedBox(height: 20),

                  // --- 3. 底部跳转 ---
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text("已有账号？", style: TextStyle(color: Colors.grey)),
                      TextButton(
                        onPressed: () => context.go('/login'),
                        child: const Text(
                            "立即登录",
                            style: TextStyle(
                                color: Color(0xFF1976D2),
                                fontWeight: FontWeight.bold
                            )
                        ),
                      ),
                    ],
                  ),

                  // --- 4. 关键修改：手动底部安全间距 ---
                  // MediaQuery 获取系统底部导航条高度，再加 20 像素的舒适距离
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
    return const Column(
      children: [
        Text(
          "加入筑语巡匠",
          style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Color(0xFF263238), letterSpacing: 1),
        ),
        SizedBox(height: 8),
        Text(
          "开启您的精细化工程管理之旅",
          style: TextStyle(fontSize: 14, color: Colors.grey),
        ),
      ],
    );
  }

  Widget _buildRegisterCard(AsyncValue<AuthStatus> authState) {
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
          _buildTextField(_phoneController, "请输入手机号", Icons.phone_iphone),
          const SizedBox(height: 15),

          Row(
            children: [
              Expanded(child: _buildTextField(_codeController, "验证码", Icons.verified_user_outlined)),
              const SizedBox(width: 10),
              _buildVerifyCodeBtn(), // 验证码按钮
            ],
          ),
          const SizedBox(height: 15),

          _buildTextField(_passwordController, "设置登录密码 (至少6位)", Icons.lock_outline, isPassword: true),
          const SizedBox(height: 15),

          _buildTextField(_confirmPasswordController, "请再次确认密码", Icons.check_circle_outline, isPassword: true),

          const SizedBox(height: 30),

          // 注册并登录按钮
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: authState.isLoading ? null : _handleRegister,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1976D2),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                elevation: 0,
              ),
              child: authState.isLoading
                  ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                  : const Text("注 册 并 登 录", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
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

  // --- 关键：发送验证码按钮逻辑（包含后端调用） ---
  Widget _buildVerifyCodeBtn() {
    return InkWell(
      onTap: _countdown > 0 ? null : () async {
        final phone = _phoneController.text.trim();
        if (phone.length == 11) {
          try {
            // 真正调用后端发送验证码
            await ref.read(authNotifierProvider.notifier).requestSmsCode(phone);

            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('验证码发送成功！')));
              _startCountdown();
            }
          } catch (e) {
            if (mounted) _showResultDialog('发送失败', e.toString().replaceAll('Exception: ', ''));
          }
        } else {
          _showResultDialog('提示', '请输入正确的11位手机号');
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

  // 注册逻辑校验
  void _handleRegister() {
    final phone = _phoneController.text.trim();
    final code = _codeController.text.trim();
    final pwd = _passwordController.text;
    final confirmPwd = _confirmPasswordController.text;

    if (phone.isEmpty || code.isEmpty || pwd.isEmpty) {
      _showResultDialog('提示', '请完整填写注册信息');
      return;
    }
    if (pwd != confirmPwd) {
      _showResultDialog('提示', '两次输入的密码不一致');
      return;
    }
    if (pwd.length < 6) {
      _showResultDialog('提示', '密码长度至少为6位');
      return;
    }

    // 执行注册
    ref.read(authNotifierProvider.notifier).register(
      phone: phone,
      password: pwd,
      code: code,
    );
  }
}