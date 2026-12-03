// 하루 목표 sheet: pick the daily focus goal in 30-minute steps (30분–8시간).
// Opened from the profile's 하루 목표 row and the goal ring on home.
import 'package:flutter/material.dart';

import '../services/user_profile.dart';
import '../theme/themes.dart';
import 'common.dart';

const _step = 30 * 60000;
const _min = 30 * 60000;
const _max = 8 * 60 * 60000;

Future<void> showGoalSheet(BuildContext context) =>
    showAppSheet(context, builder: (_) => const _GoalSheet());

class _GoalSheet extends StatefulWidget {
  const _GoalSheet();
  @override
  State<_GoalSheet> createState() => _GoalSheetState();
}

class _GoalSheetState extends State<_GoalSheet> {
  late int _ms = dailyGoalMs.value;
  bool _saving = false;

  void _set(int v) => setState(() => _ms = v.clamp(_min, _max));

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    Widget stepBtn(IconData icon, int delta) => Tap(
      onTap: () => _set(_ms + delta),
      child: Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.7),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: 26, color: colors.onSecondary),
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '하루 목표',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: colors.text,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '매일 채우고 싶은 집중 시간을 정해요',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: colors.textFaint,
          ),
        ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: colors.secondary,
            borderRadius: BorderRadius.circular(kSharp),
          ),
          child: Row(
            children: [
              stepBtn(Icons.remove_rounded, -_step),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      goalLabel(_ms),
                      style: TextStyle(
                        fontSize: 40,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -1.2,
                        color: colors.onSecondary,
                      ),
                    ),
                    Text(
                      '30분 단위',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: colors.onSecondary.withValues(alpha: 0.6),
                      ),
                    ),
                  ],
                ),
              ),
              stepBtn(Icons.add_rounded, _step),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            for (final h in [1, 2, 3, 4, 5]) ...[
              if (h > 1) const SizedBox(width: 8),
              Expanded(
                child: Tap(
                  onTap: () => _set(h * 3600000),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _ms == h * 3600000
                          ? colors.primary
                          : colors.surface,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '$h시간',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: _ms == h * 3600000
                            ? colors.onPrimary
                            : colors.text,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Icon(Icons.info_outline_rounded, size: 16, color: colors.textFaint),
            const SizedBox(width: 6),
            Text(
              '연속 기록은 목표를 채운 날에만 이어져요.',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: colors.textFaint,
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Tap(
          onTap: _saving
              ? null
              : () async {
                  setState(() => _saving = true);
                  try {
                    await saveDailyGoal(_ms);
                  } finally {
                    if (context.mounted) Navigator.of(context).pop();
                  }
                },
          child: Container(
            height: 56,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.primary,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              _saving ? '저장 중...' : '저장하기',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: colors.onPrimary,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
