import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../data/orders.dart';

/// Five-step progress bar: placed → accepted → cooking → on the way → delivered.
class OrderTimeline extends StatelessWidget {
  const OrderTimeline({super.key, required this.status});
  final OrderStatus status;

  static const _steps = [
    'l_Step_placed',
    'l_Step_accepted',
    'l_Order_status_cooking',
    'l_Order_status_on_the_way',
    'l_Order_status_delivered',
  ];

  @override
  Widget build(BuildContext context) {
    final current = status.step;
    if (current < 0) return const SizedBox.shrink();
    // Figma "Статус заказа": numbered circles joined by a line; done and
    // current steps are orange, the current one with a soft ring.
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < _steps.length; i++)
          Expanded(
            child: Column(
              children: [
                SizedBox(
                  height: 30,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Container(
                              height: 2,
                              color: i == 0
                                  ? const Color(0x00000000)
                                  : (i <= current
                                        ? AppColors.primary
                                        : AppColors.border),
                            ),
                          ),
                          Expanded(
                            child: Container(
                              height: 2,
                              color: i == _steps.length - 1
                                  ? const Color(0x00000000)
                                  : (i < current
                                        ? AppColors.primary
                                        : AppColors.border),
                            ),
                          ),
                        ],
                      ),
                      Container(
                        width: 26,
                        height: 26,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i <= current
                              ? AppColors.primary
                              : AppColors.white,
                          border: Border.all(
                            color: i == current
                                ? AppColors.primaryLight
                                : (i < current
                                      ? AppColors.primary
                                      : AppColors.border),
                            width: i == current ? 3 : 1.5,
                          ),
                        ),
                        child: Text(
                          '${i + 1}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: i <= current
                                ? AppColors.white
                                : AppColors.subtle,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 1),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      // One word per line, shrunk to fit, so long Kazakh
                      // words are never broken in the middle.
                      context.t(_steps[i]).split(' ').join('\n'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 10.5,
                        height: 1.2,
                        fontWeight: i == current
                            ? FontWeight.w800
                            : FontWeight.w500,
                        color: i <= current
                            ? AppColors.heading
                            : AppColors.subtle,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
