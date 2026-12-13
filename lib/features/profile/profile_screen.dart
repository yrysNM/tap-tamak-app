import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api/api_exception.dart';
import '../../core/config/env.dart';
import '../../core/i18n/i18n.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/common.dart';
import '../auth/application/auth_controller.dart';
import '../auth/data/auth_repository.dart';
import '../auth/presentation/validators.dart';
import '../moderation/data/moderation_repository.dart';

/// Profile shared by customers and cooks. [extra] lets the cook profile add
/// its own sections (stats, schedule) above the common settings.
/// [avatarImage] and [onAvatarTap] let the cook show and change the photo
/// clients see right in the header card.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({
    super.key,
    this.extra = const [],
    this.avatarImage,
    this.onAvatarTap,
  });
  final List<Widget> extra;
  final String? avatarImage;
  final VoidCallback? onAvatarTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).user;
    final locale = ref.watch(localeProvider);
    final image = avatarImage ?? user?.avatarUrl;
    final Widget avatar = ClipOval(
      child: SizedBox(
        width: 56,
        height: 56,
        child: image != null
            ? NetImage(image, icon: Icons.person)
            : Container(
                color: AppColors.primary.withValues(alpha: 0.15),
                alignment: Alignment.center,
                child: Text(
                  (user?.firstName.isNotEmpty ?? false)
                      ? user!.firstName[0].toUpperCase()
                      : '?',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primaryText,
                  ),
                ),
              ),
      ),
    );
    return Scaffold(
      appBar: AppBar(title: Text(context.t('l_Profile'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          SurfaceCard(
            child: Row(
              children: [
                if (onAvatarTap == null)
                  avatar
                else
                  Semantics(
                    button: true,
                    label: context.t('l_Change_photo'),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: onAvatarTap,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          avatar,
                          Positioned(
                            right: -2,
                            bottom: -2,
                            child: Container(
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(
                                color: AppColors.primary,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Theme.of(context).colorScheme.surface,
                                  width: 2,
                                ),
                              ),
                              child: const Icon(
                                Icons.photo_camera,
                                size: 12,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user?.firstName ?? '',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      if (user?.phone != null)
                        Text(
                          user!.phone!,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      Text(
                        context.t(
                          user?.isCook ?? false ? 'l_Cook' : 'l_Client',
                        ),
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.primaryText,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          ...extra,
          _Group(
            title: context.t('l_Profile_settings'),
            children: [
              ListTile(
                leading: const Icon(Icons.language),
                title: Text(context.t('l_Language')),
                trailing: Text(
                  localeDisplayNames[locale.languageCode]!,
                  style: const TextStyle(color: AppColors.subtle),
                ),
                onTap: () => showLanguagePicker(context, ref),
              ),
              ListTile(
                leading: const Icon(Icons.lock_outline_rounded),
                title: Text(context.t('l_Password')),
                subtitle: Text(
                  context.t('l_Change_password_hint'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () => _changePassword(context, ref),
              ),
              if (!(user?.isCook ?? false))
                ListTile(
                  leading: const Icon(Icons.block_rounded),
                  title: Text(context.t('l_Blocked_users')),
                  onTap: () => _blockedUsers(context),
                ),
            ],
          ),
          _Group(
            title: context.t('l_Help'),
            children: [
              ListTile(
                leading: const Icon(Icons.support_agent_rounded),
                title: Text(context.t('l_Support')),
                subtitle: Text(context.t('l_Support_hint')),
                onTap: () => showSupportSheet(context),
              ),
              ListTile(
                leading: const Icon(Icons.privacy_tip_outlined),
                title: Text(context.t('l_Legal_privacy')),
                onTap: () => context.push('/legal/privacy'),
              ),
              ListTile(
                leading: const Icon(Icons.description_outlined),
                title: Text(context.t('l_Legal_terms')),
                onTap: () => context.push('/legal/terms'),
              ),
              ListTile(
                leading: const Icon(Icons.handshake_outlined),
                title: Text(context.t('l_Legal_offer')),
                onTap: () => context.push(
                  (user?.isCook ?? false)
                      ? '/legal/offerCook'
                      : '/legal/offerClient',
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            icon: const Icon(Icons.logout_rounded),
            label: Text(context.t('l_Log_out')),
            onPressed: () => _logout(context, ref),
          ),
          const SizedBox(height: 8),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            onPressed: () => _deleteAccount(context, ref),
            child: Text(context.t('l_Delete_account')),
          ),
        ],
      ),
    );
  }

  Future<void> _logout(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.t('l_Log_out_q')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(context.t('l_Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(context.t('l_Log_out')),
          ),
        ],
      ),
    );
    if (ok == true) await ref.read(authControllerProvider.notifier).signOut();
  }

  Future<void> _deleteAccount(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.t('l_Delete_account')),
        content: Text(context.t('l_Delete_account_confirm_text')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(context.t('l_Cancel')),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(context.t('l_Delete')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(authRepositoryProvider).deleteAccount();
      if (context.mounted) showAppSnack(context, 'l_Account_deleted');
      await ref.read(authControllerProvider.notifier).signOut(callApi: false);
    } on ApiException catch (e) {
      if (context.mounted) showAppSnack(context, e.message, error: true);
    }
  }

  void _changePassword(BuildContext context, WidgetRef ref) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _ChangePasswordSheet(),
    );
  }

  void _blockedUsers(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => const _BlockedUsersSheet(),
    );
  }
}

void showSupportSheet(BuildContext context) {
  final digits = Env.supportPhone.replaceAll(RegExp(r'\D'), '');
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      minimum: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            context.t('l_Support'),
            style: Theme.of(ctx).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(
            context.t('l_Support_feedback_text'),
            style: const TextStyle(fontSize: 15),
          ),
          const SizedBox(height: 16),
          PrimaryButton(
            icon: Icons.phone_rounded,
            label: context.t('l_Call_support'),
            onPressed: () => launchUrl(Uri.parse('tel:+$digits')),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            icon: const Icon(Icons.chat_rounded),
            label: Text(context.t('l_Write_whatsapp')),
            onPressed: () => launchUrl(
              Uri.parse('https://wa.me/$digits'),
              mode: LaunchMode.externalApplication,
            ),
          ),
        ],
      ),
    ),
  );
}

class _Group extends StatelessWidget {
  const _Group({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: SurfaceCard(
      padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppColors.section,
              ),
            ),
          ),
          ListTileTheme(
            data: const ListTileThemeData(
              iconColor: AppColors.primary,
              horizontalTitleGap: 12,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.all(Radius.circular(16)),
              ),
              titleTextStyle: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.heading,
              ),
              subtitleTextStyle: TextStyle(
                fontSize: 12.5,
                color: AppColors.subtle,
              ),
            ),
            child: Column(children: children),
          ),
        ],
      ),
    ),
  );
}

