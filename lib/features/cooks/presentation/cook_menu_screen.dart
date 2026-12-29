import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/common.dart';
import '../../basket/data/basket.dart';
import '../../basket/presentation/basket_button.dart';
import '../../moderation/presentation/moderation_sheets.dart';
import '../../moderation/data/moderation_repository.dart';
import '../data/cook_models.dart';
import '../data/cooks_repository.dart';
import '../../geo/data/geo.dart';
import 'nearby.dart';

/// Today's menu of one cook. Quantity steppers write straight to the server
/// basket, so what you see here always matches the basket.
class CookMenuScreen extends ConsumerStatefulWidget {
  const CookMenuScreen({super.key, required this.cookId});
  final String cookId;

  @override
  ConsumerState<CookMenuScreen> createState() => _CookMenuScreenState();
}

class _CookMenuScreenState extends ConsumerState<CookMenuScreen> {
  final _busy = <String>{};

  Future<void> _setQuantity(Dish dish, int qty, {bool blocked = false}) async {
    if (_busy.contains(dish.id)) return;
    // A cook too far away, or the client's own kitchen, takes no orders from
    // them: dishes can only be taken out of the basket, not added.
    if (blocked &&
        qty > (ref.read(basketProvider).value?.quantityOf(dish.id) ?? 0)) {
      return;
    }
    setState(() => _busy.add(dish.id));
    final repo = ref.read(basketRepositoryProvider);
    try {
      final basket = await ref.read(basketProvider.future);
      final line = basket.lines.where((l) => l.dish.id == dish.id).firstOrNull;
      if (line == null) {
        if (qty > 0) await repo.add({dish.id: qty});
      } else {
        await repo.setQuantity(line.id, qty);
      }
      ref.invalidate(basketProvider);
      await ref.read(basketProvider.future);
    } on ApiException catch (e) {
      if (mounted) showAppSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy.remove(dish.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final menu = ref.watch(cookMenuProvider(widget.cookId));
    final me = ref.watch(userLocationProvider).value;
    final basket = ref.watch(basketProvider).value ?? Basket.empty;
    final cookGroup = basket.groups
        .where((g) => g.cook.id == widget.cookId)
        .firstOrNull;

    return Scaffold(
      appBar: AppBar(
        title: Text(menu.value?.cook.businessName ?? ''),
        actions: [
          const BasketButton(),
          if (menu.hasValue && !menu.requireValue.cook.isOwn)
            PopupMenuButton<String>(
              onSelected: (v) {
                final cook = menu.requireValue.cook;
                if (v == 'report') {
                  showReportSheet(
                    context,
                    ref,
                    target: ReportTarget.cook,
                    targetId: cook.id,
                  );
                } else if (v == 'block') {
                  confirmBlockCook(context, ref, cook.id).then((blocked) {
                    if (blocked && context.mounted) context.pop();
                  });
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'report',
                  child: Text(context.t('l_Report_content_title')),
                ),
                PopupMenuItem(
                  value: 'block',
                  child: Text(
                    context.t('l_Block_cook'),
                    style: const TextStyle(color: AppColors.error),
                  ),
                ),
              ],
            ),
        ],
      ),
      body: AsyncValueView(
        value: menu,
        onRetry: () => ref.invalidate(cookMenuProvider(widget.cookId)),
        data: (m) {
          final own = m.cook.isOwn;
          final tooFar = !own && cookTooFar(m.cook, me);
          final blockedKey = own
              ? 'l_Own_kitchen_short'
              : (tooFar ? 'l_Too_far_short' : null);
          return RefreshIndicator(
            onRefresh: () =>
                ref.refresh(cookMenuProvider(widget.cookId).future),
            child: ListView(
              padding: const EdgeInsets.only(bottom: 120),
              children: [
                _CookHeader(cook: m.cook),
                if (own)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: _Notice(
                      icon: Icons.soup_kitchen_rounded,
                      text: context.t('l_Own_kitchen_notice'),
                    ),
                  ),
                if (tooFar)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: _Notice(
                      icon: Icons.warning_amber_rounded,
                      warning: true,
                      text: context.t('l_Cook_far_notice', {
                        'distance': distanceKm(
                          me!,
                          m.cook.point,
                        ).toStringAsFixed(1).replaceAll('.', ','),
                        'km': maxCookDistanceLabel,
                      }),
                    ),
                  ),
                if (!m.cook.isAvailable)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: _Notice(
                      icon: Icons.schedule_rounded,
                      text: context.t('l_Cook_offline_notice'),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                  child: SectionHeader(context.t('l_Today')),
                ),
                if (m.dishes.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 24),
                    child: EmptyState(
                      icon: Icons.no_food_outlined,
                      title: context.t('l_No_dishes_today'),
                      subtitle: context.t('l_Try_menu_later'),
                    ),
                  )
                else
                  for (final d in m.dishes)
                    _DishTile(
                      dish: d,
                      quantity: basket.quantityOf(d.id),
                      busy: _busy.contains(d.id),
                      blockedKey: blockedKey,
                      onChanged: (q) =>
                          _setQuantity(d, q, blocked: blockedKey != null),
                      onTap: () => _showDish(context, d),
                    ),
              ],
            ),
          );
        },
      ),
      bottomNavigationBar: cookGroup == null
          ? null
          : SafeArea(
              minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: PrimaryButton(
                icon: Icons.shopping_bag_rounded,
                label:
                    '${context.t('l_Basket')} · ${cookGroup.lines.fold<int>(0, (s, l) => s + l.quantity)} · ${formatTenge(cookGroup.total)}',
                onPressed: () => context.push('/basket'),
              ),
            ),
    );
  }

  void _showDish(BuildContext context, Dish d) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: AspectRatio(
                  aspectRatio: 4 / 3,
                  child: NetImage(d.imageUrl),
                ),
              ),
              const SizedBox(height: 14),
              Text(d.name, style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: 6),
              Text(
                formatTenge(d.price),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primaryText,
                ),
              ),
              const SizedBox(height: 10),
              _DishMeta(dish: d),
              if (d.description != null) ...[
                const SizedBox(height: 12),
                Text(
                  d.description!,
                  style: const TextStyle(fontSize: 15, height: 1.4),
                ),
              ],
              const SizedBox(height: 16),
              TextButton.icon(
                icon: const Icon(Icons.flag_outlined),
                label: Text(context.t('l_Report_dish')),
                style: TextButton.styleFrom(foregroundColor: AppColors.subtle),
                onPressed: () {
                  Navigator.pop(ctx);
                  showReportSheet(
                    context,
                    ref,
                    target: ReportTarget.dish,
                    targetId: d.id,
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CookHeader extends StatelessWidget {
  const _CookHeader({required this.cook});
  final CookSummary cook;

  @override
  Widget build(BuildContext context) {
    final photos = cook.kitchenPhotoUrls;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Figma "Карточка повара": hero photo with the name on it.
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.card),
            child: SizedBox(
              height: 200,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  NetImage(cook.coverUrl, icon: Icons.person_rounded),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x00000000), Color(0x99000000)],
                        stops: [0.35, 1],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: 14,
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(2),
                          decoration: const BoxDecoration(
                            color: AppColors.white,
                            shape: BoxShape.circle,
                          ),
                          child: ClipOval(
                            child: SizedBox(
                              width: 48,
                              height: 48,
                              child: NetImage(
                                cook.profileImageUrl,
                                icon: Icons.person,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                cook.businessName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.white,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                context.t(
                                  cook.isAvailable ? 'l_Online' : 'l_Offline',
                                ),
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: cook.isAvailable
                                      ? const Color(0xFFC8E59A)
                                      : const Color(0xFFE0DAD2),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (photos.length > 1)
          SizedBox(
            height: 84,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              itemCount: photos.length - 1,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) => ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(width: 96, child: NetImage(photos[i + 1])),
              ),
            ),
          ),
        if (cook.bio != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: SurfaceCard(
              child: Text(
                cook.bio!,
                style: const TextStyle(
                  fontSize: 14.5,
                  height: 1.45,
                  color: AppColors.body,
                ),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: const _HowToOrder(),
        ),
      ],
    );
  }
}

/// Three short numbered steps: pick dishes, place and pay, wait for the cook.
class _HowToOrder extends StatelessWidget {
  const _HowToOrder();

  @override
  Widget build(BuildContext context) {
    const steps = [
      'l_How_order_step1',
      'l_How_order_step2',
      'l_How_order_step3',
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(AppRadius.card),
        boxShadow: AppShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.info_outline_rounded,
                size: 20,
                color: AppColors.primary,
              ),
              const SizedBox(width: 8),
              Text(
                context.t('l_How_order_title'),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.heading,
                ),
              ),
            ],
          ),
          for (var i = 0; i < steps.length; i++)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      color: AppColors.primary,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '${i + 1}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      context.t(steps[i]),
                      style: const TextStyle(
                        fontSize: 14,
                        height: 1.35,
                        color: AppColors.body,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.text, this.warning = false});
  final IconData icon;
  final String text;

  /// Amber, like the basket's "cook can't take the order" notice.
  final bool warning;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: warning
          ? AppColors.warning.withValues(alpha: 0.10)
          : AppColors.primaryLight.withValues(alpha: 0.6),
      borderRadius: BorderRadius.circular(18),
      border: warning
          ? Border.all(color: AppColors.warning.withValues(alpha: 0.35))
          : null,
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          icon,
          size: 20,
          color: warning ? AppColors.warning : AppColors.primary,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text, style: const TextStyle(fontSize: 14, height: 1.35)),
        ),
      ],
    ),
  );
}

