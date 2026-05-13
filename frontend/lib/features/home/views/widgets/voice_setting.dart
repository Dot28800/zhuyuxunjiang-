import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/voice_config_provider.dart';

class VoiceSettingDialog extends ConsumerWidget {
  const VoiceSettingDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(voiceConfigProvider);
    final cs = Theme.of(context).colorScheme;
    final screenHeight = MediaQuery.of(context).size.height;

    return AlertDialog(
      // 基础弹窗样式
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      title: Row(
        children: [
          Icon(Icons.tune_rounded, color: cs.primary, size: 20),
          const SizedBox(width: 8),
          Text(
            "语音灵敏度精调",
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: cs.onSurface,
            ),
          ),
        ],
      ),
      // 核心：用ConstrainedBox限制高度，避免溢出
      content: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: screenHeight * 0.75, // 最多占屏幕75%高度
          maxWidth: MediaQuery.of(context).size.width * 0.9,
        ),
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 6个参数项，采用紧凑的列表式布局
              // ── 阈值联动校验：激活阈值必须 >= 静音阈值 + 10dB ──
              Builder(builder: (context) {
                final isValid = config.vadThreshold >= config.silenceThreshold + 10;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildSettingItem(
                      cs: cs,
                      title: "唤醒灵敏度 (激活阈值)",
                      valueDesc: "${config.vadThreshold.toStringAsFixed(1)} dB",
                      desc: "向右滑动更灵敏（须比静音阈值高至少 10dB）",
                      value: config.vadThreshold,
                      min: -55,   // 缩小范围，确保能满足 +10dB 约束
                      max: -10,
                      onChanged: (val) {
                        // 激活阈值下移时，静音阈值跟随自动钳制
                        final clampedSilence = (config.silenceThreshold).clamp(-65, val - 10);
                        ref.read(voiceConfigProvider.notifier).updateConfig(
                          vad: val,
                          silence: clampedSilence.toDouble(),
                        );
                      },
                    ),
                    _buildSettingItem(
                      cs: cs,
                      title: "静音过滤门槛 (静音阈值)",
                      valueDesc: "${config.silenceThreshold.toStringAsFixed(1)} dB",
                      desc: "向左滑动允许更长停顿（须比激活阈值低至少 10dB）",
                      value: config.silenceThreshold,
                      min: -65,   // 比激活阈值最小值再低 10
                      max: -20,   // 最高 -20，保证激活阈值(-10)至少高出 10dB
                      onChanged: (val) {
                        // 静音阈值上移时，激活阈值跟随自动钳制
                        final clampedVad = (config.vadThreshold).clamp(val + 10, -10);
                        ref.read(voiceConfigProvider.notifier).updateConfig(
                          silence: val,
                          vad: clampedVad.toDouble(),
                        );
                      },
                    ),
                    // 警告提示（正常时隐藏）
                    AnimatedSize(
                      duration: const Duration(milliseconds: 200),
                      child: isValid
                          ? const SizedBox.shrink()
                          : Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.orange.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.orange.withOpacity(0.4)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 16),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                "激活阈值应比静音阈值高至少 10dB，否则可能误触或无法唤醒",
                                style: TextStyle(fontSize: 11, color: Colors.orange[800], height: 1.4),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              }),
              _buildSettingItem(
                cs: cs,
                title: "唤醒确认时长",
                valueDesc: "${config.vadTriggerFrames} 帧 (约 ${(config.vadTriggerFrames * 0.1).toStringAsFixed(1)}s)",
                desc: "时长越长越能防止杂音误触",
                value: config.vadTriggerFrames.toDouble(),
                min: 1,
                max: 10,
                divisions: 9,
                onChanged: (val) => ref.read(voiceConfigProvider.notifier).updateConfig(frames: val.toInt()),
              ),
              _buildSettingItem(
                cs: cs,
                title: "录音结束沉默时长",
                valueDesc: "${config.silenceStopFrames} 帧 (约 ${(config.silenceStopFrames * 0.1).toStringAsFixed(1)}s)",
                desc: "帧数越长允许更长停顿，避免提前结束",
                value: config.silenceStopFrames.toDouble(),
                min: 3,
                max: 20,
                divisions: 17,
                onChanged: (val) => ref.read(voiceConfigProvider.notifier).updateConfig(silenceStopFrames: val.toInt()),
              ),
              _buildSettingItem(
                cs: cs,
                title: "最短录音时间",
                valueDesc: "${config.minRecordTime.toStringAsFixed(1)} 秒",
                desc: "录音至少持续该时长 (1.0-3.0s)",
                value: config.minRecordTime,
                min: 1.0,
                max: 3.0,
                divisions: 20,
                onChanged: (val) => ref.read(voiceConfigProvider.notifier).updateConfig(minRecordTime: val),
              ),
              _buildSettingItem(
                cs: cs,
                title: "最长录音时间",
                valueDesc: "${config.maxRecordTime.toStringAsFixed(1)} 秒",
                desc: "录音最长持续该时长 (3.0-5.0s)",
                value: config.maxRecordTime,
                min: 3.0,
                max: 5.0,
                divisions: 20,
                onChanged: (val) => ref.read(voiceConfigProvider.notifier).updateConfig(maxRecordTime: val),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          style: TextButton.styleFrom(
            foregroundColor: cs.primary,
            textStyle: const TextStyle(fontWeight: FontWeight.w500),
          ),
          child: const Text("取消"),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          style: TextButton.styleFrom(
            backgroundColor: cs.primary,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          ),
          child: const Text("完成"),
        ),
      ],
    );
  }

  /// 构建单个设置项（紧凑布局）
  Widget _buildSettingItem({
    required ColorScheme cs,
    required String title,
    required String valueDesc,
    required String desc,
    required double value,
    required double min,
    required double max,
    int? divisions,
    required ValueChanged<double> onChanged,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: cs.primaryContainer.withOpacity(0.3),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 标题 + 当前值
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: cs.onSurface,
                ),
              ),
              Text(
                valueDesc,
                style: TextStyle(
                  fontSize: 13,
                  color: cs.primary,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          // 说明文字
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(
              desc,
              style: TextStyle(
                fontSize: 11,
                color: cs.onSurfaceVariant,
                height: 1.2,
              ),
            ),
          ),
          // 滑动条（修复参数兼容问题）
          SliderTheme(
            data: SliderThemeData(
              trackHeight: 4,
              // 替换thumbRadius为enabledThumbRadius（兼容所有Flutter版本）
              thumbShape: const RoundSliderThumbShape(
                enabledThumbRadius: 6, // 对应原thumbRadius: 6
              ),
              // 替换overlayRadius为overlayShape（兼容所有Flutter版本）
              overlayShape: const RoundSliderOverlayShape(
                overlayRadius: 10, // 对应原overlayRadius: 10
              ),
              activeTrackColor: cs.primary,
              inactiveTrackColor: Colors.grey.shade200,
              thumbColor: cs.primary,
              overlayColor: cs.primary.withOpacity(0.1),
            ),
            child: Slider(
              value: value,
              min: min,
              max: max,
              divisions: divisions,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}