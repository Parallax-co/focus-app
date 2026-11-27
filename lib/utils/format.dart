import 'package:flutter/widgets.dart';

/// Responsive scale: RN code sized everything relative to a 390pt-wide screen.
class Rs {
  final double scale;
  const Rs(this.scale);
  factory Rs.of(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    return Rs((w > 0 ? w : 390) / 390);
  }
  double call(num n) => (n * scale).roundToDouble().clamp(1, double.infinity);
}

/// "1h 5m", "12m 3s", "40s", "0m" — the formatMs used across the RN screens.
String formatMs(int ms) {
  final total = ms ~/ 1000;
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  if (h > 0) return '${h}h ${m}m';
  if (m > 0) return s > 0 ? '${m}m ${s}s' : '${m}m';
  return s > 0 ? '${s}s' : '0m';
}

/// Minutes-resolution variant used on profile/friend-profile.
String formatHmCoarse(int ms) {
  final totalMins = ms ~/ 60000;
  final h = totalMins ~/ 60;
  final m = totalMins % 60;
  if (h > 0 && m > 0) return '${h}h ${m}m';
  if (h > 0) return '${h}h';
  if (m > 0) return '${m}m';
  return '0m';
}

String two(int n) => n.toString().padLeft(2, '0');

/// "2026년 11월 25일"
String formatKDate(DateTime d) => '${d.year}년 ${d.month}월 ${d.day}일';

/// "3:07 PM"
String formatClock(DateTime d) {
  final h12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$h12:${two(d.minute)} ${d.hour >= 12 ? 'PM' : 'AM'}';
}

String initialsOf(String name) {
  final parts = name.split(' ').where((p) => p.isNotEmpty);
  final s = parts.map((p) => p.characters.first).join().toUpperCase();
  return s.characters.take(2).toString();
}

const _weekdaysKo = ['월요일', '화요일', '수요일', '목요일', '금요일', '토요일', '일요일'];
String weekdayKo(DateTime d) => _weekdaysKo[d.weekday - 1];
