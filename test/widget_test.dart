import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/services/stats.dart';
import 'package:monotask/services/storage.dart';
import 'package:monotask/utils/format.dart';

void main() {
  test('formatMs matches the RN formatter', () {
    expect(formatMs(0), '0m');
    expect(formatMs(42 * 1000), '42s');
    expect(formatMs(5 * 60 * 1000), '5m');
    expect(formatMs((5 * 60 + 3) * 1000), '5m 3s');
    expect(formatMs((2 * 3600 + 7 * 60 + 9) * 1000), '2h 7m');
  });

  test('formatHmCoarse', () {
    expect(formatHmCoarse(59 * 1000), '0m');
    expect(formatHmCoarse(3600 * 1000), '1h');
    expect(formatHmCoarse(90 * 60 * 1000), '1h 30m');
  });

  test('streak counts consecutive days ending today', () {
    final today = startOfDay(DateTime.now().millisecondsSinceEpoch);
    Session at(int dayStart) => Session(id: '$dayStart', startTime: dayStart + 3600000, durationMs: 1000);
    final sessions = [at(today), at(prevDay(today)), at(prevDay(prevDay(prevDay(today))))];
    expect(streakFrom(dailyTotals(sessions)), 2);
    expect(streakFrom(dailyTotals([at(prevDay(today))])), 0);
  });

  test('weekMonday returns Monday 00:00', () {
    final m = weekMonday(DateTime(2026, 11, 25, 15)); // Wednesday
    expect(m, DateTime(2026, 11, 23));
    expect(weekMonday(DateTime(2026, 11, 29)), DateTime(2026, 11, 23)); // Sunday
  });

  test('initialsOf', () {
    expect(initialsOf('Paul Harrison'), 'PH');
    expect(initialsOf('홍길동'), '홍');
  });
}
