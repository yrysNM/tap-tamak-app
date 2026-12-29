import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_widgets.dart';
import '../auth/application/auth_controller.dart';
import '../cook/data/cook_api.dart';
import '../orders/data/orders.dart';

/// Sits above the customer tabs. There are no push notifications and a cook
/// has only [cookAcceptanceTimeout] to accept a paid order, so while an
/// approved cook is in client mode this keeps watching their kitchen.
/// Shows nothing (and asks the server nothing) for everyone else.
class KitchenOrdersBanner extends ConsumerWidget {
  const KitchenOrdersBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final watching = ref.watch(
      authControllerProvider.select((s) => s.isApprovedCook && s.clientMode),
    );
    return watching ? const _Watcher() : const SizedBox.shrink();
  }
}

class _Watcher extends ConsumerStatefulWidget {
  const _Watcher();

  @override
  ConsumerState<_Watcher> createState() => _WatcherState();
}

class _WatcherState extends ConsumerState<_Watcher>
    with WidgetsBindingObserver {
  Timer? _poll;
  Set<String> _seen = const {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  void _start() {
    _poll?.cancel();
    _poll = Timer.periodic(
      const Duration(seconds: 15),
      (_) => ref.invalidate(cookOrdersProvider),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(cookOrdersProvider);
      _start();
    } else if (state == AppLifecycleState.paused) {
      _poll?.cancel();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    super.dispose();
  }

  static Set<String> _waiting(List<Order>? orders) => {
    for (final o in orders ?? const <Order>[])
      if (o.status == OrderStatus.awaitingCookAcceptance) o.id,
  };

  void _open() {
    final router = GoRouter.of(context);
    ref.read(authControllerProvider.notifier).setClientMode(false);
    router.go('/cook/orders');
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(cookOrdersProvider, (_, next) {
      if (!next.hasValue || next.isLoading) return;
      final ids = _waiting(next.value);
      final isNew = ids.difference(_seen).isNotEmpty;
      _seen = ids;
      if (!isNew) return;
      HapticFeedback.heavyImpact();
      SystemSound.play(SystemSoundType.alert);
      // Screens opened over the tabs (menu, basket, checkout) cover the banner,
      // so they get a snack. On the tabs it would only hide the banner.
      if (ModalRoute.of(context)?.isCurrent == false) {
        showAppSnack(context, context.t('l_New_order_arrived'));
      }
    });
    final count = _waiting(ref.watch(cookOrdersProvider).value).length;
    if (count == 0) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
      child: Material(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          leading: const Icon(
            Icons.notifications_active_rounded,
            color: Colors.white,
          ),
          title: Text(
            context.t('l_New_orders_waiting', {'count': count}),
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
          trailing: const Icon(Icons.chevron_right, color: Colors.white),
          onTap: _open,
        ),
      ),
    );
  }
}
