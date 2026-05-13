import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../home/notifiers/user_notifier.dart';
import '../../home/models/user.dart';
import 'dart:async';
import '../../home/providers/background_provider.dart';

const baseUrl = "http://116.62.82.19:5000/api/memo";

class MemoItem {
  final DateTime date;
  final String content;
  final String? title;
  final int status;
  final int? id;

  MemoItem({
    required this.date,
    required this.content,
    this.title,
    this.status = 0,
    this.id,
  });

  Map<String, dynamic> toJson() => {
    'date': '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
    'content': content,
    'title': title,
    'status': status,
    'id': id,
  };

  factory MemoItem.fromJson(Map<String, dynamic> json) => MemoItem(
    date: DateTime.parse(json['date']),
    content: json['content'],
    title: json['title'],
    status: json['status'] ?? 0,
    id: json['id'],
  );
}

class MemoPage extends ConsumerStatefulWidget {
  const MemoPage({super.key});

  @override
  ConsumerState<MemoPage> createState() => _MemoPageState();
}

class _MemoPageState extends ConsumerState<MemoPage> {
  DateTime _selectedDate = DateTime.now();
  DateTime _currentMonth = DateTime.now(); // 控制日历显示月份
  Map<DateTime, List<MemoItem>> _memoMap = {};
  bool _isLoading = true;

  // 判断当天是否有备忘录（用于显示红点）
  bool _hasMemoOnDay(DateTime day) {
    final key = DateTime(day.year, day.month, day.day);
    return _memoMap.containsKey(key) && _memoMap[key]!.isNotEmpty;
  }

  @override
  void initState() {
    super.initState();
    _loadFromCloud();

    ref.listenManual(userNotifierProvider, (prev, next) {
      next.whenData((user) {
        if (user != null) {
          _loadFromCloud();
        }
      });
    });
  }

