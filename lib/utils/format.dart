import 'package:flutter/widgets.dart';

/// Makes sizes match the screen width.
///
/// The design was made for a phone 390 points wide. On a wider phone every
/// size grows a little, and on a narrower phone it shrinks a little.
///
/// Use it like this:
///   final scaled = ScreenScale.of(context);
///   Text('Hi', style: TextStyle(fontSize: scaled(14)));
class ScreenScale {
  static const double designWidth = 390;

  /// How much bigger (or smaller) this screen is than the design.
  final double factor;
  const ScreenScale(this.factor);

  factory ScreenScale.of(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    if (screenWidth <= 0) return const ScreenScale(1);
    return ScreenScale(screenWidth / designWidth);
  }

  /// Returns [designSize] adjusted for this screen, rounded to a whole
  /// number and never smaller than 1.
  double call(num designSize) {
    final size = (designSize * factor).roundToDouble();
    return size.clamp(1, double.infinity);
  }
}

/// "1h 5m", "12m 3s", "40s", "0m" — the formatMs used across the RN screens.
String formatMs(int ms) {
  final totalSeconds = ms ~/ 1000;
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  if (hours > 0) return '${hours}h ${minutes}m';
  if (minutes > 0 && seconds > 0) return '${minutes}m ${seconds}s';
  if (minutes > 0) return '${minutes}m';
  if (seconds > 0) return '${seconds}s';
  return '0m';
}

/// Minutes-resolution variant used on profile/friend-profile.
String formatHmCoarse(int ms) {
  final totalMinutes = ms ~/ 60000;
  final hours = totalMinutes ~/ 60;
  final minutes = totalMinutes % 60;
  if (hours > 0 && minutes > 0) return '${hours}h ${minutes}m';
  if (hours > 0) return '${hours}h';
  if (minutes > 0) return '${minutes}m';
  return '0m';
}

/// 7 -> "07". Used for clock times.
String two(int number) => number.toString().padLeft(2, '0');

/// "2026년 11월 25일"
String formatKDate(DateTime date) =>
    '${date.year}년 ${date.month}월 ${date.day}일';

/// "3:07 PM"
String formatClock(DateTime time) {
  var hour12 = time.hour % 12;
  if (hour12 == 0) hour12 = 12; // 12 PM and 12 AM, not 0
  final amPm = time.hour >= 12 ? 'PM' : 'AM';
  return '$hour12:${two(time.minute)} $amPm';
}

/// "Paul Harrison" -> "PH". At most two letters.
String initialsOf(String name) {
  final words = name.split(' ').where((word) => word.isNotEmpty);
  final firstLetters = words.map((word) => word.characters.first).join();
  return firstLetters.toUpperCase().characters.take(2).toString();
}

const _weekdaysKo = ['월요일', '화요일', '수요일', '목요일', '금요일', '토요일', '일요일'];

/// '월요일', '화요일', ... for the given date.
String weekdayKo(DateTime date) => _weekdaysKo[date.weekday - 1];
