import 'package:flutter/material.dart';

import 'common.dart';

/// components/LoginRequiredModal.tsx. Resolves true when "프로필로 가기" is tapped.
Future<bool> showLoginRequired(BuildContext context) async {
  final goToProfile = await showCardDialog<bool>(
    context,
    builder: (ctx) {
      final colors = ctx.colors;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '로그인이 필요해요',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: colors.text,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '집중 세션을 저장하려면 먼저 로그인해주세요.\n프로필 화면에서 로그인할 수 있어요.',
            style: TextStyle(
              fontSize: 14,
              height: 21 / 14,
              color: colors.textMuted,
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: DialogButton(
                  label: '취소',
                  onTap: () => Navigator.of(ctx).pop(false),
                  background: colors.primarySoft,
                  foreground: colors.primaryDark,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DialogButton(
                  label: '프로필로 가기',
                  onTap: () => Navigator.of(ctx).pop(true),
                  background: colors.primary,
                  foreground: colors.onPrimary,
                ),
              ),
            ],
          ),
        ],
      );
    },
  );
  return goToProfile == true;
}