class _DishMeta extends StatelessWidget {
  const _DishMeta({required this.dish});
  final Dish dish;

  @override
  Widget build(BuildContext context) {
    final parts = <String>[
      if (dish.cookingTime != null)
        context.t('l_Cooking_time_single', {'min': dish.cookingTime}),
      if (dish.portionCount != null)
        context.t('l_Portions_count', {'count': dish.portionCount}),
      if (dish.calories != null) '${dish.calories} kcal',
    ];
    if (parts.isEmpty) return const SizedBox.shrink();
    return Text(
      parts.join(' · '),
      style: const TextStyle(fontSize: 13, color: AppColors.subtle),
    );
  }
}

class _DishTile extends StatelessWidget {
  const _DishTile({
    required this.dish,
    required this.quantity,
    required this.busy,
    required this.onChanged,
    required this.onTap,
    this.blockedKey,
  });

  final Dish dish;
  final int quantity;
  final bool busy;

  /// Why nothing more can be added (cook too far, own kitchen); null if it can.
  final String? blockedKey;
  final ValueChanged<int> onChanged;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final available = dish.isAvailable;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Material(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(AppRadius.card),
        shadowColor: const Color(0x223A2410),
        elevation: 3,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Opacity(
              opacity: available ? 1 : 0.5,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: SizedBox(
                      width: 92,
                      height: 92,
                      child: NetImage(dish.imageUrl),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          dish.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        _DishMeta(dish: dish),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                formatTenge(dish.price),
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.primaryText,
                                ),
                              ),
                            ),
                            if (!available ||
                                (blockedKey != null && quantity == 0))
                              Text(
                                context.t(
                                  available ? blockedKey! : 'l_Unavailable',
                                ),
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: AppColors.subtle,
                                ),
                              )
                            else if (quantity == 0)
                              SizedBox(
                                height: 44,
                                child: FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                    minimumSize: const Size(0, 44),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                    ),
                                  ),
                                  onPressed: busy ? null : () => onChanged(1),
                                  icon: busy
                                      ? const SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                      : const Icon(Icons.add_rounded, size: 18),
                                  label: Text(context.t('l_To_cart')),
                                ),
                              )
                            else
                              QuantityStepper(
                                value: quantity,
                                enabled: !busy,
                                onChanged: onChanged,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
