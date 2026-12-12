import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/i18n/i18n.dart';
import '../../../core/widgets/app_widgets.dart';
import '../data/cook_api.dart';

/// Working hours for one day. Customers can order only inside this window.
Future<void> showScheduleSheet(BuildContext context, CookSchedule? current) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ScheduleSheet(current: current),
    );

class _ScheduleSheet extends ConsumerStatefulWidget {
  const _ScheduleSheet({this.current});
  final CookSchedule? current;

  @override
  ConsumerState<_ScheduleSheet> createState() => _ScheduleSheetState();
}

class _ScheduleSheetState extends ConsumerState<_ScheduleSheet> {
  late DateTime _day;
  late TimeOfDay _start;
  late TimeOfDay _end;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final c = widget.current;
    final sameDay = c?.start != null && DateUtils.isSameDay(c!.start, now);
    _day = DateUtils.dateOnly(now);
    _start = sameDay
        ? TimeOfDay.fromDateTime(c.start!)
        : const TimeOfDay(hour: 9, minute: 0);
    _end = sameDay && c.end != null
        ? TimeOfDay.fromDateTime(c.end!)
        : const TimeOfDay(hour: 20, minute: 0);
  }

  DateTime _at(TimeOfDay t) =>
      DateTime(_day.year, _day.month, _day.day, t.hour, t.minute);

  Future<void> _save() async {
    final s = _at(_start), e = _at(_end);
    if (!e.isAfter(s)) {
      setState(() => _error = 'l_End_after_start');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(cookApiProvider).setSchedule(s, e);
      ref.invalidate(cookScheduleProvider);
      ref.invalidate(cookStatsProvider);
      if (mounted) Navigator.pop(context);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).languageCode;
    final today = DateUtils.dateOnly(DateTime.now());
    Widget timeTile(
      String label,
      TimeOfDay t,
      ValueChanged<TimeOfDay> set,
    ) => Expanded(
      child: OutlinedButton(
        onPressed: () async {
          final picked = await showTimePicker(
            context: context,
            initialTime: t,
            builder: (c, child) => MediaQuery(
              data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true),
              child: child!,
            ),
          );
          if (picked != null) setState(() => set(picked));
        },
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
            ),
            Text(
              t.format(context),
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
    );
    return SafeArea(
      minimum: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            context.t('l_Working_hours'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 6),
          Text(
            context.t('l_Working_hours_hint'),
            style: const TextStyle(fontSize: 14),
          ),
          const SizedBox(height: 14),
          SegmentedButton<int>(
            segments: [
              ButtonSegment(value: 0, label: Text(context.t('l_Today'))),
              ButtonSegment(value: 1, label: Text(context.t('l_Tomorrow'))),
            ],
            selected: {_day.difference(today).inDays.clamp(0, 1)},
            onSelectionChanged: (v) =>
                setState(() => _day = today.add(Duration(days: v.first))),
          ),
          const SizedBox(height: 6),
          Text(
            DateFormat('d MMMM, EEEE', locale).format(_day),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 72,
            child: Row(
              children: [
                timeTile(context.t('l_From'), _start, (t) => _start = t),
                const SizedBox(width: 10),
                timeTile(context.t('l_To'), _end, (t) => _end = t),
              ],
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            ErrorBanner(_error!),
          ],
          const SizedBox(height: 16),
          PrimaryButton(
            label: context.t('l_Save'),
            loading: _saving,
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}
