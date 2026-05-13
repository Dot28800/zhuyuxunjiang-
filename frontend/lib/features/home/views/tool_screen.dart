// lib/features/home/views/tool_screen.dart

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lat_compass/lat_compass.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:torch_light/torch_light.dart';
import 'package:zhuyu_ui/features/home/views/widgets/voice_setting.dart';
import 'dart:async';
import 'dart:math';
import '../providers/voice_config_provider.dart';
import 'widgets/compass_card.dart';
import 'widgets/weather_card.dart';
import '../../../core/services/voice_service.dart';
import '../providers/tool_mode_provider.dart';
import '../providers/background_provider.dart';
import '../providers/torch_provider.dart';
import '../providers/weather_provider.dart';

class ToolScreen extends ConsumerStatefulWidget {
  const ToolScreen({super.key});

  @override
  ConsumerState<ToolScreen> createState() => _ToolScreenState();
}

class _ToolScreenState extends ConsumerState<ToolScreen> {

  double _x = 0, _y = 0,_z=0;
  double _heading = 0;
  double get _angleX => atan2(_x, 9.8) * 180 / pi; // 左右倾斜角
  double get _angleY => atan2(_y, 9.8) * 180 / pi; // 前后倾斜角

  // --- 💡 新增：垂直仪逻辑 (手机立放贴墙) ---
  // 当手机长边贴墙竖立时，通过 Y 轴和 Z 轴的分量计算偏离垂直线的角度
  double get _verticalAngle {
    // 当手机垂直站立（长边贴墙）时，我们关注的是手机前倾或后仰的角度
    // 此时重力主要分布在 Y 轴。我们计算 Z 轴相对于 Y 轴的偏移。

    // 使用更鲁棒的公式：计算 Y 轴与重力矢量的夹角
    // 这里的计算目标是：手机竖直时为 0°，向前倾斜为正，向后倾斜为负
    double rad = math.atan2(_z, _y);
    double degree = rad * 180 / math.pi;

    // 过滤抖动：如果 Y 轴分量太小（说明手机接近水平平放），强制返回 0 或维持状态
    if (_y.abs() < 1.0) return 0.0;

    return degree;
  }
  Timer? _uiRefreshTimer;

  StreamSubscription? _accelerometerSubscription;
  StreamSubscription? _magnetometerSubscription;


  @override
  void initState() {
    super.initState();
    _initPermissions();
    _uiRefreshTimer = Timer.periodic(const Duration(milliseconds: 200), (timer) {
      // 错误修复：voiceServiceProvider 现在是 VoiceStep 枚举
      final voiceStep = ref.read(voiceServiceProvider);
      // 只要不是闲置状态，就持续刷新 UI 以显示音量波动
      if (voiceStep != VoiceStep.idle && mounted) {
        setState(() {});
      }
    });

    _accelerometerSubscription =
        accelerometerEvents.listen((AccelerometerEvent event) {
          if (mounted) {
            setState(() {
              _x = event.x;
              _y = event.y;
              _z=event.z;
            });
          }
        });

    _magnetometerSubscription = LatCompass().onUpdate.listen((event) {
      if (mounted) {
        setState(() {
          // magneticHeading 是系统融合加速度计和磁力计后给出的 0-360° 航向角
          _heading = event.magneticHeading ?? 0.0;
        });
      }
    });
  }

  Future<void> _initPermissions() async {
    // 请求位置权限以获得高精度指南针
    final status = await Permission.locationWhenInUse.request();
    if (status.isGranted) {
      debugPrint("✅ 位置权限已授权，指南针精度提升");
    }
  }

  @override
  void dispose() {
    _uiRefreshTimer?.cancel();
    _accelerometerSubscription?.cancel();
    _magnetometerSubscription?.cancel();
    super.dispose();
  }

  String _getDirection(double degree) {
    if (degree >= 337.5 || degree < 22.5) return "北 (N)";
    if (degree >= 22.5 && degree < 67.5) return "东北 (NE)";
    if (degree >= 67.5 && degree < 112.5) return "东 (E)";
    if (degree >= 112.5 && degree < 157.5) return "东南 (SE)";
    if (degree >= 157.5 && degree < 202.5) return "南 (S)";
    if (degree >= 202.5 && degree < 247.5) return "西南 (SW)";
    if (degree >= 247.5 && degree < 292.5) return "西 (W)";
    return "西北 (NW)";
  }

