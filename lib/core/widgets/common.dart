import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../api/api_exception.dart';
import '../config/env.dart';
import '../i18n/i18n.dart';
import '../theme/app_colors.dart';
import 'app_widgets.dart';

/// Network image that resolves relative upload paths and shows a neutral
/// placeholder while loading or on error.
class NetImage extends StatelessWidget {
  const NetImage(this.url, {super.key, this.fit = BoxFit.cover, this.icon});
  final String? url;
  final BoxFit fit;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final resolved = Env.resolveMediaUrl(url);
    final placeholder = Container(
      color: AppColors.surfaceWarm,
      alignment: Alignment.center,
      child: Icon(icon ?? Icons.restaurant_rounded, color: AppColors.caption),
    );
    if (resolved == null) return placeholder;
    return CachedNetworkImage(
      imageUrl: resolved,
      fit: fit,
      placeholder: (_, _) => placeholder,
      errorWidget: (_, _, _) => placeholder,
    );
  }
}

/// Loading / error / data switch for a Riverpod [AsyncValue], with retry.
/// Keeps showing the previous data while refreshing.
class AsyncValueView<T> extends StatelessWidget {
  const AsyncValueView({
    super.key,
    required this.value,
    required this.data,
    required this.onRetry,
  });

  final AsyncValue<T> value;
  final Widget Function(T data) data;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (value.hasValue) return data(value.requireValue);
    if (value.hasError) {
      return ErrorState(error: value.error!, onRetry: onRetry);
    }
    return const Center(child: CircularProgressIndicator());
  }
}

class ErrorState extends StatelessWidget {
  const ErrorState({super.key, required this.error, required this.onRetry});
  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final message = error is ApiException
        ? ((error as ApiException).isNetwork
              ? 'l_Network_error'
              : (error as ApiException).message)
        : 'l_Request_failed';
    return EmptyState(
      icon: Icons.cloud_off_rounded,
      title: tr(context, message),
      actionLabel: context.t('l_Retry'),
      onAction: onRetry,
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 34, color: AppColors.primary),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 6),
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 15, color: AppColors.subtle),
              ),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 20),
              SizedBox(
                width: 220,
                child: OutlinedButton(
                  onPressed: onAction,
                  child: Text(actionLabel!),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// `−  2  +` quantity control (Figma: white capsule, 40pt tap targets).
class QuantityStepper extends StatelessWidget {
  const QuantityStepper({
    super.key,
    required this.value,
    required this.onChanged,
    this.max = 99,
    this.enabled = true,
  });

  final int value;
  final ValueChanged<int> onChanged;
  final int max;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    // 44 pt: the minimum comfortable touch target (WCAG 2.5.5 / Apple HIG).
    Widget btn(IconData icon, VoidCallback? onTap, String tooltip) => SizedBox(
      width: 44,
      height: 44,
      child: IconButton(
        tooltip: tooltip,
        onPressed: enabled ? onTap : null,
        icon: Icon(icon, size: 18),
        style: IconButton.styleFrom(
          backgroundColor: AppColors.primaryLight,
          foregroundColor: AppColors.primaryText,
          disabledBackgroundColor: AppColors.surfaceWarm,
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          btn(
            Icons.remove_rounded,
            value > 0 ? () => onChanged(value - 1) : null,
            context.t('l_Decrease'),
          ),
          SizedBox(
            width: 28,
            child: Text(
              '$value',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppColors.heading,
              ),
            ),
          ),
          btn(
            Icons.add_rounded,
            value < max ? () => onChanged(value + 1) : null,
            context.t('l_Increase'),
          ),
        ],
      ),
    );
  }
}

/// Rounded pill with a tone color.
class StatusPill extends StatelessWidget {
  const StatusPill(this.label, {super.key, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(8, 5, 12, 5),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.13),
      borderRadius: BorderRadius.circular(AppRadius.pill),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: _readable(color),
            ),
          ),
        ),
      ],
    ),
  );
}

/// Darkens a tone colour until small text in it reads at 4.5:1 or more on
/// the light tinted pill (WCAG 1.4.3). The dot keeps the original tone.
Color _readable(Color c) {
  var hsl = HSLColor.fromColor(c);
  double ratio(Color fg) => 1.05 / (fg.computeLuminance() + 0.05);
  while (ratio(hsl.toColor()) < 4.8 && hsl.lightness > 0.05) {
    hsl = hsl.withLightness(hsl.lightness - 0.03);
  }
  return hsl.toColor();
}

class RatingLabel extends StatelessWidget {
  const RatingLabel({super.key, required this.rating, this.reviews});
  final double rating;
  final int? reviews;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Icon(Icons.star_rounded, size: 18, color: AppColors.warning),
      const SizedBox(width: 2),
      Text(
        rating > 0 ? rating.toStringAsFixed(1) : '—',
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
      ),
      if (reviews != null && reviews! > 0)
        Text(
          ' ($reviews)',
          style: const TextStyle(fontSize: 13, color: AppColors.subtle),
        ),
    ],
  );
}
