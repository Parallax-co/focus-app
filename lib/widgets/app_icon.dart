// Port of components/AppIcon.tsx + MonoIcon.tsx: hand-drawn 24×24 stroke icons.
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

String _hex(Color c) {
  final argb = c.toARGB32();
  final rgb = (argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0');
  return '#$rgb';
}

String _normalize(String name) => name.replaceAll('-outline', '').replaceAll('-o', '');

String _body(String rawName, String c, double o) {
  final n = _normalize(rawName);
  String p(String d, [double w = 2.2, bool join = true]) =>
      '<path d="$d" stroke="$c" stroke-opacity="$o" stroke-width="$w" stroke-linecap="round"${join ? ' stroke-linejoin="round"' : ''} fill="none"/>';
  String l(num x1, num y1, num x2, num y2, [double w = 2.2]) =>
      '<line x1="$x1" y1="$y1" x2="$x2" y2="$y2" stroke="$c" stroke-opacity="$o" stroke-width="$w" stroke-linecap="round"/>';
  String ci(num cx, num cy, num r, [double w = 2.2]) =>
      '<circle cx="$cx" cy="$cy" r="$r" stroke="$c" stroke-opacity="$o" stroke-width="$w" fill="none"/>';
  String rect(num x, num y, num w, num h, num rx) =>
      '<rect x="$x" y="$y" width="$w" height="$h" rx="$rx" stroke="$c" stroke-opacity="$o" stroke-width="2.2" fill="none"/>';

  switch (n) {
    case 'home':
    case 'house.fill':
      return p('M4 11.2L12 4L20 11.2') + p('M6.8 10.2V20H17.2V10.2') + p('M10 20V15H14V20');
    case 'book':
      return p('M5 5.5C5 4.7 5.7 4 6.5 4H19V18.5H6.5C5.7 18.5 5 19.2 5 20V5.5Z') +
          p('M5 20C5 19.2 5.7 18.5 6.5 18.5H19') +
          l(8, 8, 16, 8);
    case 'stats':
    case 'stats-chart':
    case 'bar-chart':
      return l(5, 20, 20, 20) + rect(6.5, 11, 2.8, 6, 1.2) + rect(11, 7, 2.8, 10, 1.2) + rect(15.5, 4, 2.8, 13, 1.2);
    case 'user':
    case 'person':
      return ci(12, 8, 3.5) + p('M5.5 20C6.4 16.8 8.8 15 12 15C15.2 15 17.6 16.8 18.5 20');
    case 'lock':
      return rect(5, 10, 14, 10, 3) + p('M8.2 10V7.8C8.2 5.7 9.8 4 12 4C14.2 4 15.8 5.7 15.8 7.8V10', 2.2, false) + l(12, 14, 12, 16.5);
    case 'close':
    case 'close-circle':
      return (rawName.contains('circle') ? ci(12, 12, 8) : '') + l(8, 8, 16, 16, 2.4) + l(16, 8, 8, 16, 2.4);
    case 'checkmark':
      return '<polyline points="5,12.5 10,17.2 19,6.8" stroke="$c" stroke-opacity="$o" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round" fill="none"/>';
    case 'chevron-forward':
    case 'chevron-right':
      return p('M9 5L16 12L9 19', 2.4);
    case 'chevron-back':
    case 'arrow-back':
      return p('M15 5L8 12L15 19', 2.4);
    case 'time':
    case 'clock':
      return ci(12, 12, 8) + p('M12 7.5V12L15.2 14');
    case 'calendar':
    case 'calendar-check':
      return rect(5, 6, 14, 13, 2.5) + l(8, 4, 8, 8) + l(16, 4, 16, 8) + l(5, 10, 19, 10);
    case 'image':
      return rect(5, 5, 14, 14, 3) +
          '<circle cx="9" cy="9" r="1.2" fill="$c" fill-opacity="$o"/>' +
          p('M7 17L11 13L13.5 15.5L15.2 13.8L18 17');
    case 'trash':
      return p('M5 7H19') + p('M9 7V5H15V7') + p('M8 10V19H16V10');
    case 'create':
    case 'pencil':
      return p('M15.5 4.5L19.5 8.5L8 20H4V16L15.5 4.5Z') + l(13.5, 6.5, 17.5, 10.5);
    case 'help-circle':
    case 'information-circle':
    case 'alert-circle':
      return ci(12, 12, 8) + l(12, 16.5, 12, 16.6, 2.8) + p('M10 9.4C10.4 8.5 11.1 8 12.2 8C13.5 8 14.4 8.8 14.4 10C14.4 11.5 12.6 11.8 12.3 13.3', 2.2, false);
    case 'play':
      return '<path d="M8 5.5L18 12L8 18.5V5.5Z" fill="$c" fill-opacity="$o"/>';
    case 'flame':
    case 'fire':
      return p('M12 21C8.5 21 6 18.6 6 15.2C6 12.5 7.6 10.8 9.1 9.2C10.2 8 11.2 6.8 11.2 5C14.2 6.4 17.5 9.7 17.5 14.8C17.5 18.5 15.2 21 12 21Z');
    case 'sparkles':
      return '<path d="M12 3L13.6 8.4L19 10L13.6 11.6L12 17L10.4 11.6L5 10L10.4 8.4L12 3Z" stroke="$c" stroke-opacity="$o" stroke-width="2.1" stroke-linejoin="round" fill="none"/>'
          '<path d="M18 15L18.7 17.3L21 18L18.7 18.7L18 21L17.3 18.7L15 18L17.3 17.3L18 15Z" stroke="$c" stroke-opacity="$o" stroke-width="1.8" stroke-linejoin="round" fill="none"/>';
    case 'refresh':
      return p('M18 8C16.8 6.2 14.8 5 12.5 5C8.9 5 6 7.9 6 11.5', 2.2, false) +
          p('M18 5V8H15') +
          p('M6 16C7.2 17.8 9.2 19 11.5 19C15.1 19 18 16.1 18 12.5', 2.2, false) +
          p('M6 19V16H9');
    case 'add':
      return l(12, 5, 12, 19, 2.4) + l(5, 12, 19, 12, 2.4);
    case 'notifications':
    case 'bell':
      return p('M8 17H16', 2.2, false) +
          p('M6.5 17C7.3 15.8 7.8 14.5 7.8 12.8V10C7.8 7.8 9.4 6.2 12 6.2C14.6 6.2 16.2 7.8 16.2 10V12.8C16.2 14.5 16.7 15.8 17.5 17') +
          p('M10.3 20C10.7 20.6 11.2 21 12 21C12.8 21 13.3 20.6 13.7 20', 2.2, false);
    case 'log-out':
    case 'sign-out':
      return p('M10 5H6V19H10') + p('M13 12H20', 2.2, false) + p('M17 8L21 12L17 16');
    case 'sunny':
      return ci(12, 12, 4) + l(12, 3, 12, 5) + l(12, 19, 12, 21) + l(3, 12, 5, 12) + l(19, 12, 21, 12);
    case 'moon':
      return '<path d="M18.5 15.5C17.2 16.4 15.8 16.8 14.2 16.8C10.3 16.8 7.2 13.7 7.2 9.8C7.2 8.2 7.6 6.8 8.5 5.5C5.9 6.7 4 9.4 4 12.5C4 16.6 7.4 20 11.5 20C14.6 20 17.3 18.1 18.5 15.5Z" stroke="$c" stroke-opacity="$o" stroke-width="2.2" stroke-linejoin="round" fill="none"/>';
    case 'phone-portrait':
      return rect(7, 3.5, 10, 17, 2.5) + l(11, 17, 13, 17);
    case 'leaf':
      return p('M19 5C12 5 6 9.5 6 15.5C6 17.8 7.7 19 9.7 19C15.7 19 19 12 19 5Z') + p('M6 19C8.5 14.5 11.5 11.5 16 9', 2.2, false);
    case 'flash':
      return p('M13 3L6 13H11L10 21L18 10H13L13 3Z');
    case 'bulb':
      return '<path d="M8 11C8 8.8 9.8 7 12 7C14.2 7 16 8.8 16 11C16 12.5 15.2 13.7 14 14.5V17H10V14.5C8.8 13.7 8 12.5 8 11Z" stroke="$c" stroke-opacity="$o" stroke-width="2.2" stroke-linejoin="round" fill="none"/>' +
          l(10, 20, 14, 20);
    case 'paint-brush':
      return p('M14 6L18 10L10 18C8.5 19.5 6 19 5 20C6 18 4.5 16.5 6 15L14 6Z') + p('M15 5L19 9', 2.2, false);
    case 'history':
      return p('M7 8H4V5') + p('M5 8C6.5 5.5 9.1 4 12 4C16.4 4 20 7.6 20 12C20 16.4 16.4 20 12 20C9.3 20 6.9 18.7 5.5 16.7', 2.2, false) + p('M12 8V12L15 14');
    case 'search':
      return ci(10.5, 10.5, 6.5) + l(15.3, 15.3, 20, 20);
    case 'people':
    case 'group':
    case 'users':
      return ci(9, 8, 2.8) +
          p('M4 19C4.7 16.3 6.6 15 9 15C11.4 15 13.3 16.3 14 19') +
          ci(16.5, 9, 2.2) +
          p('M14.8 15.2C17.3 15.4 18.8 16.6 19.4 19');
    case 'globe':
      return ci(12, 12, 8) + l(4, 12, 20, 12) + p('M12 4C14.2 6.2 15.2 9 15.2 12C15.2 15 14.2 17.8 12 20C9.8 17.8 8.8 15 8.8 12C8.8 9 9.8 6.2 12 4Z');
    case 'trophy':
      return p('M8 4H16V10C16 12.2 14.2 14 12 14C9.8 14 8 12.2 8 10V4Z') +
          p('M8 6H5V7.5C5 9.2 6.3 10.5 8 10.5') +
          p('M16 6H19V7.5C19 9.2 17.7 10.5 16 10.5') +
          l(12, 14, 12, 17.5) +
          p('M8.5 20H15.5');
    case 'bellOff':
      return p('M8 17H16', 2.2, false) +
          p('M6.5 17C7.3 15.8 7.8 14.5 7.8 12.8V10C7.8 7.8 9.4 6.2 11.5 6.2C13.6 6.2 15.2 7.8 15.2 10V12.8C15.2 14.5 15.7 15.8 16.5 17') +
          p('M10.3 20C10.7 20.6 11.2 21 12 21C12.8 21 13.3 20.6 13.7 20', 2.2, false) +
          l(4, 4, 20, 20);
    default:
      return ci(12, 12, 8) + l(12, 8, 12, 12.5) + l(12, 16, 12, 16.1, 2.8);
  }
}

class AppIcon extends StatelessWidget {
  final String name;
  final double size;
  final Color color;
  const AppIcon(this.name, {super.key, this.size = 24, this.color = const Color(0xFF26221A)});

  @override
  Widget build(BuildContext context) {
    final c = _hex(color);
    final o = color.a.toStringAsFixed(3);
    final svg = '<svg width="24" height="24" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg">'
        '${_body(name, c, double.parse(o))}</svg>';
    return SvgPicture.string(svg, width: size, height: size);
  }
}
