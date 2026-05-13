import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zhuyu_ui/features/home/providers/assistant_provider.dart';

class SessionDrawer extends ConsumerWidget {
  const SessionDrawer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(assistantProvider);
    final cs = Theme.of(context).colorScheme;
    final notifier = ref.read(assistantProvider.notifier);

    return Drawer(
      width: MediaQuery.of(context).size.width * 0.75, // 限制宽度，比例更协调
      backgroundColor: Colors.white,
      child: Column(
        children: [
          // --- 1. 瘦身后的头部：视觉更开阔 ---
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(20, 60, 20, 24),
            decoration: BoxDecoration(
              color: cs.primary.withOpacity(0.04),
              border: Border(bottom: BorderSide(color: cs.primary.withOpacity(0.08))),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.history_edu_rounded, color: cs.primary, size: 36),
                const SizedBox(height: 16),
                const Text('会话历史记录', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black87)),
                const SizedBox(height: 4),
                Text('共存储了 ${state.sessions.length} 段重要对话', style: TextStyle(fontSize: 12, color: Colors.grey[600])),
              ],
            ),
          ),

          // --- 2. 核心修改：点击不创建，仅重置状态 ---
          Material(
            color: Colors.white,
            child: ListTile(
              onTap: () {
                notifier.selectSession(null);
                Navigator.pop(context);
              },
              // 核心修改：如果当前 ID 是 null，说明就在“新对话”状态，让它变蓝高亮
              selected: state.currentSessionId == null,
              selectedTileColor: cs.primaryContainer,
              leading: Icon(
                  Icons.add_circle_outline_rounded,
                  color: state.currentSessionId == null ? cs.primary : Colors.grey
              ),
              title: Text(
                  '开启新对话',
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: state.currentSessionId == null ? cs.primary : Colors.black87
                  )
              ),
              subtitle: const Text('咨询新的工程规范问题', style: TextStyle(fontSize: 11)),
            ),
          ),
          const Divider(height: 1),

          // --- 3. 滑动列表：支持无限滑动查看 ---
          Expanded(
            child: state.isSessionLoading
                ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                : ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: state.sessions.length,
              itemBuilder: (context, index) {
                final session = state.sessions[index];
                final isSelected = state.currentSessionId == session.sessionId;

                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  child: ListTile(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    key: ValueKey(session.sessionId),
                    selected: isSelected,
                    selectedTileColor: cs.primaryContainer.withOpacity(0.6),
                    leading: Icon(
                        Icons.chat_bubble_outline_rounded,
                        size: 18,
                        color: isSelected ? cs.primary : Colors.grey[400]
                    ),
                    title: Text(
                      session.title,
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                          color: isSelected ? cs.primary : Colors.black87
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      "${session.createdAt.month}月${session.createdAt.day}日 ${session.createdAt.hour.toString().padLeft(2, '0')}:${session.createdAt.minute.toString().padLeft(2, '0')}",
                      style: const TextStyle(fontSize: 10, color: Colors.grey),
                    ),
                    onTap: () {
                      notifier.selectSession(session.sessionId);
                      Navigator.pop(context);
                    },
                    // 长按删除功能保留
                    onLongPress: () => _showDeleteDialog(context, notifier, session.sessionId),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _showDeleteDialog(BuildContext context, AssistantNotifier notifier, int id) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text("删除确认", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        content: const Text("这条历史记录将被永久移除，确定吗？", style: TextStyle(fontSize: 14)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("取消", style: TextStyle(color: Colors.grey))),
          TextButton(
            onPressed: () {
              notifier.deleteSession(id);
              Navigator.pop(ctx);
            },
            child: const Text("确定", style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}