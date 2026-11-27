// components/DurationPicker.tsx: three looping wheels (hours 0–9, min, sec).
import 'package:flutter/material.dart';

import '../utils/format.dart';
import 'common.dart';

const _itemHeight = 44.0;
const _visibleItems = 5;

class _WheelColumn extends StatefulWidget {
  final int count;
  final int value;
  final bool pad;
  final ValueChanged<int> onChanged;
  final Rs rs;
  const _WheelColumn({required this.count, required this.value, required this.onChanged, required this.rs, this.pad = false});

  @override
  State<_WheelColumn> createState() => _WheelColumnState();
}

class _WheelColumnState extends State<_WheelColumn> {
  late final FixedExtentScrollController _ctl;
  late int _live;

  @override
  void initState() {
    super.initState();
    _live = widget.value;
    _ctl = FixedExtentScrollController(initialItem: widget.value);
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final h = widget.rs(_itemHeight);
    return SizedBox(
      height: h * _visibleItems,
      child: Stack(
        children: [
          Positioned(
            top: h * (_visibleItems ~/ 2),
            left: 0,
            right: 0,
            height: h,
            child: Container(
              decoration: BoxDecoration(color: colors.primarySoft, borderRadius: BorderRadius.circular(widget.rs(12))),
            ),
          ),
          ListWheelScrollView.useDelegate(
            controller: _ctl,
            itemExtent: h,
            physics: const FixedExtentScrollPhysics(),
            diameterRatio: 100, // flat, like the RN FlatList
            overAndUnderCenterOpacity: 1,
            onSelectedItemChanged: (i) {
              final v = i % widget.count;
              setState(() => _live = v);
              widget.onChanged(v);
            },
            childDelegate: ListWheelChildLoopingListDelegate(
              children: List.generate(widget.count, (v) {
                final active = v == _live;
                return Center(
                  child: Text(
                    widget.pad ? two(v) : '$v',
                    style: active
                        ? TextStyle(fontSize: widget.rs(20), color: colors.primary, fontWeight: FontWeight.w800)
                        : TextStyle(fontSize: widget.rs(16), color: colors.textFaint, fontWeight: FontWeight.w600),
                  ),
                );
              }),
            ),
          ),
        ],
      ),
    );
  }
}

class TimeWheelPicker extends StatelessWidget {
  final int hours;
  final int minutes;
  final int seconds;
  final void Function(int h, int m, int s) onChanged;
  final Rs rs;
  const TimeWheelPicker({
    super.key,
    required this.hours,
    required this.minutes,
    required this.seconds,
    required this.onChanged,
    required this.rs,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    Widget unit(String t) => Padding(
          padding: EdgeInsets.only(top: rs(6)),
          child: Text(t,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: rs(11), color: colors.textFaint, fontWeight: FontWeight.w700)),
        );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(children: [
            _WheelColumn(count: 10, value: hours, rs: rs, onChanged: (h) => onChanged(h, minutes, seconds)),
            unit('시간'),
          ]),
        ),
        Expanded(
          child: Column(children: [
            _WheelColumn(count: 60, value: minutes, rs: rs, pad: true, onChanged: (m) => onChanged(hours, m, seconds)),
            unit('분'),
          ]),
        ),
        Expanded(
          child: Column(children: [
            _WheelColumn(count: 60, value: seconds, rs: rs, pad: true, onChanged: (s) => onChanged(hours, minutes, s)),
            unit('초'),
          ]),
        ),
      ],
    );
  }
}
