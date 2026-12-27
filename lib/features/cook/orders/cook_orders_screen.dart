import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/common.dart';
import '../../orders/data/orders.dart';
import '../../orders/presentation/orders_screen.dart' show showReasonSheet;
import '../data/cook_api.dart';

/// Cook orders: New (accept within 10 min) / In progress / Done.
/// The cook accepts or rejects, then marks the food ready; on the way /
/// delivered are set by operators in the CRM. CONFIRMED (customer received it) is history.
class CookOrdersScreen extends ConsumerStatefulWidget {
  const CookOrdersScreen({super.key});

  @override
  ConsumerState<CookOrdersScreen> createState() => _CookOrdersScreenState();
}

class _CookOrdersScreenState extends ConsumerState<CookOrdersScreen>
    with WidgetsBindingObserver {
  Timer? _poll;
  Timer? _tick;
  final _autoRejected = <String>{};
  Set<String>? _seenNew;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  void _start() {
    _poll?.cancel();
    _tick?.cancel();
    _poll = Timer.periodic(
      const Duration(seconds: 15),
      (_) => ref.invalidate(cookOrdersProvider),
    );
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(cookOrdersProvider);
      _start();
    } else if (state == AppLifecycleState.paused) {
      _poll?.cancel();
      _tick?.cancel();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _tick?.cancel();
    super.dispose();
  }

  void _onTick() {
    final orders = ref.read(cookOrdersProvider).value;
    final waiting =
        orders?.where((o) => o.status == OrderStatus.awaitingCookAcceptance) ??
        const [];
    if (waiting.isEmpty) return;
    setState(() {});
    for (final o in waiting) {
      final d = o.acceptanceDeadline;
      if (d != null && DateTime.now().isAfter(d) && _autoRejected.add(o.id)) {
        ref
            .read(cookApiProvider)
            .rejectOrder(o.id, context.t('l_Cook_accept_timeout_reason'))
            .then((_) => ref.invalidate(cookOrdersProvider))
            .catchError((_) => _autoRejected.remove(o.id));
      }
    }
  }

  /// Alerts the cook when a new order arrives while the app is open.
  void _alertOnNewOrders(List<Order> orders) {
    final ids = {
      for (final o in orders)
        if (o.status == OrderStatus.awaitingCookAcceptance) o.id,
    };
    final seen = _seenNew;
    _seenNew = ids;
    if (seen == null || ids.difference(seen).isEmpty) return;
    HapticFeedback.heavyImpact();
    SystemSound.play(SystemSoundType.alert);
    showAppSnack(context, context.t('l_New_order_arrived'));
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(cookOrdersProvider, (_, next) {
      final list = next.value;
      if (list != null) _alertOnNewOrders(list);
    });
    final orders = ref.watch(cookOrdersProvider);
    final newCount =
        orders.value
            ?.where((o) => o.status == OrderStatus.awaitingCookAcceptance)
            .length ??
        0;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(context.t('l_Orders')),
          bottom: PillTabBar(
            tabs: [
              Tab(
                child: Badge(
                  isLabelVisible: newCount > 0,
                  label: Text('$newCount'),
                  offset: const Offset(14, -6),
                  child: Text(context.t('l_New_orders')),
                ),
              ),
              Tab(text: context.t('l_In_progress')),
              Tab(text: context.t('l_History')),
            ],
          ),
        ),
        body: AsyncValueView(
          value: orders,
          onRetry: () => ref.invalidate(cookOrdersProvider),
          data: (list) => TabBarView(
            children: [
              _List(
                orders: list
                    .where(
                      (o) => o.status == OrderStatus.awaitingCookAcceptance,
                    )
                    .toList(),
                emptyKey: 'l_No_new_orders',
              ),
              _List(
                orders: list
                    .where(
                      (o) =>
                          o.status.isActive &&
                          o.status != OrderStatus.awaitingCookAcceptance,
                    )
                    .toList(),
                emptyKey: 'l_No_orders_in_progress',
              ),
              _List(
                orders: list.where((o) => o.status.isFinal).toList(),
                emptyKey: 'l_Orders_empty_title',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _List extends ConsumerWidget {
  const _List({required this.orders, required this.emptyKey});
  final List<Order> orders;
  final String emptyKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) => RefreshIndicator(
    onRefresh: () => ref.refresh(cookOrdersProvider.future),
    child: orders.isEmpty
        ? ListView(
            children: [
              const SizedBox(height: 80),
              EmptyState(
                icon: Icons.receipt_long_outlined,
                title: context.t(emptyKey),
              ),
            ],
          )
        : ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            itemCount: orders.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (_, i) => CookOrderCard(order: orders[i]),
          ),
  );
}

class CookOrderCard extends ConsumerStatefulWidget {
  const CookOrderCard({super.key, required this.order});
  final Order order;

  @override
  ConsumerState<CookOrderCard> createState() => _CookOrderCardState();
}

class _CookOrderCardState extends ConsumerState<CookOrderCard> {
  bool _busy = false;
  Order get o => widget.order;

  Future<void> _act(Future<void> Function() fn, String ok) async {
    setState(() => _busy = true);
    try {
      await fn();
      ref.invalidate(cookOrdersProvider);
      ref.invalidate(cookStatsProvider);
      if (mounted) showAppSnack(context, ok);
    } on ApiException catch (e) {
      if (mounted) {
        showAppSnack(
          context,
          e.isNetwork ? 'l_Network_error' : e.message,
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _accept() async {
    final minutes = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (_) => const _PrepTimeSheet(),
    );
    if (minutes != null) {
      await _act(
        () => ref.read(cookApiProvider).acceptOrder(o.id, minutes),
        'l_Order_accepted',
      );
    }
  }

  Future<void> _reject() async {
    final reason = await showReasonSheet(
      context,
      title: context.t('l_Reject_order'),
      hint: context.t('l_Reject_order_hint'),
      placeholder: context.t('l_Reject_reason_example'),
      submitLabel: context.t('l_Reject'),
    );
    if (reason != null) {
      await _act(
        () => ref.read(cookApiProvider).rejectOrder(o.id, reason),
        'l_Order_rejected',
      );
    }
  }

  Future<void> _markReady() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.t('l_Mark_ready_q')),
        content: Text(context.t('l_Mark_ready_hint')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(context.t('l_Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(context.t('l_Mark_ready')),
          ),
        ],
      ),
    );
    if (ok == true) {
      await _act(
        () => ref.read(cookApiProvider).markReady(o.id),
        'l_Order_marked_ready',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).languageCode;
    final awaiting = o.status == OrderStatus.awaitingCookAcceptance;
    final left = o.acceptanceDeadline?.difference(DateTime.now());
    return Card(
      shape: awaiting
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.card),
              side: const BorderSide(color: AppColors.primary, width: 1.5),
            )
          : null,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '№ ${o.orderNumber}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (awaiting && left != null)
                  StatusPill(
                    '⏱ ${formatCountdown(left)}',
                    color: left.inMinutes < 2
                        ? AppColors.error
                        : AppColors.primary,
                  )
                else
                  StatusPill(
                    context.t(o.status.labelKey),
                    color: o.status.color,
                  ),
              ],
            ),
            Text(
              formatOrderDate(o.createdAt, locale),
              style: const TextStyle(fontSize: 13, color: AppColors.subtle),
            ),
            const Divider(height: 20),
            for (final i in o.items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '×${i.quantity}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AppColors.primaryText,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(i.name, style: const TextStyle(fontSize: 15)),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            if (o.deliveryAddress.isNotEmpty)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.place_outlined,
                    size: 18,
                    color: AppColors.subtle,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      o.deliveryAddress,
                      style: const TextStyle(fontSize: 14),
                    ),
                  ),
                ],
              ),
            const Divider(height: 16),
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.t('l_Your_payout'),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                Text(
                  formatTenge(o.cookPayout ?? o.itemsTotal),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            if (o.rejectionReason != null && o.status.isFinal)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '${context.t('l_Reason')}: ${o.rejectionReason}',
                  style: const TextStyle(fontSize: 13, color: AppColors.subtle),
                ),
              ),
            if (awaiting) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _busy ? null : _reject,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.error,
                        minimumSize: const Size.fromHeight(54),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        side: BorderSide(
                          color: AppColors.error.withValues(alpha: 0.45),
                          width: 1.2,
                        ),
                        textStyle: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(context.t('l_Reject'), maxLines: 1),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: PrimaryButton(
                      label: context.t('l_Accept'),
                      loading: _busy,
                      onPressed: _accept,
                    ),
                  ),
                ],
              ),
            ],
            if (o.status == OrderStatus.cooking) ...[
              const SizedBox(height: 12),
              PrimaryButton(
                label: context.t('l_Mark_ready'),
                icon: Icons.check_rounded,
                loading: _busy,
                onPressed: _markReady,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PrepTimeSheet extends StatefulWidget {
  const _PrepTimeSheet();

  @override
  State<_PrepTimeSheet> createState() => _PrepTimeSheetState();
}

class _PrepTimeSheetState extends State<_PrepTimeSheet> {
  int _minutes = 45;
  static const _options = [15, 30, 45, 60, 90, 120];

  @override
  Widget build(BuildContext context) => SafeArea(
    minimum: const EdgeInsets.fromLTRB(20, 0, 20, 20),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          context.t('l_Cooking_time_modal'),
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 6),
        Text(
          context.t('l_Prep_time_hint'),
          style: const TextStyle(fontSize: 14, color: AppColors.subtle),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final m in _options)
              ChoiceChip(
                label: Text(
                  '$m ${context.t('l_Minutes_short')}',
                  style: const TextStyle(fontSize: 15),
                ),
                selected: _minutes == m,
                onSelected: (_) => setState(() => _minutes = m),
              ),
          ],
        ),
        const SizedBox(height: 18),
        PrimaryButton(
          label:
              '${context.t('l_Accept')} · $_minutes ${context.t('l_Minutes_short')}',
          onPressed: () => Navigator.pop(context, _minutes),
        ),
      ],
    ),
  );
}