  Future<void> _loadFromCloud() async {
    String? userId;
    final userState = ref.read(userNotifierProvider);

    userState.when(
      data: (user) {
        if (user != null) {
          userId = user.id.toString();
        }
      },
      loading: () {},
      error: (e, s) {},
    );

    if (userId == null) {
      setState(() => _isLoading = false);
      return;
    }

    try {
      final res = await http.post(
        Uri.parse("$baseUrl/list"),
        headers: {"Content-Type": "application/json"},
        body: json.encode({"user_id": userId}),
      );

      if (res.statusCode == 200) {
        final data = json.decode(res.body);
        final list = data["data"] as List;
        final allMemos = list.map((m) => MemoItem.fromJson(m)).toList();

        _memoMap.clear();
        for (var memo in allMemos) {
          final key = DateTime(memo.date.year, memo.date.month, memo.date.day);
          if (_memoMap[key] == null) _memoMap[key] = [];
          _memoMap[key]!.add(memo);
        }
      }
    } catch (e) {
      print("加载错误: $e");
    }

    setState(() => _isLoading = false);

    // 悬浮今日待办卡片（保留原有逻辑）
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final todoList = _memoMap[today]?.where((m) => m.status == 0).toList() ?? [];

      if (todoList.isEmpty) return;

      OverlayEntry? overlay;
      int index = 0;
      Timer? timer;

      void startTimer() {
        timer?.cancel();
        timer = Timer(const Duration(seconds: 5), () {
          index++;
          if (index >= todoList.length) {
            timer?.cancel();
            overlay?.remove();
            return;
          }
          overlay?.markNeedsBuild();
          startTimer();
        });
      }

      Widget buildCard() {
        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          decoration: BoxDecoration(
            color: Colors.lightBlue[100],
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.lightBlue.withOpacity(0.3),
                blurRadius: 8,
                offset: const Offset(0, 3),
              )
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Icon(Icons.today, color: Color(0xFF0277BD), size: 20),
                  const SizedBox(width: 8),
                  const Text(
                    "今日待办",
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0277BD),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                todoList[index].title ?? "无标题",
                style: const TextStyle(
                  fontSize: 15,
                  color: Color(0xFF01579B),
                  fontWeight: FontWeight.w500,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        );
      }

      overlay = OverlayEntry(
        builder: (context) => SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: Dismissible(
              key: UniqueKey(),
              direction: DismissDirection.up,
              onDismissed: (_) {
                timer?.cancel();
                index++;
                if (index >= todoList.length) {
                  overlay?.remove();
                  return;
                }
                overlay?.markNeedsBuild();
                startTimer();
              },
              child: buildCard(),
            ),
          ),
        ),
      );

      Overlay.of(context).insert(overlay!);
      startTimer();
    });
  }

  Future<void> _saveToCloud(MemoItem memo) async {
    String? userId;
    final userState = ref.read(userNotifierProvider);

    userState.when(
      data: (user) {
        if (user != null) {
          userId = user.id.toString();
        }
      },
      loading: () {},
      error: (e, s) {},
    );

    if (userId == null) return;

    try {
      final Map<String, dynamic> data = memo.toJson();
      data["user_id"] = userId;

      await http.post(
        Uri.parse("$baseUrl/save"),
        headers: {"Content-Type": "application/json"},
        body: json.encode(data),
      );

      _loadFromCloud();
    } catch (e) {
      print("保存失败：$e");
    }
  }

  Future<void> _deleteMemo(MemoItem memo) async {
    print("删除ID: ${memo.id}");
    final confirm = await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("提示"),
        content: const Text("确定删除该备忘录？"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text("取消"),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text("确定", style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    String? userId;
    final userState = ref.read(userNotifierProvider);

    userState.when(
      data: (user) {
        if (user != null) {
          userId = user.id.toString();
        }
      },
      loading: () {},
      error: (e, s) {},
    );

    if (userId == null || memo.id == null) return;

    try {
      await http.post(
        Uri.parse("$baseUrl/delete"),
        headers: {"Content-Type": "application/json"},
        body: json.encode({
          "user_id": userId,
          "id": memo.id!,
        }),
      );
      _loadFromCloud();
    } catch (e) {
      print("删除失败 $e");
    }
  }

  Future<void> _toggleStatus(MemoItem memo) async {
    String? userId;
    final userState = ref.read(userNotifierProvider);

    userState.when(
      data: (user) {
        if (user != null) {
          userId = user.id.toString();
        }
      },
      loading: () {},
      error: (e, s) {},
    );

    if (userId == null || memo.id == null) return;

    try {
      await http.post(
        Uri.parse("$baseUrl/finish"),
        headers: {"Content-Type": "application/json"},
        body: json.encode({
          "user_id": userId,
          "id": memo.id!,
        }),
      );

      setState(() {
        final key = DateTime(memo.date.year, memo.date.month, memo.date.day);
        final index = _memoMap[key]?.indexOf(memo);
        if (index != null && index != -1) {
          _memoMap[key]![index] = MemoItem(
            id: memo.id,
            date: memo.date,
            content: memo.content,
            title: memo.title,
            status: memo.status == 0 ? 1 : 0,
          );
        }
      });
    } catch (e) {
      print("切换状态失败：$e");
    }
  }

  Future<void> _navigateNewBlank(DateTime date) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MemoEditPage(
          date: date,
          memo: null,
        ),
      ),
    );

    if (result is MemoItem) {
      await _saveToCloud(result);
    }
  }

  Future<void> _navigateToEdit(MemoItem memo) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MemoEditPage(
          date: memo.date,
          memo: memo,
        ),
      ),
    );

    if (result is MemoItem) {
      await _saveToCloud(result);
    }
  }

  // 自定义日历组件（支持红点、保留原生交互）
  Widget _buildCustomCalendar() {
    final year = _currentMonth.year;
    final month = _currentMonth.month;
    final firstDayOfMonth = DateTime(year, month, 1);
    final lastDayOfMonth = DateTime(year, month + 1, 0);
    final firstWeekday = firstDayOfMonth.weekday; // 1=周一,7=周日
    final daysInMonth = lastDayOfMonth.day;

    // 星期标题
    final weekDays = ["一", "二", "三", "四", "五", "六", "日"];

    return Column(
      children: [
        // 月份切换栏
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                icon: const Icon(Icons.chevron_left),
                onPressed: () {
                  setState(() {
                    _currentMonth = DateTime(_currentMonth.year, _currentMonth.month - 1);
                  });
                },
              ),
              Text(
                "$year年$month月",
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
              IconButton(
                icon: const Icon(Icons.chevron_right),
                onPressed: () {
                  setState(() {
                    _currentMonth = DateTime(_currentMonth.year, _currentMonth.month + 1);
                  });
                },
              ),
            ],
          ),
        ),
        // 星期标题行
        Row(
          children: weekDays.map((day) {
            return Expanded(
              child: Center(
                child: Text(
                  day,
                  style: const TextStyle(fontSize: 14, color: Colors.grey),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 8),
        // 日期网格
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            childAspectRatio: 1.0,
          ),
          itemCount: firstWeekday - 1 + daysInMonth,
          itemBuilder: (context, index) {
            // 前面空白占位
            if (index < firstWeekday - 1) {
              return const SizedBox();
            }
            // 日期计算
            final day = index - (firstWeekday - 1) + 1;
            final date = DateTime(year, month, day);
            final isSelected = date.year == _selectedDate.year &&
                date.month == _selectedDate.month &&
                date.day == _selectedDate.day;
            final hasMemo = _hasMemoOnDay(date);
            final isToday = date.year == DateTime.now().year &&
                date.month == DateTime.now().month &&
                date.day == DateTime.now().day;

            return GestureDetector(
              onTap: () {
                setState(() {
                  _selectedDate = date;
                });
              },
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // 日期数字
                  Container(
                    margin: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: isSelected ? Colors.blue : Colors.transparent,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Text(
                        "$day",
                        style: TextStyle(
                          fontSize: 16,
                          color: isSelected
                              ? Colors.white
                              : isToday
                              ? Colors.blue
                              : Colors.black87,
                          fontWeight: isSelected || isToday ? FontWeight.bold : FontWeight.normal,
                        ),
                      ),
                    ),
                  ),
                  // 红点标记（有备忘录时显示）
                  if (hasMemo)
                    Positioned(
                      bottom: 4,
                      child: Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                          color: Colors.red,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final bgConfig = ref.watch(backgroundProvider);
    return Scaffold(
      backgroundColor: bgConfig.path.isNotEmpty ? Colors.transparent : null,
      appBar: null,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
        children: [
          // 替换为自定义日历（带红点）
          _buildCustomCalendar(),
          const Divider(height: 1),
          Expanded(child: _buildMemoList()),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _navigateNewBlank(_selectedDate),
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _buildMemoList() {
    final key = DateTime(_selectedDate.year, _selectedDate.month, _selectedDate.day);
    final memos = _memoMap[key] ?? [];
    final themeCardColor = Theme.of(context).cardColor;
    if (memos.isEmpty) {
      return const Center(child: Text("暂无记录，点击 + 新建"));
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: memos.length,
      itemBuilder: (_, i) {
        final m = memos[i];
        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          color: themeCardColor.withOpacity(0.65),
          child: ListTile(
            title: Text(
              m.title ?? "无标题",
              style: TextStyle(
                decoration: m.status == 1 ? TextDecoration.lineThrough : null,
                color: m.status == 1 ? Colors.grey : null,
              ),
            ),
            subtitle: Text(
              m.content,
              style: TextStyle(
                decoration: m.status == 1 ? TextDecoration.lineThrough : null,
                color: m.status == 1 ? Colors.grey : null,
              ),
            ),
            onTap: () => _navigateToEdit(m),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: m.status == 0
                      ? const Icon(Icons.horizontal_rule, color: Colors.white, size: 18)
                      : const Icon(Icons.check, color: Colors.white, size: 18),
                  style: IconButton.styleFrom(
                    backgroundColor: m.status == 0 ? Colors.amber[600] : Colors.teal,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                    minimumSize: const Size(24, 24),
                  ),
                  onPressed: () => _toggleStatus(m),
                ),
                IconButton(
                  icon: const Icon(Icons.delete, color: Colors.red),
                  onPressed: () => _deleteMemo(m),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class MemoEditPage extends StatelessWidget {
  final DateTime date;
  final MemoItem? memo;

  const MemoEditPage({
    super.key,
    required this.date,
    this.memo,
  });

  @override
  Widget build(BuildContext context) {
    final titleController = TextEditingController(
      text: memo?.title ?? "",
    );
    final contentController = TextEditingController(
      text: memo?.content ?? "",
    );

    return Scaffold(
      appBar: AppBar(
        title: Center(
          child: Text("${date.year}年${date.month}月${date.day}日"),
        ),
        centerTitle: true,
        actions: [
          TextButton(
            onPressed: () {
              final newMemo = MemoItem(
                id: memo?.id,
                date: date,
                title: titleController.text.trim(),
                content: contentController.text.trim(),
                status: memo?.status ?? 0,
              );
              Navigator.pop(context, newMemo);
            },
            child: const Text("保存", style: TextStyle(fontSize: 16, color: Colors.blue)),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            TextField(
              controller: titleController,
              decoration: const InputDecoration(labelText: "标题"),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: contentController,
              decoration: const InputDecoration(labelText: "内容"),
              maxLines: 5,
            ),
          ],
        ),
      ),
    );
  }
}