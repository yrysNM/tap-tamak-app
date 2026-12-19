import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/common.dart';
import '../../basket/presentation/basket_button.dart';
import '../../geo/data/geo.dart';
import '../data/cook_models.dart';
import '../data/cooks_repository.dart';
import 'cook_card.dart';
import 'nearby.dart';

/// Customer home: searchable list of cooks, online first, then nearest.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  String _query = '';

  /// All cooks that match the search: online first, then the nearest.
  /// Cooks too far to order from are listed too, with a warning on the card.
  List<CookSummary> _filter(List<CookSummary> cooks, LatLng? me) {
    final q = _query.trim().toLowerCase();
    final list = cooks
        .where(
          (c) =>
              q.isEmpty ||
              c.businessName.toLowerCase().contains(q) ||
              (c.bio ?? '').toLowerCase().contains(q),
        )
        .toList();
    list.sort((a, b) {
      if (a.isAvailable != b.isAvailable) return a.isAvailable ? -1 : 1;
      if (me == null || a.hasCoords != b.hasCoords) {
        return a.hasCoords == b.hasCoords ? 0 : (a.hasCoords ? -1 : 1);
      }
      if (!a.hasCoords) return 0;
      return distanceKm(me, a.point).compareTo(distanceKm(me, b.point));
    });
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final cooks = ref.watch(cooksProvider);
    final location = ref.watch(userLocationProvider);
    final me = location.value;
    return Scaffold(
      appBar: AppBar(
        title: Text(context.t('l_Home')),
        actions: const [BasketButton(), SizedBox(width: 12)],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(userLocationProvider);
          ref.invalidate(cooksProvider);
          await ref.read(cooksProvider.future);
        },
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        boxShadow: AppShadows.card,
                      ),
                      child: TextField(
                        onChanged: (v) => setState(() => _query = v),
                        textInputAction: TextInputAction.search,
                        decoration: InputDecoration(
                          fillColor: AppColors.white,
                          prefixIcon: const Icon(Icons.search_rounded),
                          hintText: context.t('l_Search_cooks_placeholder'),
                          border: _searchBorder(AppColors.white),
                          enabledBorder: _searchBorder(AppColors.white),
                          focusedBorder: _searchBorder(AppColors.primary),
                        ),
                      ),
                    ),
                    if (me != null || !location.isLoading) ...[
                      const SizedBox(height: 12),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: _RadiusChip(
                          // Without a location the chip asks for it, so the
                          // app can tell which cooks are close enough.
                          label: me != null
                              ? context.t('l_Order_radius_hint', {
                                  'km': maxCookDistanceLabel,
                                })
                              : context.t('l_Enable_location'),
                          onTap: me == null ? () => retryLocation(ref) : null,
                        ),
                      ),
                    ],
                    const SizedBox(height: 22),
                    SectionHeader(context.t('l_Popular_cooks')),
                  ],
                ),
              ),
            ),
            ...switch (cooks) {
              AsyncValue(:final value?) => _list(_filter(value, me)),
              AsyncValue(:final error?) => [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: ErrorState(
                    error: error,
                    onRetry: () => ref.invalidate(cooksProvider),
                  ),
                ),
              ],
              _ => [
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: CircularProgressIndicator()),
                ),
              ],
            },
          ],
        ),
      ),
    );
  }

  OutlineInputBorder _searchBorder(Color c) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(AppRadius.pill),
    borderSide: BorderSide(color: c, width: 1.5),
  );

  List<Widget> _list(List<CookSummary> cooks) {
    if (cooks.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: EmptyState(
            icon: Icons.search_off_rounded,
            title: context.t('l_No_cooks_found'),
          ),
        ),
      ];
    }
    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        sliver: SliverGrid.builder(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            mainAxisExtent: 270,
          ),
          itemCount: cooks.length,
          itemBuilder: (_, i) => CookCard(cook: cooks[i]),
        ),
      ),
    ];
  }
}

/// White pill under the search: the order radius, or a button that asks for
/// the location when it is unknown.
class _RadiusChip extends StatelessWidget {
  const _RadiusChip({required this.label, this.onTap});
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(AppRadius.pill),
      boxShadow: AppShadows.card,
    ),
    child: Material(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(AppRadius.pill),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                onTap == null
                    ? Icons.location_on_outlined
                    : Icons.location_off_outlined,
                size: 16,
                color: AppColors.primary,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: onTap == null
                        ? AppColors.body
                        : AppColors.primaryText,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
