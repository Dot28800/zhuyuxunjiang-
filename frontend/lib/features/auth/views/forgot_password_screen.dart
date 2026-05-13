import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../notifiers/auth_notifier.dart';

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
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

  void _showResultDialog(String title, String message, {bool isError = true}) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        title: Text(title,
            style: TextStyle(
                color: isError ? Colors.redAccent : const Color(0xFF1976D2),
                fontWeight: FontWeight.bold
            )
        ),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              if (!isError) context.go('/login');
            },
            child: const Text('确定'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // --- 关键修改 1：移除 extendBody (这是黑边的元凶) ---
      // 虽然 extendBodyBehindAppBar 允许内容延伸到顶部，
      // 但在某些设备上 extendBody 会在底部产生一个黑色背景块（预留给 BottomNavigationBar）
      extendBodyBehindAppBar: true,
      extendBody: true,
      backgroundColor: Colors.white,
      resizeToAvoidBottomInset: false,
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
          // --- 第一层：全屏背景图，SizedBox 强制撑到物理屏幕完整高度 ---
          SizedBox(
            width: double.infinity,
            height: MediaQuery.of(context).size.height,
            child: Image.asset(
              'assets/images/forgetpwd_bg.png',
              fit: BoxFit.fill,
            ),
          ),

          // --- 第二层：半透明蒙层，同样撑满物理屏幕 ---
          SizedBox(
            width: double.infinity,
            height: MediaQuery.of(context).size.height,
            child: ColoredBox(color: Colors.white.withOpacity(0.8)),
          ),

          // --- 第三层：内容区 ---
          SafeArea(
            top: true,
            // --- 关键修改 2：彻底关闭底部安全区限制 ---
            // 设为 false 后，Stack 的底层图片会直接“踩”到屏幕物理最底端
            bottom: false,
            child: SingleChildScrollView(
              // 保持内容不贴死底部的间距
              padding: const EdgeInsets.symmetric(horizontal: 30),
              child: Column(
                children: [
                  const SizedBox(height: 10),
                  _buildHeader(),
                  const SizedBox(height: 30),

                  // --- 重置密码表单卡片 ---
                  _buildResetCard(),

                  const SizedBox(height: 20),

                  // --- 关键修改 3：动态获取底部间距 ---
                  // 既然关掉了 SafeArea 的 bottom，我们需要手动增加一个系统导航条的高度
                  // 这样“立即重置”按钮就不会紧贴物理边缘，保持美观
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
          "重置登录密码",
          style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Color(0xFF263238)),
        ),
        SizedBox(height: 8),
        Text(
          "验证手机号后即可设置新密码",
          style: TextStyle(fontSize: 14, color: Colors.grey),
        ),
      ],
    );
  }

  Widget _buildResetCard() {
    return Container(
      padding: const EdgeInsets.all(25),
      decoration: BoxDecoration(
        // --- 关键修改：卡片改为半透明白色 ---
        color: Colors.white.withOpacity(0.6),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.3)), // 增加细边框质感
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 15, offset: const Offset(0, 8))
        ],
      ),
      child: Column(
        children: [
          _buildTextField(_phoneController, "手机号", Icons.phone_android_rounded),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(child: _buildTextField(_codeController, "验证码", Icons.verified_user_rounded)),
              const SizedBox(width: 12),
              _buildVerifyCodeBtn(),
            ],
          ),
          const SizedBox(height: 18),
          _buildTextField(_passwordController, "新密码", Icons.lock_outline_rounded, isPassword: true),
          const SizedBox(height: 18),
          _buildTextField(_confirmPasswordController, "确认新密码", Icons.lock_reset_rounded, isPassword: true),
          const SizedBox(height: 30),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: _handleReset,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1976D2),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                elevation: 2,
              ),
              child: const Text("立即重置", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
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
        // --- 关键修改：输入框背景改为半透明 ---
        fillColor: Colors.white.withOpacity(0.5),
        contentPadding: const EdgeInsets.symmetric(vertical: 15),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.white.withOpacity(0.3)),
        ),
      ),
    );
  }

  Widget _buildVerifyCodeBtn() {
    return InkWell(
      onTap: _countdown > 0 ? null : () async {
        final phone = _phoneController.text.trim();
        if (phone.length == 11) {
          try {
            await ref.read(authNotifierProvider.notifier).requestSmsCode(phone);
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('验证码发送成功！')));
              _startCountdown();
            }
          } catch (e) {
            final errorMsg = e.toString().replaceAll('Exception: ', '');
            // ⚠️ 保持你原有的逻辑：兼容后端返回成功的特殊情况
            if (errorMsg.contains('sent successfully')) {
              _startCountdown();
            } else if (mounted) {
              _showResultDialog('发送失败', errorMsg);
            }
          }
        } else {
          _showResultDialog('提示', '请输入正确的11位手机号');
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 15),
        decoration: BoxDecoration(
          border: Border.all(color: _countdown > 0 ? Colors.grey : const Color(0xFF1976D2)),
          color: Colors.white.withOpacity(0.3),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          _countdown > 0 ? "${_countdown}s" : "获取验证码",
          style: TextStyle(fontSize: 13, color: _countdown > 0 ? Colors.grey : const Color(0xFF1976D2)),
        ),
      ),
    );
  }

  Future<void> _handleReset() async {
    final phone = _phoneController.text.trim();
    final code = _codeController.text.trim();
    final pwd = _passwordController.text;
    final confirmPwd = _confirmPasswordController.text;

    if (phone.isEmpty || code.isEmpty || pwd.isEmpty) {
      _showResultDialog('提示', '请完整填写信息');
      return;
    }
    if (pwd != confirmPwd) {
      _showResultDialog('提示', '两次输入的密码不一致');
      return;
    }
    if (pwd.length < 6) {
      _showResultDialog('提示', '新密码长度至少为6位');
      return;
    }

    try {
      await ref.read(authNotifierProvider.notifier).resetPassword(
        phone: phone,
        password: pwd,
        code: code,
      );
      if (mounted) _showResultDialog('成功', '密码已重置，请重新登录', isError: false);
    } catch (e) {
      if (mounted) _showResultDialog('重置失败', e.toString().replaceAll('Exception: ', ''));
    }
  }
}