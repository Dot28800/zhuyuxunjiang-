// lib/features/home/views/home_screen.dart
import '../../../core/services/voice_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart'; // 需要添加此插件
import '../../auth/notifiers/auth_notifier.dart';
import '../providers/background_provider.dart';
import '../providers/theme_provider.dart';
import 'assistant_screen.dart';
import 'memo_screen.dart';
import 'tool_screen.dart'; // 新建页面
import 'profile_screen.dart';
import '../providers/assistant_provider.dart'; // 用于 invalidate 状态
import '../providers/home_index_provider.dart';
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {

  @override
  void initState() {
    super.initState();

    print("🏠 HomeScreen initState");

    Future.microtask(() {
      print("🚀 启动语音服务");
      ref.read(voiceServiceProvider);
    });
  }

  final List<Widget> _pages = [
    const AssistantScreen(),
    const MemoPage(),
    const ToolScreen(), // 第四个栏目
    const ProfilePage(),
  ];

  final List<String> _titles = ['智能助手', '备忘录', '实用工具', '个人中心'];

  // ── 更新公告对话框（时间轴风格）─────────────────────────────
  void _showChangelog(BuildContext context) {
    // 每次发版只需维护这个列表
    const logs = [
      _ChangelogEntry(
        version: 'v1.3.0',
        date: '2025-03-28',
        items: [
          '增加头像修改、用户名编辑等逻辑',
          '增加密码重置修改',
          '增加忘记密码时候找回机制'
        ],
      ),
      _ChangelogEntry(
        version: 'v1.2.0',
        date: '2025-03-11',
        items: [
          '后端RAG检索逻辑优化，提示词加入文档来源',
          '修正指南针方向和实际不一致的问题',
          '修改垂直校验角度偏差问题',
          '语音跳转模块优化，支持自主调节激活响度等参数，适配不同响度环境',
          '修改点击开始新会话仍在原会话下方的问题',
          '修改输入框输入内容过长强制在一行显示的问题，支持动态多行显示',
          '增加光标点击输入框可直接剪切板粘贴的优化',
          '优化支持修改主题颜色，适应个性化喜好'
        ],
      ),
      _ChangelogEntry(
        version: 'v1.1.2',
        date: '2025-03-08',
        items: [
          '增加可选模型范围，支持使用更多模型',
          '增加模型输出未完成前可强行终止回答的逻辑',
        ],
      ),
      _ChangelogEntry(
        version: 'v1.1.1',
        date: '2025-03-07',
        items: [
          '新增语音唤醒、智能跳转功能',
          '增加用户回答可复制'
        ],
      ),
      _ChangelogEntry(
        version: 'v1.1.0',
        date: '2026-03-05',
        items: [
          '新增水平垂直测量仪',
          '新增指南针组件',
          '新增实时天气预报',
        ],
      ),
      _ChangelogEntry(
        version: 'v1.0.0',
        date: '2026-03-02',
        items: [
          '筑语巡匠第一版正式上线',
          '支持规范标准、流程关联、识图鉴别、智能判断四种模式',
          '支持智能交互与语音播报、回答导出',
        ],
      ),
    ];

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        backgroundColor: Colors.white,
        elevation: 0,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── 标题行 ──
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.blueAccent.withOpacity(0.1),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.campaign_outlined,
                        color: Colors.blueAccent, size: 20),
                  ),
                  const SizedBox(width: 12),
                  const Text('更新公告',
                      style: TextStyle(
                          fontSize: 17, fontWeight: FontWeight.bold)),
                  const Spacer(),
                  GestureDetector(
                    onTap: () => Navigator.pop(ctx),
                    child: Icon(Icons.close_rounded,
                        color: Colors.grey[400], size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Divider(color: Colors.grey[100], thickness: 1),
              const SizedBox(height: 4),

              // ── 时间轴内容（可滚动）──
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 320),
                child: SingleChildScrollView(
                  child: Column(
                    children: List.generate(logs.length, (logIdx) {
                      final log = logs[logIdx];
                      final isLast = logIdx == logs.length - 1;
                      return IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // 左侧时间轴轨道
                            SizedBox(
                              width: 24,
                              child: Column(
                                children: [
                                  const SizedBox(height: 4),
                                  // 圆点
                                  Container(
                                    width: 10, height: 10,
                                    decoration: BoxDecoration(
                                      color: logIdx == 0
                                          ? Colors.blueAccent
                                          : Colors.grey[300],
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  // 竖线（最后一条不显示）
                                  if (!isLast)
                                    Expanded(
                                      child: Container(
                                        width: 1.5,
                                        margin: const EdgeInsets.symmetric(
                                            vertical: 3),
                                        color: Colors.grey[200],
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            // 右侧内容
                            Expanded(
                              child: Padding(
                                padding: EdgeInsets.only(
                                    bottom: isLast ? 4 : 16),
                                child: Column(
                                  crossAxisAlignment:
                                  CrossAxisAlignment.start,
                                  children: [
                                    // 版本号 + 日期
                                    Row(
                                      children: [
                                        Text(
                                          log.version,
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.bold,
                                            color: logIdx == 0
                                                ? Colors.blueAccent
                                                : Colors.black87,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          log.date,
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: Colors.grey[400],
                                          ),
                                        ),
                                        if (logIdx == 0) ...[
                                          const SizedBox(width: 6),
                                          Container(
                                            padding:
                                            const EdgeInsets.symmetric(
                                                horizontal: 6,
                                                vertical: 1),
                                            decoration: BoxDecoration(
                                              color: Colors.blueAccent
                                                  .withOpacity(0.1),
                                              borderRadius:
                                              BorderRadius.circular(4),
                                            ),
                                            child: const Text('最新',
                                                style: TextStyle(
                                                    fontSize: 10,
                                                    color: Colors.blueAccent,
                                                    fontWeight:
                                                    FontWeight.bold)),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    // 更新条目
                                    ...log.items.map((item) => Padding(
                                      padding: const EdgeInsets.only(
                                          bottom: 4),
                                      child: Row(
                                        crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                        children: [
                                          Padding(
                                            padding:
                                            const EdgeInsets.only(
                                                top: 5),
                                            child: Container(
                                              width: 4, height: 4,
                                              decoration: BoxDecoration(
                                                color: Colors.grey[400],
                                                shape: BoxShape.circle,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text(item,
                                                style: TextStyle(
                                                    fontSize: 13,
                                                    color:
                                                    Colors.grey[700],
                                                    height: 1.5)),
                                          ),
                                        ],
                                      ),
                                    )),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ),
                ),
              ),

              const SizedBox(height: 12),
              Divider(color: Colors.grey[100], thickness: 1),
              const SizedBox(height: 8),

              // ── 底部按钮 ──
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.blueAccent,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  child: const Text('我已知晓',
                      style: TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w600)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showBackgroundSettings(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (context) => Consumer(
        builder: (context, ref, _) {
          final config = ref.watch(backgroundProvider);

          return AlertDialog(
            title: const Text('背景外观设置', style: TextStyle(fontSize: 18)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 1. 背景图选择预览
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: bgOptions.map((item) {
                    final isSelected = config.path == item['path'];
                    return GestureDetector(
                      onTap: () => ref.read(backgroundProvider.notifier).setPath(item['path']!),
                      child: Container(
                        width: 80,
                        decoration: BoxDecoration(
                          color: isSelected ? Colors.blue.withOpacity(0.1) : Colors.grey[100],
                          border: Border.all(
                              color: isSelected ? Colors.blue : Colors.grey[300]!,
                              width: isSelected ? 2 : 1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // ✅ 修复1：加缩略图预览，path 为空则显示占位色块
                            ClipRRect(
                              borderRadius: const BorderRadius.vertical(top: Radius.circular(9)),
                              child: item['path']!.isEmpty
                                  ? Container(
                                height: 52,
                                color: Colors.blueGrey[50],
                                child: const Center(
                                  child: Icon(Icons.format_paint_outlined,
                                      color: Colors.blueGrey, size: 24),
                                ),
                              )
                                  : Image.asset(
                                item['path']!,
                                height: 52,
                                width: 80,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Container(
                                  height: 52,
                                  color: Colors.grey[200],
                                  child: const Icon(Icons.broken_image_outlined,
                                      color: Colors.grey),
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Text(
                                item['label']!,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: isSelected ? Colors.blue : Colors.black87,
                                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 25),

                // 2. 透明度滑块（仅在有背景时可用）
                Row(
                  children: [
                    const Text("蒙层浓度"),
                    Expanded(
                      child: Slider(
                        value: config.opacity,
                        min: 0.0,
                        max: 1.0,
                        onChanged: config.path.isEmpty ? null : (val) {
                          ref.read(backgroundProvider.notifier).setOpacity(val);
                        },
                      ),
                    ),
                    Text("${(config.opacity * 100).toInt()}%"),
                  ],
                ),
                if (config.path.isEmpty)
                  const Text("当前使用系统主题色", style: TextStyle(fontSize: 12, color: Colors.grey)),
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('确定')),
            ],
          );
        },
      ),
    );
  }

  void _showThemePicker(BuildContext context) {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final currentIdx = ref.watch(themeIndexProvider);
            final currentOpt = kThemeOptions[currentIdx];
            return Dialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              elevation: 0,
              backgroundColor: Colors.white,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // 标题行
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: currentOpt.seed.withOpacity(0.1),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(Icons.palette_outlined,
                              color: currentOpt.seed, size: 20),
                        ),
                        const SizedBox(width: 12),
                        const Text(
                          '选择主题色',
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                        ),
                        const Spacer(),
                        GestureDetector(
                          onTap: () => Navigator.pop(context),
                          child: Icon(Icons.close_rounded,
                              color: Colors.grey[400], size: 20),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Divider(color: Colors.grey[100], thickness: 1),
                    const SizedBox(height: 12),
                    // 3列网格布局
                    GridView.count(
                      shrinkWrap: true,
                      crossAxisCount: 3,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                      childAspectRatio: 1.0,
                      physics: const NeverScrollableScrollPhysics(),
                      children: List.generate(kThemeOptions.length, (i) {
                        final opt = kThemeOptions[i];
                        final isSelected = i == currentIdx;
                        return GestureDetector(
                          onTap: () {
                            ref.read(themeIndexProvider.notifier).setTheme(i);
                            Navigator.pop(context);
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? opt.seed.withOpacity(0.08)
                                  : Colors.grey[50],
                              border: Border.all(
                                color: isSelected ? opt.seed : Colors.grey[200]!,
                                width: isSelected ? 2 : 1,
                              ),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                // 大色块圆 + 选中对勾
                                Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    Container(
                                      width: 36, height: 36,
                                      decoration: BoxDecoration(
                                        color: opt.seed,
                                        shape: BoxShape.circle,
                                        boxShadow: [
                                          BoxShadow(
                                            color: opt.seed.withOpacity(0.35),
                                            blurRadius: 6,
                                            offset: const Offset(0, 2),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (isSelected)
                                      const Icon(Icons.check_rounded,
                                          color: Colors.white, size: 18),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  opt.label,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: isSelected ? opt.seed : Colors.black54,
                                    fontWeight: isSelected
                                        ? FontWeight.bold
                                        : FontWeight.normal,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // 处理扫码逻辑
  void _openScanner(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => Scaffold(
          appBar: AppBar(title: const Text('扫描构件二维码')),
          body: MobileScanner(
            onDetect: (capture) {
              final List<Barcode> barcodes = capture.barcodes;
              if (barcodes.isNotEmpty) {
                final String? code = barcodes.first.rawValue;
                Navigator.pop(context); // 关闭扫描器
                if (code != null) {
                  _showComponentCard(code); // 显示构件卡片
                }
              }
            },
          ),
        ),
      ),
    );
  }

  // 显示构件卡片弹窗
  void _showComponentCard(String code) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: 120,
              decoration: BoxDecoration(
                color: Colors.blueAccent.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.view_in_ar, size: 60, color: Colors.blueAccent),
            ),
            const SizedBox(height: 16),
            Text("构件编号: $code", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
            const SizedBox(height: 8),
            const Text("状态：已进场，待验收", style: TextStyle(color: Colors.green)),
            const Divider(height: 32),
            const Text("安装建议：参照《现场施工文件》图13，确保杯口基础清理完毕后进行吊装。"),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("关闭")),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final index = ref.watch(homeIndexProvider);
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Text(
          _titles[index],
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        // 🚪 退出放左边
        leading: IconButton(
            icon: const Icon(Icons.logout_rounded),
            onPressed: () async {
              final confirm = await showDialog<bool>(
                context: context,
                builder: (_) => AlertDialog(
                  title: const Text("确认退出？"),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text("取消")),
                    TextButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text("退出")),
                  ],
                ),
              );

              if (confirm == true) {
                ref.read(voiceServiceProvider.notifier).stop();
                await ref.read(authNotifierProvider.notifier).logout();
              }
            }
        ),

        // actions 区域替换
        actions: [
          IconButton(
            icon: const Icon(Icons.image_outlined),
            tooltip: '背景设置',
            onPressed: () => _showBackgroundSettings(context, ref),
          ),
          IconButton(
            icon: const Icon(Icons.campaign_outlined),
            tooltip: '更新公告',
            onPressed: () => _showChangelog(context),
          ),
          IconButton(
            icon: const Icon(Icons.palette_outlined),
            tooltip: '切换主题',
            onPressed: () => _showThemePicker(context),
          ),
        ],
      ),
      // ✅ 修复2：读取 backgroundProvider，有背景图时用 Stack 叠加蒙层
      body: Consumer(
        builder: (context, ref, _) {
          final bgConfig = ref.watch(backgroundProvider);
          if (bgConfig.path.isEmpty) {
            return IndexedStack(index: index, children: _pages);
          }
          return Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(bgConfig.path, fit: BoxFit.cover),
              Container(color: Colors.white.withOpacity(bgConfig.opacity)),
              IndexedStack(index: index, children: _pages),
            ],
          );
        },
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) {
          ref.read(homeIndexProvider.notifier).state = i;
        },
        destinations: const [
          NavigationDestination(icon: Icon(Icons.smart_toy_outlined), label: '智能助手'),
          NavigationDestination(icon: Icon(Icons.note_alt_outlined), label: '备忘录'),
          NavigationDestination(icon: Icon(Icons.construction_outlined), label: '实用工具'), // ✅ 新增
          NavigationDestination(icon: Icon(Icons.person_outline), label: '个人中心'),
        ],
      ),
    );
  }


}

/// 单条更新记录数据结构
class _ChangelogEntry {
  final String version;
  final String date;
  final List<String> items;
  const _ChangelogEntry({
    required this.version,
    required this.date,
    required this.items,
  });
}