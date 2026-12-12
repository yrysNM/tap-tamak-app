import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/common.dart';
import '../data/basket.dart';
import '../data/cook_open_status.dart';
import 'cook_closed_notice.dart';

class BasketScreen extends ConsumerStatefulWidget {
  const BasketScreen({super.key});

  @override
  ConsumerState<BasketScreen> createState() => _BasketScreenState();
}

class _BasketScreenState extends ConsumerState<BasketScreen> {
  final _busy = <String>{};

  @override
  void initState() {
    super.initState();
    // Working hours may have ended since the basket was filled.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.invalidate(basketCookStatusProvider);
    });
  }

  /// Re-checks the cooks right before leaving for checkout.
  Future<void> _goCheckout() async {
    setState(() => _busy.add('checkout'));
    try {
      final statuses = await ref.refresh(basketCookStatusProvider.future);
      if (!mounted) return;
      if (closedCooks(statuses).isEmpty) context.push('/checkout');
    } catch (_) {
      // Status unknown: let the server decide at checkout.
      if (mounted) context.push('/checkout');
    } finally {
      if (mounted) setState(() => _busy.remove('checkout'));
    }
  }

  Future<void> _run(String key, Future<void> Function() action) async {
    setState(() => _busy.add(key));
    try {
      await action();
      ref.invalidate(basketProvider);
      await ref.read(basketProvider.future);
    } on ApiException catch (e) {
      if (mounted) {
        showAppSnack(
          context,
          e.isNetwork ? 'l_Network_error' : e.message,
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  Future<void> _clear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.t('l_Clear_basket_q')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(context.t('l_Cancel')),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(context.t('l_Clear')),
          ),
        ],
      ),
    );
    if (ok == true) {
      await _run('clear', () => ref.read(basketRepositoryProvider).clear());
    }
  }

  @override
  Widget build(BuildContext context) {
    final basket = ref.watch(basketProvider);
    final repo = ref.read(basketRepositoryProvider);
    final b = basket.value;
    final statuses = ref.watch(basketCookStatusProvider).value;
    final closed = closedCooks(statuses);
    return Scaffold(
      appBar: AppBar(
        title: Text(context.t('l_Basket')),
        actions: [
          if (b != null && !b.isEmpty)
            TextButton(
              onPressed: _busy.isEmpty ? _clear : null,
              child: Text(context.t('l_Clear')),
            ),
        ],
      ),
      body: AsyncValueView(
        value: basket,
        onRetry: () => ref.invalidate(basketProvider),
        data: (b) {
          if (b.isEmpty) {
            return EmptyState(
              icon: Icons.shopping_bag_outlined,
              title: context.t('l_Basket_empty'),
              subtitle: context.t('l_Basket_empty_hint'),
              actionLabel: context.t('l_To_cooks'),
              onAction: () => context.go('/home'),
            );
          }
          return RefreshIndicator(
            onRefresh: () => ref.refresh(basketProvider.future),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                if (b.groups.length > 1)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      context.t('l_Basket_multi_cook_hint', {
                        'count': b.groups.length,
                      }),
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppColors.subtle,
                      ),
                    ),
                  ),
                for (final g in b.groups) ...[
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          InkWell(
                            onTap: () => context.push('/cooks/${g.cook.id}'),
                            child: Row(
                              children: [
                                ClipOval(
                                  child: SizedBox(
                                    width: 36,
                                    height: 36,
                                    child: NetImage(
                                      g.cook.profileImageUrl,
                                      icon: Icons.person,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    g.cook.businessName,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium,
                                  ),
                                ),
                                Text(
                                  formatTenge(g.total),
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.primaryText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (statuses?[g.cook.id] case final s?
                              when !s.isOpen) ...[
                            const SizedBox(height: 12),
                            CookClosedNotice(s),
                          ],
                          const Divider(height: 24),
                          for (final l in g.lines)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Row(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(14),
                                    child: SizedBox(
                                      width: 60,
                                      height: 60,
                                      child: NetImage(l.dish.imageUrl),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          l.dish.name,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        Text(
                                          formatTenge(l.dish.price),
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.primaryText,
                                          ),
                                        ),
                                        if (!l.dish.isAvailable)
                                          Text(
                                            context.t('l_Unavailable'),
                                            style: const TextStyle(
                                              fontSize: 13,
                                              color: AppColors.error,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  QuantityStepper(
                                    value: l.quantity,
                                    enabled: !_busy.contains(l.id),
                                    onChanged: (q) => _run(
                                      l.id,
                                      () => repo.setQuantity(l.id, q),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
              ],
            ),
          );
        },
      ),
      bottomNavigationBar: (b == null || b.isEmpty)
          ? null
          : SafeArea(
              minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (b.hasUnavailable)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: ErrorBanner(context.t('l_Basket_has_unavailable')),
                    ),
                  PrimaryButton(
                    label: context.t('l_Proceed_to_checkout', {
                      'amount': formatTenge(b.total),
                    }),
                    loading: _busy.contains('checkout'),
                    onPressed:
                        b.hasUnavailable ||
                            closed.isNotEmpty ||
                            _busy.isNotEmpty
                        ? null
                        : _goCheckout,
                  ),
                ],
              ),
            ),
    );
  }
}