  Future<void> _toggleTorchManual() async {
    final isTorchOn = ref.read(torchProvider);

    try {
      if (await TorchLight.isTorchAvailable()) {
        if (isTorchOn) {
          await TorchLight.disableTorch();
          ref.read(torchProvider.notifier).state = false;
        } else {
          await TorchLight.enableTorch();
          ref.read(torchProvider.notifier).state = true;
        }
      }
    } catch (e) {
      debugPrint("手电筒操作失败: $e");
    }
  }

  void _handleToggleVoiceService() {
    // 获取当前语音服务的步骤状态
    final currentStep = ref.read(voiceServiceProvider);
    // 获取服务是否已开启（通过判断状态是否为 idle）
    final bool isServiceRunning = currentStep != VoiceStep.idle;

    // 核心拦截逻辑：
    // 如果当前正在 [监控、激活、录音、处理]，说明正在工作中，禁止关闭
    if (isServiceRunning) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.lock_clock_rounded, color: Colors.white),
              const SizedBox(width: 10),
              Text(_getBusyMessage(currentStep)),
            ],
          ),
          backgroundColor: Colors.orangeAccent,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
      return; // 拦截，不执行后续代码
    }

    // 如果状态是 idle，说明目前没在工作，可以执行开启操作
    ref.read(voiceServiceProvider.notifier).start();
  }

