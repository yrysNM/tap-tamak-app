import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../cooks/data/cooks_repository.dart';
import '../data/moderation_repository.dart';

Future<void> showReportSheet(
  BuildContext context,
  WidgetRef ref, {
  required ReportTarget target,
  required String targetId,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _ReportSheet(target: target, targetId: targetId),
  );
}

class _ReportSheet extends ConsumerStatefulWidget {
  const _ReportSheet({required this.target, required this.targetId});
  final ReportTarget target;
  final String targetId;

  @override
  ConsumerState<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends ConsumerState<_ReportSheet> {
  ReportReason _reason = ReportReason.offensiveContent;
  final _details = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _sending = true);
    try {
      await ref
          .read(moderationRepositoryProvider)
          .report(
            target: widget.target,
            targetId: widget.targetId,
            reason: _reason,
            details: _details.text,
          );
      if (!mounted) return;
      Navigator.pop(context);
      showAppSnack(context, 'l_Report_submitted');
    } on ApiException catch (_) {
      if (mounted) showAppSnack(context, 'l_Report_failed', error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                context.t('l_Report_content_title'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 6),
              Text(
                context.t('l_Report_content_hint'),
                style: const TextStyle(fontSize: 14, color: AppColors.subtle),
              ),
              const SizedBox(height: 12),
              RadioGroup<ReportReason>(
                groupValue: _reason,
                onChanged: (v) => setState(() => _reason = v ?? _reason),
                child: Column(
                  children: [
                    for (final r in ReportReason.values)
                      RadioListTile<ReportReason>(
                        value: r,
                        contentPadding: EdgeInsets.zero,
                        title: Text(context.t(r.labelKey)),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              AppTextField(
                label: context.t('l_Report_details_label'),
                hint: context.t('l_Report_details_placeholder'),
                controller: _details,
                maxLines: 3,
              ),
              const SizedBox(height: 16),
              PrimaryButton(
                label: context.t('l_Report_submit'),
                loading: _sending,
                onPressed: _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Asks for confirmation, blocks the cook and hides them everywhere.
/// Returns true when the cook was blocked.
Future<bool> confirmBlockCook(
  BuildContext context,
  WidgetRef ref,
  String cookId,
) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(context.t('l_Block_cook')),
      content: Text(context.t('l_Block_user_hint')),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(context.t('l_Cancel')),
        ),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: AppColors.error),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(context.t('l_Block_confirm')),
        ),
      ],
    ),
  );
  if (ok != true) return false;
  try {
    await ref.read(moderationRepositoryProvider).blockCook(cookId);
    ref.invalidate(blockedUsersProvider);
    ref.invalidate(cooksProvider);
    if (context.mounted) showAppSnack(context, 'l_Block_success');
    return true;
  } on ApiException catch (_) {
    if (context.mounted) showAppSnack(context, 'l_Block_failed', error: true);
    return false;
  }
}
