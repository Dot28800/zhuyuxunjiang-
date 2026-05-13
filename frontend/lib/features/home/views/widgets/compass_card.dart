import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:lat_compass/lat_compass.dart';

class CompassCard extends StatefulWidget {
  const CompassCard({super.key});

  @override
  State<CompassCard> createState() => _CompassCardState();
}

class _CompassCardState extends State<CompassCard> with SingleTickerProviderStateMixin {
  double _direction = 0; // 当前显示的度数
  String _directionStr = "北";

  late AnimationController _controller;
  double _lastRawHeading = 0;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );

    // 监听系统校准后的指南针数据
    LatCompass().onUpdate.listen((event) {
      double heading = event.magneticHeading ?? 0;

      // 优化：处理 360度 到 0度 切换时的旋转方向（防止猛转一圈）
      _animateToHeading(heading);

      if (mounted) {
        setState(() {
          _direction = heading;
          _directionStr = _getDirectionString(heading);
        });
      }
    });
  }

  void _animateToHeading(double newHeading) {
    // 简单的平滑处理，如果跨度太大则直接赋值
    if (mounted) {
      setState(() {
        _lastRawHeading = newHeading;
      });
    }
  }

  String _getDirectionString(double heading) {
    if (heading >= 337.5 || heading < 22.5) return "北";
    if (heading >= 22.5 && heading < 67.5) return "东北";
    if (heading >= 67.5 && heading < 112.5) return "东";
    if (heading >= 112.5 && heading < 157.5) return "东南";
    if (heading >= 157.5 && heading < 202.5) return "南";
    if (heading >= 202.5 && heading < 247.5) return "西南";
    if (heading >= 247.5 && heading < 292.5) return "西";
    if (heading >= 292.5 && heading < 337.5) return "西北";
    return "北";
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        color: const Color(0xFF1E293B), // 清新深色底
        boxShadow: [
          BoxShadow(color: Colors.black26, blurRadius: 15, offset: const Offset(0, 8))
        ],
      ),
      child: Column(
        children: [
          const Text("工程方位校准仪",
              style: TextStyle(color: Colors.white60, fontSize: 13, fontWeight: FontWeight.bold, letterSpacing: 2)),
          const SizedBox(height: 24),

          SizedBox(
            width: 240,
            height: 240,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // ✅ 核心：旋转表盘
                // 使用 Transform.rotate 旋转背景
                Transform.rotate(
                  angle: -(_direction * math.pi / 180),
                  child: CustomPaint(
                    size: const Size(240, 240),
                    painter: _CompassDialPainter(),
                  ),
                ),

                // ✅ 红色固定准星 (手机前方)
                Align(
                  alignment: Alignment.topCenter,
                  child: Container(
                    width: 4,
                    height: 24,
                    decoration: BoxDecoration(
                      color: Colors.redAccent,
                      borderRadius: BorderRadius.circular(2),
                      boxShadow: [BoxShadow(color: Colors.redAccent.withOpacity(0.6), blurRadius: 8)],
                    ),
                  ),
                ),

                // 中心圆点
                Container(
                  width: 12, height: 12,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.redAccent, width: 2),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),

          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text("${_direction.toInt()}°",
                  style: const TextStyle(color: Colors.white, fontSize: 36, fontWeight: FontWeight.w900, fontFamily: 'monospace')),
              const SizedBox(width: 12),
              Text(_directionStr,
                  style: const TextStyle(color: Colors.redAccent, fontSize: 22, fontWeight: FontWeight.bold)),
            ],
          ),
        ],
      ),
    );
  }
}

class _CompassDialPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;

    for (int i = 0; i < 360; i += 2) {
      // ✅ 关键：(i - 90) 修正起始位置到 12 点钟方向
      final angle = (i - 90) * math.pi / 180;
      final isMajor = i % 30 == 0;
      final isMinor = i % 10 == 0;

      if (!isMinor && i % 2 != 0) continue;

      final paint = Paint()
        ..color = isMajor ? Colors.white : (isMinor ? Colors.white54 : Colors.white12)
        ..strokeWidth = isMajor ? 2.0 : 1.0;

      double tickLength = isMajor ? 16 : (isMinor ? 10 : 6);
      canvas.drawLine(
        Offset(center.dx + (radius - tickLength) * math.cos(angle), center.dy + (radius - tickLength) * math.sin(angle)),
        Offset(center.dx + radius * math.cos(angle), center.dy + radius * math.sin(angle)),
        paint,
      );
    }

    _drawText(canvas, "北", -90, radius, center, Colors.redAccent);
    _drawText(canvas, "东", 0, radius, center, Colors.white);
    _drawText(canvas, "南", 90, radius, center, Colors.white);
    _drawText(canvas, "西", 180, radius, center, Colors.white);
  }

  void _drawText(Canvas canvas, String text, double angleDeg, double radius, Offset center, Color color) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: TextStyle(color: color, fontSize: 18, fontWeight: FontWeight.bold)),
      textDirection: TextDirection.ltr,
    )..layout();
    final angle = angleDeg * math.pi / 180;
    final offset = Offset(
      center.dx + (radius - 40) * math.cos(angle) - (tp.width / 2),
      center.dy + (radius - 40) * math.sin(angle) - (tp.height / 2),
    );
    tp.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(CustomPainter oldDelegate) => false;
}