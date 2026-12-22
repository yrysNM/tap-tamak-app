import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_widgets.dart';
import 'app_update.dart';

/// Replaces the whole app with [UpdateRequiredScreen] once the server says this
/// version is too old. Checked at start and each time the app is reopened.
class UpdateGate extends ConsumerStatefulWidget {
  const UpdateGate({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<UpdateGate> createState() => _UpdateGateState();
}

class _UpdateGateState extends ConsumerState<UpdateGate> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () => ref.invalidate(updateRequiredProvider),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // While a re-check runs, `value` keeps the previous answer.
    final required = ref.watch(updateRequiredProvider).value ?? false;
    return required ? const UpdateRequiredScreen() : widget.child;
  }
}

class UpdateRequiredScreen extends StatefulWidget {
  const UpdateRequiredScreen({super.key});

  @override
  State<UpdateRequiredScreen> createState() => _UpdateRequiredScreenState();
}

class _UpdateRequiredScreenState extends State<UpdateRequiredScreen> {
  bool _failed = false;

  Future<void> _openStore() async {
    var opened = false;
    try {
      opened = await launchUrl(storeUrl, mode: LaunchMode.externalApplication);
    } catch (_) {
      // Reported below.
    }
    if (mounted) setState(() => _failed = !opened);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.pageCream,
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(child: AppLogo(size: 96)),
              const SizedBox(height: 24),
              Text(
                context.t('l_Update_required'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: AppColors.heading,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                context.t('l_Update_required_text'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                  height: 1.4,
                  color: AppColors.body,
                ),
              ),
              const SizedBox(height: 24),
              PrimaryButton(
                label: context.t('l_Update_now'),
                onPressed: _openStore,
              ),
              if (_failed) ...[
                const SizedBox(height: 12),
                Text(
                  context.t('l_Store_open_failed'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 14, color: AppColors.error),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}
