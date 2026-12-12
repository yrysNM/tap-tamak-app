import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../geo/data/delivery_zone.dart';
import '../data/cook_open_status.dart';

/// One or two sentences on why the cook cannot take the order now.
/// Hours are mentioned only when they really tell the client something:
/// a window that starts later, or today's window that has just ended.
String cookClosedMessage(BuildContext context, CookOpenStatus s) {
  final now = DateTime.now();
  final locale = Localizations.localeOf(context).languageCode;
  String hm(DateTime d) => DateFormat.Hm().format(d);
  final start = s.start, end = s.end;
  if (start != null && end != null && start.isAfter(now)) {
    final day = DateUtils.isSameDay(start, now)
        ? ''
        : '${DateFormat('d MMMM', locale).format(start)}, ';
    return context.t('l_Cook_opens_later', {
      'name': s.name,
      'hours': '$day${hm(start)}–${hm(end)}',
    });
  }
  if (end != null && !end.isAfter(now) && DateUtils.isSameDay(end, now)) {
    return context.t('l_Cook_closed_for_today', {
      'name': s.name,
      'time': hm(end),
    });
  }
  return context.t('l_Cook_not_accepting', {'name': s.name});
}

/// Why the cook cannot deliver to the chosen address.
String cookTooFarMessage(BuildContext context, CookOpenStatus s) => context.t(
  'l_Cook_too_far',
  {'name': s.name, 'km': maxCookDistanceKm.toStringAsFixed(0)},
);

/// Calm amber notice shown when a cook in the basket cannot take the order:
/// closed now, or (with [tooFar]) too far from the delivery address.
class CookClosedNotice extends StatelessWidget {
  const CookClosedNotice(this.status, {super.key, this.tooFar = false});
  final CookOpenStatus status;
  final bool tooFar;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(
      color: AppColors.warning.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: AppColors.warning.withValues(alpha: 0.35)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.schedule_rounded, color: AppColors.warning, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            tooFar
                ? cookTooFarMessage(context, status)
                : cookClosedMessage(context, status),
            style: const TextStyle(fontSize: 14, color: AppColors.heading),
          ),
        ),
      ],
    ),
  );
}
