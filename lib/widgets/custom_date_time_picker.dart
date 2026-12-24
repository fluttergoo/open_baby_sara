import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:open_baby_sara/core/utils/activity_summary.dart';
import 'package:open_baby_sara/widgets/app_ui.dart';

/// Shows a date and time; tap to change it on a wheel in the app language.
class CustomDateTimePicker extends StatefulWidget {
  final String initialText;
  final Function(DateTime) onDateTimeSelected;
  final DateTime? initialDateTime;
  final bool enabled;
  final DateTime? maxDate;
  final DateTime? minDate;

  const CustomDateTimePicker({
    super.key,
    required this.initialText,
    required this.onDateTimeSelected,
    this.initialDateTime,
    this.enabled = true,
    this.maxDate,
    this.minDate,
  });

  @override
  State<CustomDateTimePicker> createState() => _CustomDateTimePickerState();
}

class _CustomDateTimePickerState extends State<CustomDateTimePicker> {
  late DateTime? _selected = widget.initialDateTime;

  @override
  void didUpdateWidget(CustomDateTimePicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialDateTime != oldWidget.initialDateTime) {
      _selected = widget.initialDateTime;
    }
  }

  Future<void> _pick() async {
    // Keep the wheel inside its limits, or it refuses to open.
    var initial = _selected ?? DateTime.now();
    final min = widget.minDate;
    final max = widget.maxDate;
    if (min != null && initial.isBefore(min)) initial = min;
    if (max != null && initial.isAfter(max)) initial = max;

    final picked = await showModalBottomSheet<DateTime>(
      context: context,
      backgroundColor: Colors.white,
      builder:
          (_) => _DateTimeWheel(initial: initial, minDate: min, maxDate: max),
    );
    if (picked == null || !mounted) return;
    setState(() => _selected = picked);
    widget.onDateTimeSelected(picked);
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selected;
    return TextButton(
      onPressed: widget.enabled ? _pick : null,
      child: Text(
        selected == null
            ? context.tr('add')
            : '${_shortDay(context, selected)} ${formatClock(context, selected)}',
        style: Theme.of(context).textTheme.titleSmall!.copyWith(
          color: widget.enabled ? Theme.of(context).primaryColor : Colors.grey,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  static String _shortDay(BuildContext context, DateTime date) {
    final now = DateTime.now();
    if (DateUtils.isSameDay(date, now)) return context.tr('today');
    final locale = context.locale.toLanguageTag();
    return (date.year == now.year
            ? DateFormat.MMMd(locale)
            : DateFormat.yMMMd(locale))
        .format(date);
  }
}

class _DateTimeWheel extends StatefulWidget {
  final DateTime initial;
  final DateTime? minDate;
  final DateTime? maxDate;

  const _DateTimeWheel({required this.initial, this.minDate, this.maxDate});

  @override
  State<_DateTimeWheel> createState() => _DateTimeWheelState();
}

class _DateTimeWheelState extends State<_DateTimeWheel> {
  late DateTime _value = widget.initial;

  @override
  Widget build(BuildContext context) {
    final locale = context.locale.toLanguageTag();
    return SafeArea(
      minimum: EdgeInsets.fromLTRB(16.w, 8.h, 16.w, 12.h),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(
                  context.tr('cancel'),
                  style: AppText.itemTitle(context),
                ),
              ),
              Expanded(
                child: Text(
                  DateFormat.yMMMd(locale).format(_value),
                  textAlign: TextAlign.center,
                  style: AppText.body(context),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, _value),
                child: Text(
                  context.tr('save'),
                  style: AppText.itemTitle(
                    context,
                  ).copyWith(color: Theme.of(context).primaryColor),
                ),
              ),
            ],
          ),
          SizedBox(
            height: 200.h,
            child: CupertinoDatePicker(
              initialDateTime: widget.initial,
              minimumDate: widget.minDate,
              maximumDate: widget.maxDate,
              use24hFormat: MediaQuery.alwaysUse24HourFormatOf(context),
              onDateTimeChanged: (value) => setState(() => _value = value),
            ),
          ),
        ],
      ),
    );
  }
}
