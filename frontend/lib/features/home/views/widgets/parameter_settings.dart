// lib/features/home/views/widgets/parameter_settings.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/assistant_provider.dart';

class ParameterSettingsSheet extends ConsumerWidget {
  const ParameterSettingsSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(assistantProvider);
    final config = state.llmConfig;
    final notifier = ref.read(assistantProvider.notifier);
    final cs = Theme.of(context).colorScheme;

    final List<Map<String, String>> models = [
      {'id': 'gemini-3-flash', 'name': 'Gemini 3 Flash'},
      {'id': 'coding-glm-5', 'name': 'GLM-5 Coding'},
      {'id': 'coding-minimax-m2', 'name': 'MiniMax M2'},
      {'id': 'gpt-4.1-free', 'name': 'GPT-4.1 Free'},
    ];

    return Container(
      // 使用纯白底色，配合圆角
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(24),
          topRight: Radius.circular(24),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 顶部装饰条（指示可拖动）
          Center(
            child: Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(bottom: 20),
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          // 标题行
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: cs.primaryContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.tune_rounded, size: 20, color: cs.primary),
              ),
              const SizedBox(width: 12),
              const Text(
                '推理引擎参数',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
              ),
              const Spacer(),
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: Icon(Icons.close_rounded, color: Colors.grey[400]),
              ),
            ],
          ),
          const SizedBox(height: 24),

          // --- 算力模型选择 ---
          _buildSectionTitle('算力模型 (Core Model)'),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 10,
            children: models.map((m) {
              final isSelected = config['model'] == m['id'];
              return _buildAnimatedChip(
                cs: cs,
                label: m['name']!,
                isSelected: isSelected,
                onSelected: (val) => notifier.updateConfig('model', m['id']),
              );
            }).toList(),
          ),

          const SizedBox(height: 32),

          // --- 创造力参数 ---
          _buildSectionTitle('回答倾向 (Creativity)'),
          const SizedBox(height: 8),
          _buildSliderWithLabels(
            cs: cs,
            currentValue: config['temperature'],
            onChanged: (v) => notifier.updateConfig('temperature', double.parse(v.toStringAsFixed(1))),
          ),

          const SizedBox(height: 24),

          // --- 深度思考开关 ---
          // 逻辑判定保持原样，增加清新视觉
          if (config['model'].toString().contains('gemini') ||
              config['model'].toString().contains('glm') ||
              config['model'].toString().contains('coding-glm'))
            _buildModernSwitch(
              cs: cs,
              label: '开启深度思考模式',
              subLabel: '启用思维链 (CoT) 以提升复杂逻辑分析能力',
              value: config['thinking'] == 'enabled',
              onChanged: (bool isOpening) {
                notifier.updateConfig('thinking', isOpening ? 'enabled' : 'disabled');
              },
            ),
        ],
      ),
    );
  }

  // 辅助组件：小标题
  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        color: Color(0xFF64748B),
        fontSize: 12,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.5,
      ),
    );
  }

  // 辅助组件：美化后的选项卡
  Widget _buildAnimatedChip({
    required ColorScheme cs,
    required String label,
    required bool isSelected,
    required Function(bool) onSelected,
  }) {
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: onSelected,
      labelStyle: TextStyle(
        fontSize: 13,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        color: isSelected ? cs.onPrimary : const Color(0xFF475569),
      ),
      selectedColor: cs.primary,
      backgroundColor: const Color(0xFFF1F5F9),
      elevation: isSelected ? 4 : 0,
      shadowColor: cs.primary.withOpacity(0.4),
      pressElevation: 0,
      side: BorderSide.none,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      showCheckmark: false,
    );
  }

  // 辅助组件：带刻度和百分比效果的滑动条
  Widget _buildSliderWithLabels({required ColorScheme cs, required double currentValue, required ValueChanged<double> onChanged}) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text("严谨", style: TextStyle(fontSize: 12, color: Colors.grey)),
            Text(
              "${(currentValue * 100).toInt()}% 随机度",
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: cs.primary),
            ),
            const Text("发散", style: TextStyle(fontSize: 12, color: Colors.grey)),
          ],
        ),
        SliderTheme(
          data: SliderThemeData(
            trackHeight: 4,
            activeTrackColor: cs.primary,
            inactiveTrackColor: cs.primary.withOpacity(0.1),
            thumbColor: Colors.white,
            overlayColor: cs.primary.withOpacity(0.1),
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 10, elevation: 3),
          ),
          child: Slider(
            value: currentValue,
            min: 0,
            max: 1,
            divisions: 10,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }

  // 辅助组件：带描述文字的现代开关
  Widget _buildModernSwitch({
    required ColorScheme cs,
    required String label,
    required String subLabel,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
                const SizedBox(height: 4),
                Text(subLabel, style: TextStyle(fontSize: 12, color: Colors.grey[600])),
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeColor: Colors.white,
            activeTrackColor: cs.primary,
          ),
        ],
      ),
    );
  }
}