// 辅助方法：根据不同状态显示不同提示
  String _getBusyMessage(VoiceStep step) {
    switch (step) {
      case VoiceStep.recording: return "正在录制您的指令，请稍后...";
      case VoiceStep.processing: return "正在分析指令，请稍后...";
      case VoiceStep.monitoring: return "智能监听已开启，请先完成对话";
      default: return "助手正在忙碌中...";
    }
  }
  // ================= 新增：环境音量工具 =================

  Widget _buildSoundMeter() {
    // 1. 获取当前状态枚举
    final voiceStep = ref.watch(voiceServiceProvider);
    final voiceService = ref.read(voiceServiceProvider.notifier);
    // 2. 逻辑判断：只要不是 idle，就认为服务是“开启”的
    bool isServiceEnabled = voiceStep != VoiceStep.idle;
    final config = ref.watch(voiceConfigProvider);
    double db = voiceService.currentDb;
// 进度条百分比：(当前值 - 最小值) / (最大值 - 最小值)
    double progress = ((db + 80) / 80).clamp(0.0, 1.0);

// 激活阈值位置：必须用同样的 80 分母
    double vadPos = ((config.vadThreshold + 80) / 80).clamp(0.0, 1.0);

// 静音阈值位置
    double silencePos = ((config.silenceThreshold + 80) / 80).clamp(0.0, 1.0);

// --- 修改颜色判定，直接用 db 比较，确保绝对同步 ---
    Color barColor = db > config.vadThreshold
        ? Colors.red
        : (db > config.silenceThreshold ? Colors.orange : Colors.blue);
    // 3. 根据状态机决定 UI 文字
    String statusText;
    if (voiceStep == VoiceStep.recording) {
      // 转换为 0.00s 格式
      statusText = "正在录音: ${(voiceService.recordMs / 1000).toStringAsFixed(2)}s";
    } else {
      switch (voiceStep) {
        case VoiceStep.monitoring: statusText = "语音监听中..."; break;
        case VoiceStep.activating: statusText = "正在激活..."; break;
        case VoiceStep.processing: statusText = "正在处理中..."; break;
        case VoiceStep.idle:       statusText = "语音监听已关闭"; break;
        default: statusText = "";
      }
    }
    final currentStep = ref.watch(voiceServiceProvider);

    // 定义锁：只要状态不是闲着(idle)且不是纯监听(monitoring)，就是正在“干活”
    final bool isBusy = currentStep != VoiceStep.idle && currentStep != VoiceStep.monitoring;
    // 判断开关状态：只要不是 idle，开关就应该处于开启状态
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _boxDecoration(),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(
                    isServiceEnabled ? Icons.mic : Icons.mic_off,
                    color: isServiceEnabled ? Colors.blue : Colors.grey,
                  ),
                  const SizedBox(width: 6),
                  const Text(
                    "环境音量",
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              Row(
                children: [
                  const SizedBox(width: 80),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.settings_suggest_rounded, size: 22, color: Colors.blueGrey),
                    onPressed: () {
                      showDialog(
                        context: context,
                        builder: (context) => const VoiceSettingDialog(),
                      );
                    },
                  ),
                ],
              ),
              // 修复：Switch 的 value 必须是 bool
              Switch(
                value: isServiceEnabled,
                // 核心逻辑：如果 isBusy (正在录音/处理/播报)，onChanged 传 null，Switch 就会被原生禁用，点不动
                onChanged: isBusy ? null : (v) {
                  if (v) {
                    voiceService.start();
                  } else {
                    voiceService.stop();
                  }
                },
                activeColor: Colors.purple,
              )
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    return Stack(
                      alignment: Alignment.centerLeft, // 靠左对齐
                      children: [
                        // 1. 底层进度条
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 10, // 稍微加厚一点，方便看刻度
                            backgroundColor: Colors.grey.shade200,
                            valueColor: AlwaysStoppedAnimation<Color>(
                                barColor
                            ),
                          ),
                        ),
                        // 2. 阈值刻度线 (那个黑色的垂直小线段)
                        Positioned(
                          left: constraints.maxWidth * silencePos,
                          child: Container(
                            width: 2,
                            height: 16,
                            color: Colors.blueGrey.withOpacity(0.8),
                          ),
                        ),

                        // 线条 2：激活阈值 (黑色线) - 语音唤醒判定
                        Positioned(
                          left: constraints.maxWidth * vadPos,
                          child: Container(
                            width: 2,
                            height: 16,
                            color: Colors.black,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(width: 10),
              // 右侧数值显示
              Text(
                "${db.toStringAsFixed(1)} dB",
                style: const TextStyle(
                    fontSize: 12,
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            statusText, // 使用动态切换的文字
            style: const TextStyle(fontSize: 11, color: Colors.grey),
          ),
        ],
      ),
    );
  }

  // ====================================================

  @override
  Widget build(BuildContext context) {
    final mode = ref.watch(toolSubModeProvider);
    final currentStep = ref.watch(voiceServiceProvider);
    final bgConfig = ref.watch(backgroundProvider);
    return Scaffold(
      backgroundColor: bgConfig.path.isNotEmpty ? Colors.transparent : const Color(0xFFF8FAFC),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const Divider(),

            _buildModeSwitch(mode),

            const SizedBox(height: 16),

            if (mode == ToolMode.level)
              _buildLevelDualView(),
            if (mode==ToolMode.compass)
              const CompassCard(),
            if (mode == ToolMode.weather)
              const WeatherCard(),

            const SizedBox(height: 16),

            _buildSoundMeter(),

            const SizedBox(height: 16),

            _buildToolGrid(),
          ],
        ),
      ),
    );
  }

  Widget _buildModeSwitch(ToolMode currentMode) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        ChoiceChip(
          label: const Text("水平/垂直"),
          selected: currentMode == ToolMode.level,
          onSelected: (_) {
            ref.read(toolSubModeProvider.notifier).state = ToolMode.level;
          },
        ),
        const SizedBox(width: 8),
        ChoiceChip(
          label: const Text("指南针"),
          selected: currentMode == ToolMode.compass,
          onSelected: (_) {
            ref.read(toolSubModeProvider.notifier).state = ToolMode.compass;
          },
        ),
        const SizedBox(width: 8),
        ChoiceChip(
          label: const Text("气象站"),
          selected: currentMode == ToolMode.weather,
          onSelected: (_) {
            ref.read(toolSubModeProvider.notifier).state = ToolMode.weather;
            ref.invalidate(weatherDataProvider);
            ref.read(weatherDataProvider);
          },
        ),
      ],
    );
  }

  Widget _buildLevelDualView() {
    return Row(
      children: [
        Expanded(child: _buildHorizontalMeter()),
        const SizedBox(width: 16),
        Expanded(child: _buildVerticalMeter()),
      ],
    );
  }

  Widget _buildHorizontalMeter() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _boxDecoration(),
      child: Column(
        children: [
          const Text("水平仪", style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          SizedBox(
            width: 120,
            height: 120,
            child: Stack(
              children: [
                Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.blueAccent),
                  ),
                ),
                AnimatedAlign(
                  duration: const Duration(milliseconds: 100),
                  alignment: Alignment(
                    (_angleX / 45).clamp(-1.0, 1.0),
                    (_angleY / 45).clamp(-1.0, 1.0),
                  ),
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: const BoxDecoration(
                        color: Colors.blueAccent, shape: BoxShape.circle),
                  ),
                )
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text("${_angleX.toStringAsFixed(1)}°"),
        ],
      ),
    );
  }

  Widget _buildVerticalMeter() {
    // ✅ 关键修改：使用专门为立放贴墙设计的 _verticalAngle
    // 这里的 20 是灵敏度因子。角度偏离 20 度时，气泡到达顶/底部
    double offset = (_verticalAngle / 15).clamp(-1.0, 1.0);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _boxDecoration(),
      child: Column(
        children: [
          // 标题改为“垂直校准”，强调它是测墙面垂直度的
          const Text("垂直校准",
              style: TextStyle(fontWeight: FontWeight.bold, color: Colors.teal)),
          const SizedBox(height: 12),

          Container(
            width: 50,
            height: 150,
            decoration: BoxDecoration(
              color: Colors.teal.withOpacity(0.05),
              border: Border.all(color: Colors.teal.withOpacity(0.3), width: 2),
              borderRadius: BorderRadius.circular(25),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                // 居中参考线：代表绝对垂直位置
                Container(
                  width: 30,
                  height: 2,
                  decoration: BoxDecoration(
                    color: Colors.teal.withOpacity(0.3),
                    borderRadius: BorderRadius.circular(1),
                  ),
                ),

                AnimatedAlign(
                  duration: const Duration(milliseconds: 100),
                  // ✅ 使用计算后的 offset
                  alignment: Alignment(0, offset),
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: Colors.teal,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                            color: Colors.teal.withOpacity(0.4),
                            blurRadius: 8,
                            spreadRadius: 1
                        )
                      ],
                    ),
                    child: Center(
                      child: Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                              color: Colors.white70,
                              shape: BoxShape.circle
                          )
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // ✅ 显示垂直偏差度数
          Text(
            "${_verticalAngle.toStringAsFixed(1)}°",
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.teal,
              fontFamily: 'monospace', // 使用等宽字体防止度数跳动
            ),
          ),
          const Text("手机侧边贴墙", style: TextStyle(fontSize: 10, color: Colors.grey)),
        ],
      ),
    );
  }


  Widget _buildToolGrid() {
    final isTorchOn = ref.watch(torchProvider);
    final currentStep = ref.watch(voiceServiceProvider);
    final voiceNotifier = ref.read(voiceServiceProvider.notifier);

    // 2. 定义“锁死”逻辑：只要不是闲着(idle)且不是纯监听(monitoring)，就视为“正在响应中”
    // 此时对应的状态是：activating(激活中), recording(录音中), processing(处理中)
    final bool isLocked = currentStep == VoiceStep.activating ||
        currentStep == VoiceStep.recording ||
        currentStep == VoiceStep.processing;
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 2,
      crossAxisSpacing: 16,
      mainAxisSpacing: 16,
      children: [
        _buildToolCard("巡检日报", Icons.assignment_turned_in_rounded,
            Colors.orange, () {
              context.push('/home/report');
            }),
        _buildToolCard(
            isTorchOn ? "关闭手电" : "开启手电",
            Icons.flashlight_on_rounded,
            Colors.blue,
            _toggleTorchManual),
      ],
    );
  }

  BoxDecoration _boxDecoration() {
    return BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      boxShadow: [
        BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 15)
      ],
    );
  }

  void _handleSmartMicToggle() {
    final voiceNotifier = ref.read(voiceServiceProvider.notifier);
    final currentStep = ref.read(voiceServiceProvider);

    // 1. 如果当前处于 idle (完全没开启)，则正常开启
    if (currentStep == VoiceStep.idle) {
      voiceNotifier.start();
      return;
    }

    // 2. 如果当前正在工作 [激活中、录音中、处理中]
    // 这些阶段强行中止会导致后端请求断档或录音文件读写错误
    if (currentStep == VoiceStep.activating ||
        currentStep == VoiceStep.recording ||
        currentStep == VoiceStep.processing) {

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("助手正在处理指令，请稍后..."),
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 1),
        ),
      );
      return; // 拦截操作
    }

    // 3. 如果当前只是处于 monitoring (单纯监听环境音阶段)，允许用户手动关闭
    if (currentStep == VoiceStep.monitoring) {
      voiceNotifier.stop();
      setState(() {}); // 强制重绘 UI 以改变颜色
    }
  }

  Widget _buildToolCard(String title, IconData icon, Color color, VoidCallback onTap) {
    // 我们通过 currentStep 再次判断一下是否处于锁定态
    final step = ref.watch(voiceServiceProvider);
    final bool isLocked = step != VoiceStep.idle && title.contains("捕捉");
    //bool isBusy = color == Colors.grey && title.contains("处理");
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 200),
        opacity: isLocked ? 0.7 : 1.0, // 👈 锁定状态下稍微变淡
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isLocked ? color.withOpacity(0.5) : color.withOpacity(0.1),
              width: isLocked ? 2 : 1, // 👈 锁定状态加粗边框提醒
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 32, color: color),
              const SizedBox(height: 12),
              Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
            ],
          ),
        ),
      ),
    );
  }
}