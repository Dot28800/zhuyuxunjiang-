import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/weather_provider.dart';

class WeatherCard extends ConsumerWidget {
  const WeatherCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {

    final weatherAsync = ref.watch(weatherDataProvider);
    final cs = Theme.of(context).colorScheme;
    // 基于主题主色生成深浅两档渐变色
    final gradientLight = cs.primary;
    final gradientDark = Color.fromARGB(
      255,
      (cs.primary.red * 0.65).round().clamp(0, 255),
      (cs.primary.green * 0.65).round().clamp(0, 255),
      (cs.primary.blue * 0.65).round().clamp(0, 255),
    );

    return weatherAsync.when(
      loading: () => const Center(
        child: Column(
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 10),
            Text("正在定位并获取气象数据..."),
          ],
        ),
      ),

      error: (err, stack) => Center(
        child: Column(
          children: [
            const Icon(Icons.error_outline, color: Colors.red, size: 48),
            const SizedBox(height: 10),
            Text("获取失败: $err"),
            TextButton.icon(
              onPressed: () => ref.invalidate(weatherDataProvider),
              icon: const Icon(Icons.refresh),
              label: const Text("重试"),
            ),
          ],
        ),
      ),

      data: (data) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [gradientLight, gradientDark],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          children: [

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [

                    Text(
                      data.condition,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 4),

                    Row(
                      children: [
                        const Icon(Icons.location_on,
                            color: Colors.white70, size: 14),
                        const SizedBox(width: 4),
                        Text(
                          "${data.location} (${data.coords})",
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 13),
                        ),
                      ],
                    ),
                  ],
                ),

                IconButton(
                  icon: const Icon(Icons.refresh, color: Colors.white70),
                  onPressed: () => ref.invalidate(weatherDataProvider),
                )
              ],
            ),

            const SizedBox(height: 10),

            Text(
              "${data.temp}°C",
              style: const TextStyle(
                color: Colors.white,
                fontSize: 60,
                fontWeight: FontWeight.bold,
              ),
            ),

            const Divider(color: Colors.white24, height: 30),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _item(Icons.water_drop, data.humidity, "湿度"),
                _item(Icons.air, "${data.windScale}级", data.windDir),
                _item(Icons.speed, "${data.windSpeed}km/h", "风速"),
              ],
            ),

            const SizedBox(height: 20),

            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                "👷 巡检建议：${data.advice}",
                style: const TextStyle(color: Colors.white, fontSize: 14),
              ),
            )
          ],
        ),
      ),
    );
  }

  Widget _item(IconData icon, String val, String label) {
    return Column(
      children: [
        Icon(icon, color: Colors.white, size: 24),
        Text(val,
            style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.bold)),
        Text(label,
            style: const TextStyle(color: Colors.white70, fontSize: 12)),
      ],
    );
  }
}