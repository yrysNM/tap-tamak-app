import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/common.dart';
import '../../auth/application/auth_controller.dart';
import '../data/cook_api.dart';
import 'schedule_sheet.dart';

class CookDashboardScreen extends ConsumerWidget {
  const CookDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(authControllerProvider).user?.firstName ?? '';
    final stats = ref.watch(cookStatsProvider);
    final schedule = ref.watch(cookScheduleProvider).value;
    final menu = ref.watch(cookTodayMenuProvider);

    Future<void> refresh() async {
      ref.invalidate(cookScheduleProvider);
      ref.invalidate(cookTodayMenuProvider);
      final _ = await ref.refresh(cookStatsProvider.future);
    }

    return Scaffold(
      appBar: AppBar(title: Text(context.t('l_Cook_welcome', {'name': name}))),
      body: AsyncValueView(
        value: stats,
        onRetry: () => ref.invalidate(cookStatsProvider),
        data: (s) => RefreshIndicator(
          onRefresh: refresh,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              _KitchenStatus(active: s.isActiveNow, schedule: schedule),
              const SizedBox(height: 12),
              if (s.int_('pendingOrders') > 0)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Material(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(16),
                    child: ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      leading: const Icon(
                        Icons.notifications_active_rounded,
                        color: Colors.white,
                      ),
                      title: Text(
                        context.t('l_New_orders_waiting', {
                          'count': s.int_('pendingOrders'),
                        }),
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      trailing: const Icon(
                        Icons.chevron_right,
                        color: Colors.white,
                      ),
                      onTap: () => context.go('/cook/orders'),
                    ),
                  ),
                ),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.6,
                children: [
                  _Tile(
                    context.t('l_Stats_orders_today'),
                    '${s.int_('ordersToday')}',
                    Icons.receipt_long_rounded,
                  ),
                  _Tile(
                    context.t('l_Stats_net_payout_today'),
                    formatTenge(s.num_('netPayoutToday')),
                    Icons.payments_rounded,
                  ),
                  _Tile(
                    context.t('l_Stats_pending_orders'),
                    '${s.int_('pendingOrders')}',
                    Icons.soup_kitchen_rounded,
                  ),
                  _Tile(
                    context.t('l_Stats_net_payout_total'),
                    formatTenge(s.num_('netPayoutTotal')),
                    Icons.account_balance_wallet_rounded,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      context.t('l_Today_menu'),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(switch (menu.value) {
                      null when menu.isLoading => '…',
                      null => context.t('l_No_menu_today'),
                      final m => context.t('l_Dishes_in_menu', {
                        'count': m.dishes.length,
                      }),
                    }, style: const TextStyle(fontSize: 15)),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () => context.go('/cook/menu'),
                      child: Text(
                        context.t(
                          menu.value == null ? 'l_Create_menu' : 'l_Edit_menu',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              SurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      context.t('l_Totals'),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    _Line(
                      context.t('l_Stats_revenue_total'),
                      formatTenge(s.num_('revenueTotal')),
                    ),
                    _Line(
                      s.withCommissionPercent(context.t('l_Stats_commission_total')),
                      formatTenge(s.num_('commissionTotal')),
                    ),
                    _Line(
                      context.t('l_Stats_catalog_dishes'),
                      '${s.int_('countDishes')}',
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KitchenStatus extends StatelessWidget {
  const _KitchenStatus({required this.active, this.schedule});
  final bool active;
  final CookSchedule? schedule;

  @override
  Widget build(BuildContext context) {
    final color = active ? AppColors.success : AppColors.subtle;
    String? hours;
    if (schedule?.start != null && schedule?.end != null) {
      String hm(DateTime d) =>
          '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
      hours = '${hm(schedule!.start!)}–${hm(schedule!.end!)}';
    }
    return SurfaceCard(
      child: Row(
        children: [
          Icon(Icons.circle, size: 14, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.t(
                    active
                        ? 'l_Schedule_active_now'
                        : 'l_Schedule_inactive_now',
                  ),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
                if (hours != null)
                  Text(
                    hours,
                    style: const TextStyle(
                      fontSize: 14,
                      color: AppColors.subtle,
                    ),
                  ),
              ],
            ),
          ),
          TextButton(
            onPressed: () => showScheduleSheet(context, schedule),
            child: Text(context.t('l_Working_hours')),
          ),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile(this.label, this.value, this.icon);
  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) => SurfaceCard(
    padding: const EdgeInsets.all(12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            Icon(icon, size: 18, color: AppColors.primary),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: AppColors.subtle),
              ),
            ),
          ],
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
        ),
      ],
    ),
  );
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Expanded(child: Text(label, style: const TextStyle(fontSize: 14))),
        Text(
          value,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );
}
