import 'dart:async';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';
import 'package:torch_light/torch_light.dart';

import '../../features/home/providers/tool_mode_provider.dart';
import '../../features/home/providers/torch_provider.dart';
import '../../features/home/providers/home_index_provider.dart';
import '../../features/home/providers/voice_config_provider.dart';
import '../../features/home/providers/weather_provider.dart';
import '../../core/api/dio_client.dart';
import '../routing/app_router.dart';
import 'package:audioplayers/audioplayers.dart';
/// 定义明确的状态步骤
enum VoiceStep { idle, monitoring, activating, recording, processing }
final AudioPlayer _audioPlayer = AudioPlayer();
final voiceServiceProvider = StateNotifierProvider<VoiceService, VoiceStep>((ref) {
  return VoiceService(ref);
});

class VoiceService extends StateNotifier<VoiceStep> {
  final Ref ref;
  int _vadFrameCount = 0;      // 对应报错的 _vadFrameCount
  int _silentFrameCount = 0;   // 对应录音停止判断的计数
  final FlutterTts _tts = FlutterTts();
  final AudioRecorder _recorder = AudioRecorder();
  int _recordMs = 0;
  int get recordMs => _recordMs;
  // 核心状态控制
  VoiceStep _currentStep = VoiceStep.idle;
  StreamSubscription<Amplitude>? _amplitudeSubscription;
  Timer? _recordingTimer;

  double _currentAmplitude = -160.0;
  double get currentDb => _currentAmplitude;

  String _debugStatus = "尚未初始化";
  String get debugStatus => _debugStatus;

  int _voiceFrameCount = 0;
  String? _lastFilePath;

  VoiceService(this.ref) : super(VoiceStep.idle) {
    _initTTS();
    _startVadMonitoring();
  }

  Future<void> _initTTS() async {
    await _tts.setLanguage("zh-CN");
    await _tts.setPitch(1.0);
    await _tts.setSpeechRate(0.5);
  }

  Future<void> _playTickSound({bool isStart = true}) async {
    try {
      // 开始/结束都播放同一个本地音效文件
      const soundPath = 'sounds/record_tip.wav'; // 共用的钉声音效
      await _audioPlayer.play(AssetSource(soundPath));
      print("${isStart ? '录音开始' : '录音结束'} - 提示音成功播放：$soundPath");
    } catch (e) {
      // 兜底还是用系统click
      await SystemSound.play(SystemSoundType.click);
      print("${isStart ? '录音开始' : '录音结束'} - 提示音播放失败: $e");
    }
  }

  void _updateInternalState(VoiceStep step, String statusText) {
    _debugStatus = statusText;
    state = step; // 关键：这一步会触发 UI 重新 build
    print("VoiceService 切换状态为: $statusText");
  }