class _ChangePasswordSheet extends ConsumerStatefulWidget {
  const _ChangePasswordSheet();

  @override
  ConsumerState<_ChangePasswordSheet> createState() =>
      _ChangePasswordSheetState();
}

class _ChangePasswordSheetState extends ConsumerState<_ChangePasswordSheet> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(authRepositoryProvider)
          .changePassword(
            currentPassword: _current.text,
            newPassword: _next.text,
          );
      if (!mounted) return;
      Navigator.pop(context);
      showAppSnack(context, 'l_Password_changed');
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        minimum: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                context.t('l_Change_password'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 14),
              PasswordField(
                label: context.t('l_Current_password'),
                controller: _current,
                validator: (v) => passwordValidator(context, v),
              ),
              const SizedBox(height: 12),
              PasswordField(
                label: context.t('l_New_password'),
                controller: _next,
                isNew: true,
                validator: (v) => passwordValidator(context, v),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                ErrorBanner(_error!),
              ],
              const SizedBox(height: 16),
              PrimaryButton(
                label: context.t('l_Save'),
                loading: _saving,
                onPressed: _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BlockedUsersSheet extends ConsumerWidget {
  const _BlockedUsersSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final blocked = ref.watch(blockedUsersProvider);
    return SafeArea(
      child: SizedBox(
        height: 360,
        child: AsyncValueView(
          value: blocked,
          onRetry: () => ref.invalidate(blockedUsersProvider),
          data: (list) => list.isEmpty
              ? EmptyState(
                  icon: Icons.block_rounded,
                  title: context.t('l_No_blocked_users'),
                )
              : ListView(
                  children: [
                    for (final b in list)
                      ListTile(
                        leading: const Icon(Icons.person_off_outlined),
                        title: Text(b.name ?? b.userId),
                        trailing: TextButton(
                          onPressed: () async {
                            await ref
                                .read(moderationRepositoryProvider)
                                .unblock(b.userId);
                            ref.invalidate(blockedUsersProvider);
                          },
                          child: Text(context.t('l_Unblock')),
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}
