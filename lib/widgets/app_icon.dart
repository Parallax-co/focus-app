// App icons, drawn with Flutter's built-in Material icons (rounded style).
// Screens refer to icons by name (e.g. 'home', 'time-outline'); this maps
// each name to a Material icon so call sites don't need to change.
import 'package:flutter/material.dart';

String _normalize(String name) {
  var iconName = name;
  if (iconName.endsWith('-outline')) {
    iconName = iconName.substring(0, iconName.length - 8);
  }
  if (iconName.endsWith('-o')) {
    iconName = iconName.substring(0, iconName.length - 2);
  }
  return iconName;
}

const Map<String, IconData> _icons = {
  'home': Icons.home_rounded,
  'house.fill': Icons.home_rounded,
  'book': Icons.menu_book_rounded,
  'stats': Icons.bar_chart_rounded,
  'stats-chart': Icons.bar_chart_rounded,
  'bar-chart': Icons.bar_chart_rounded,
  'user': Icons.person_rounded,
  'person': Icons.person_rounded,
  'user-not-found': Icons.person_off_rounded,
  'lock': Icons.lock_rounded,
  'close': Icons.close_rounded,
  'close-circle': Icons.cancel_rounded,
  'checkmark': Icons.check_rounded,
  'chevron-forward': Icons.chevron_right_rounded,
  'chevron-right': Icons.chevron_right_rounded,
  'chevron-back': Icons.chevron_left_rounded,
  'arrow-back': Icons.arrow_back_rounded,
  'time': Icons.schedule_rounded,
  'clock': Icons.schedule_rounded,
  'history': Icons.history_rounded,
  'calendar': Icons.calendar_today_rounded,
  'calendar-check': Icons.event_available_rounded,
  'image': Icons.image_rounded,
  'trash': Icons.delete_outline_rounded,
  'create': Icons.edit_rounded,
  'pencil': Icons.edit_rounded,
  'help-circle': Icons.help_outline_rounded,
  'information-circle': Icons.info_outline_rounded,
  'alert-circle': Icons.error_outline_rounded,
  'play': Icons.play_arrow_rounded,
  'flame': Icons.local_fire_department_rounded,
  'fire': Icons.local_fire_department_rounded,
  'sparkles': Icons.auto_awesome_rounded,
  'refresh': Icons.refresh_rounded,
  'add': Icons.add_rounded,
  'notifications': Icons.notifications_none_rounded,
  'bell': Icons.notifications_none_rounded,
  'bellOff': Icons.notifications_off_outlined,
  'log-out': Icons.logout_rounded,
  'sign-out': Icons.logout_rounded,
  'sunny': Icons.light_mode_rounded,
  'moon': Icons.dark_mode_rounded,
  'phone-portrait': Icons.smartphone_rounded,
  'leaf': Icons.eco_rounded,
  'flash': Icons.bolt_rounded,
  'bulb': Icons.lightbulb_outline_rounded,
  'paint-brush': Icons.palette_outlined,
  'search': Icons.search_rounded,
  'people': Icons.group_rounded,
  'group': Icons.group_rounded,
  'users': Icons.group_rounded,
  'globe': Icons.public_rounded,
  'trophy': Icons.emoji_events_rounded,
  'flag': Icons.flag_rounded,
  'contract': Icons.task_alt_rounded,
  'target': Icons.track_changes_rounded,
  'ghost': Icons.directions_run_rounded,
  'replay': Icons.slow_motion_video_rounded,
  'remove': Icons.remove_rounded,
  'star': Icons.star_rounded,
  'star-border': Icons.star_border_rounded,
  'trending-up': Icons.trending_up_rounded,
  'trending-down': Icons.trending_down_rounded,
  'coffee': Icons.coffee_rounded,
  'subject': Icons.bookmark_rounded,
  'speed': Icons.speed_rounded,
  'bolt': Icons.bolt_rounded,
  'timelapse': Icons.timelapse_rounded,
};

class AppIcon extends StatelessWidget {
  final String name;
  final double size;
  final Color color;
  const AppIcon(
    this.name, {
    super.key,
    this.size = 24,
    this.color = const Color(0xFF0F1B33),
  });

  @override
  Widget build(BuildContext context) {
    final icon =
        _icons[name] ?? _icons[_normalize(name)] ?? Icons.error_outline_rounded;
    return Icon(icon, size: size, color: color);
  }
}