  /// 步骤1：环境监听
  Future<void> _startVadMonitoring() async {
    // 如果已经是在监听中或处理中，则跳过
    if (state == VoiceStep.monitoring || state == VoiceStep.processing) return;

    final status = await Permission.microphone.request();
    if (!status.isGranted) {
      _updateInternalState(VoiceStep.idle, "麦克风权限未开启");
      return;
    }

    try {
      _updateInternalState(VoiceStep.monitoring, "语音监听中");

      final dir = await getTemporaryDirectory();
      const config = RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: 16000,
        numChannels: 1,
      );

      await _recorder.start(config, path: '${dir.path}/vad_temp.wav');

      _amplitudeSubscription?.cancel();
      _amplitudeSubscription = _recorder
          .onAmplitudeChanged(const Duration(milliseconds: 100))
          .listen((amp) {
        // --- 关键修改：在这里获取配置 ---
        final config = ref.read(voiceConfigProvider);

        _currentAmplitude = amp.current;

        // 使用 config.vadThreshold 代替原本的硬编码
        if (amp.current > config.vadThreshold) {
          _vadFrameCount++; // 现在这个变量在顶部声明了，不会报错

          // 使用 config.vadTriggerFrames 代替原本的数字
          if (_vadFrameCount >= config.vadTriggerFrames) {
            _triggerVadActivation();
          }
        } else {
          _vadFrameCount = 0;
        }
      });
    } catch (e) {
      _updateInternalState(VoiceStep.idle, "启动监听失败");
    }
  }

  /// 步骤2：激活反馈
  Future<void> _triggerVadActivation() async {
    // 1. 增加双重状态锁，防止并发触发
    if (state != VoiceStep.monitoring) return;
    _updateInternalState(VoiceStep.activating, "语音激活");

    try {
      // 2. 彻底切断 VAD 监听订阅
      _amplitudeSubscription?.cancel();
      _amplitudeSubscription = null;
      // 3. 停止当前 VAD 检测用的录音并等待其完全结束
      await _recorder.stop();
      HapticFeedback.heavyImpact();
      // 4. 播报反馈，即便 TTS 报错或卡死，受上面的 timeout 保护也会继续
      await _speak("我在，请说");
      // 5. 进入录音
      await _startCaptureCommand();
    } catch (e) {
      print("❌ 激活过程异常: $e");
      // ⚡ 关键自愈：如果这里崩了，必须回到 idle 或恢复监听，否则会永久卡死
      _resumeVadMonitoring();
    }
  }

  /// 步骤3：正式录音 (2s - 5s)
  Future<void> _startCaptureCommand() async {
    _updateInternalState(VoiceStep.recording, "正在录音中");
    _recordMs = 0; // 重置毫秒数

    try {
      await _playTickSound(isStart: true);  // 开启录音的“钉”
      HapticFeedback.mediumImpact();

      final dir = await getTemporaryDirectory();
      _lastFilePath = '${dir.path}/cmd_${DateTime.now().millisecondsSinceEpoch}.wav';

      await _recorder.start(const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: 16000,
        numChannels: 1,
      ), path: _lastFilePath!);

      final startTime = DateTime.now();
      _recordingTimer = Timer.periodic(const Duration(milliseconds: 50), (timer) async {
        if (state != VoiceStep.recording) {
          timer.cancel();
          return;
        }

        final now = DateTime.now();
        _recordMs = now.difference(startTime).inMilliseconds;

        // 关键：为了让 UI 实时显示毫秒，我们需要手动通知
        // 在 StateNotifier 中，如果不改变 state 就不会通知，所以我们手动刷新
        state = VoiceStep.recording;

        final amp = await _recorder.getAmplitude();
        _currentAmplitude = amp.current;
        final config = ref.read(voiceConfigProvider);
        final minRecordMs = (config.minRecordTime * 1000).toInt(); // 最短录音毫秒数
        final maxRecordMs = (config.maxRecordTime * 1000).toInt(); // 最长录音毫秒数
        if (_recordMs >= maxRecordMs) {
          _stopAndUpload();
          return;
        }
        if (amp.current < config.silenceThreshold) {
          _silentFrameCount++;
        } else {
          _silentFrameCount = 0;
        }

        if (_recordMs >= minRecordMs && _silentFrameCount >= config.silenceStopFrames) {
          _stopAndUpload();
        }
      });
    } catch (e) {
      _resumeVadMonitoring();
    }
  }

  Future<void> _stopAndUpload() async {
    if (state != VoiceStep.recording) return;
    _recordingTimer?.cancel();

    final config = ref.read(voiceConfigProvider);
    final minRecordMs = (config.minRecordTime * 1000).toInt();

    // 校验：如果未到最短录音时间，强制等待到最短时长
    if (_recordMs < minRecordMs) {
      final waitMs = minRecordMs - _recordMs;
      await Future.delayed(Duration(milliseconds: waitMs));
      _recordMs = minRecordMs; // 修正显示的录音时长
    }

    await _playTickSound(isStart: false);
    final path = await _recorder.stop();

    if (path != null) {
      await _uploadAndNavigate(path);
    } else {
      _resumeVadMonitoring();
    }
  }

  /// 步骤4：后端请求与结果反馈
  Future<void> _uploadAndNavigate(String filePath) async {
    _updateInternalState(VoiceStep.processing, "正在处理中");

    try {
      final dioClient = ref.read(dioClientProvider);
      final formData = FormData.fromMap({
        'file': await MultipartFile.fromFile(filePath),
      });

      final response = await dioClient.postMultipart<Map<String, dynamic>>(
        '/assistant/voice-command',
        data: formData,
        fromJsonT: (json) => json as Map<String, dynamic>,
      ).timeout(const Duration(seconds: 8));

      if (response.success && response.data != null) {
        await _handleLogicResponse(response.data!);
      } else {
        await _speak("解析失败，请重试");
      }
    } on TimeoutException {
      await _speak("服务器未响应，请重试");
    } catch (e) {
      await _speak("解析失败");
    } finally {
      _cleanupFile(filePath);
      _resumeVadMonitoring();
    }
  }

  /// 辅助方法：逻辑分发 (保留原功能)
  Future<void> _handleLogicResponse(Map<String, dynamic> voiceData) async {
    final action = voiceData['action'] ?? "NONE";
    final router = ref.read(routerProvider);

    if (action == 'NAVIGATE') {
      final int targetIndex = voiceData['index'] ?? -1;
      final String? subMode = voiceData['sub_mode']; // 获取后端传来的子模式

      if (targetIndex != -1) {
        // 1. 统一先切换底部 Tab 栏状态
        ref.read(homeIndexProvider.notifier).state = targetIndex;

        // 如果是从其他深层页面跳转，先清空路由栈回到主页 Tab
        while (router.canPop()) router.pop();

        // 2. 针对“工具箱 (Index 2)”下的具体组件进行精准分发
        if (targetIndex == 2 && subMode != null) {
          switch (subMode) {
            case 'weather':
              ref.read(toolSubModeProvider.notifier).state = ToolMode.weather;
              _updateInternalState(VoiceStep.processing, "正在查询气象...");
              try {
                // 重新加入天气播报逻辑
                final weather = await ref.read(weatherDataProvider.future);
                await _speak("当前${weather.location}${weather.condition}，气温${weather.temp}度，风力${weather.windDir}${weather.windScale}级");
              } catch (e) {
                await _speak("已跳转到天气页面，但获取实时气象失败");
              }
              return;
            case 'level':
              ref.read(toolSubModeProvider.notifier).state = ToolMode.level;
              await _speak("已为您打开水平仪");
              return;
            case 'compass':
              ref.read(toolSubModeProvider.notifier).state = ToolMode.compass;
              await _speak("已为您打开指南针");
              return;
            case 'report':
              await _speak("正在进入巡检日报");
              router.push('/home/report');
              return;
          }
        }

        // 3. 普通页面跳转提示
        await _speak("已为您跳转到${_getPageName(targetIndex)}");
      }
    } else if (action == 'HARDWARE' && voiceData['name'] == 'torch') {
      await _handleTorchCommand(voiceData['value'] ?? "");
    } else {
      await _speak("没听清，请再说一遍");
    }
  }

  /// 恢复到最初的监听状态
  void _resumeVadMonitoring() {
    _recordingTimer?.cancel();
    _voiceFrameCount = 0;
    _silentFrameCount = 0;
    _updateInternalState(VoiceStep.idle, "等待重置");
    _startVadMonitoring();
  }

  void _cleanupFile(String? path) {
    if (path != null && File(path).existsSync()) {
      File(path).delete().catchError((e) => debugPrint("文件删除失败: $e"));
    }
  }

  Future<void> _speak(String text) async {
    final completer = Completer<void>();

    // 设置各种回调，确保万无一失
    _tts.setCompletionHandler(() {
      if (!completer.isCompleted) completer.complete();
    });
    _tts.setErrorHandler((_) {
      if (!completer.isCompleted) completer.complete();
    });
    _tts.setCancelHandler(() {
      if (!completer.isCompleted) completer.complete();
    });

    await _tts.speak(text);

    // ⚡ 关键修改：增加 3 秒强制超时。
    // 如果 3 秒后 TTS 还没播完或者没给回调，直接强制继续录音流程。
    await completer.future.timeout(
      const Duration(seconds: 3),
      onTimeout: () {
        print("⚠️ TTS 回调超时，强制继续流程");
        if (!completer.isCompleted) completer.complete();
      },
    );

    await Future.delayed(const Duration(milliseconds: 100));
  }

  String _getPageName(int index) {
    const names = ['智能助手', '备忘录', '工具箱', '个人中心'];
    return (index >= 0 && index < names.length) ? names[index] : "目标页面";
  }

  Future<void> _handleTorchCommand(String value) async {
    try {
      if (await TorchLight.isTorchAvailable()) {
        if (value == 'on') {
          await TorchLight.enableTorch();
          ref.read(torchProvider.notifier).state = true;
          await _speak("手电筒已打开");
        } else {
          await TorchLight.disableTorch();
          ref.read(torchProvider.notifier).state = false;
          await _speak("手电筒已关闭");
        }
      }
    } catch (e) {
      print("硬件控制异常: $e");
    }
  }

  Future<void> start() async => await _startVadMonitoring();

  Future<void> stop() async {
    _recordingTimer?.cancel();
    _amplitudeSubscription?.cancel();
    if (await _recorder.isRecording()) await _recorder.stop();
    _updateInternalState(VoiceStep.idle, "已停止");
  }

  @override
  void dispose() {
    _recordingTimer?.cancel();
    _amplitudeSubscription?.cancel();
    _tts.stop();
    _recorder.dispose();
    super.dispose();
  }
}