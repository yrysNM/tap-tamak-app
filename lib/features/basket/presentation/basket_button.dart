import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../data/basket.dart';

/// App-bar basket icon with item count badge.
class BasketButton extends ConsumerWidget {
  const BasketButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(basketCountProvider);
    return IconButton(
      tooltip: context.t('l_Basket'),
      onPressed: () => context.push('/basket'),
      style: IconButton.styleFrom(
        backgroundColor: AppColors.white,
        foregroundColor: AppColors.section,
        fixedSize: const Size(44, 44),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        elevation: 2,
        shadowColor: const Color(0x333A2410),
      ),
      icon: Badge(
        backgroundColor: AppColors.primary,
        isLabelVisible: count > 0,
        label: Text('$count'),
        child: const Icon(Icons.shopping_bag_outlined),
      ),
    );
  }
}
