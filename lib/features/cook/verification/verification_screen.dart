import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/format.dart';
import '../../../core/utils/pickers.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/common.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/data/auth_models.dart';
import '../../checkout/presentation/address_map_picker.dart';
import '../../geo/data/geo.dart';
import '../../profile/profile_screen.dart';
import '../../shell/mode_switch.dart';
import '../data/cook_api.dart';

const minKitchenPhotos = 3;
const maxKitchenPhotos = 6;

/// Cook verification. Status is re-checked on open, on resume and every
/// 30 s while under review, so an approval moves the cook to the dashboard
/// without tapping "refresh".
class VerificationScreen extends ConsumerStatefulWidget {
  const VerificationScreen({super.key});

  @override
  ConsumerState<VerificationScreen> createState() => _VerificationScreenState();
}

class _VerificationScreenState extends ConsumerState<VerificationScreen>
    with WidgetsBindingObserver {
  bool _editing = false;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _poll = Timer.periodic(const Duration(seconds: 30), (_) {
      final s = ref.read(verificationProvider).value?.status;
      if (s == VerificationStatus.underReview && !_editing) {
        ref.invalidate(verificationProvider);
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_editing) {
      ref.invalidate(verificationProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Keep the router's status in sync: APPROVED redirects to the dashboard.
    ref.listen(verificationProvider, (_, next) {
      final s = next.value?.status;
      if (s != null) {
        ref.read(authControllerProvider.notifier).setVerificationStatus(s);
      }
    });
    final v = ref.watch(verificationProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(context.t('l_Verification_title')),
        actions: [
          IconButton(
            tooltip: context.t('l_Switch_to_client'),
            icon: const Icon(Icons.shopping_bag_outlined),
            onPressed: () =>
                ref.read(authControllerProvider.notifier).setClientMode(true),
          ),
          IconButton(
            tooltip: context.t('l_Support'),
            icon: const Icon(Icons.support_agent_rounded),
            onPressed: () => showSupportSheet(context),
          ),
        ],
      ),
      body: AsyncValueView(
        value: v,
        onRetry: () => ref.invalidate(verificationProvider),
        data: (info) {
          final showForm =
              _editing ||
              (info.status == VerificationStatus.pending && !info.hasDocuments);
          if (showForm) {
            return _VerificationForm(
              rejectionReason: info.status == VerificationStatus.rejected
                  ? info.rejectionReason
                  : null,
              onCancel: info.hasDocuments
                  ? () => setState(() => _editing = false)
                  : null,
              onSubmitted: () {
                setState(() => _editing = false);
                ref.invalidate(verificationProvider);
              },
            );
          }
          return RefreshIndicator(
            onRefresh: () => ref.refresh(verificationProvider.future),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                _StatusCard(
                  info: info,
                  onEdit: () => setState(() => _editing = true),
                ),
                if (info.kitchenPhotoUrls.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Text(
                    context.t('l_Kitchen_photos'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 90,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: info.kitchenPhotoUrls.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (_, i) => ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: SizedBox(
                          width: 90,
                          child: NetImage(info.kitchenPhotoUrls[i]),
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                const ModeSwitchTile(),
                const SizedBox(height: 10),
                const _LogoutLink(),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.info, required this.onEdit});
  final VerificationInfo info;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).languageCode;
    final (icon, color, title, body) = switch (info.status) {
      VerificationStatus.underReview => (
        Icons.hourglass_top_rounded,
        AppColors.warning,
        'l_Application_under_review',
        'l_Under_review_hint',
      ),
      VerificationStatus.rejected => (
        Icons.error_outline_rounded,
        AppColors.error,
        'l_Application_rejected',
        'l_Rejected_resubmit_hint',
      ),
      VerificationStatus.approved => (
        Icons.verified_rounded,
        AppColors.success,
        'l_Verification_status_approved',
        'l_Verification_status_approved',
      ),
      VerificationStatus.pending => (
        Icons.upload_file_rounded,
        AppColors.primary,
        'l_Verification_not_sent',
        'l_Verification_subtitle',
      ),
    };
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: color),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  context.t(title),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          if (info.status == VerificationStatus.rejected &&
              info.rejectionReason != null) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.t('l_Rejection_reason'),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.error,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    info.rejectionReason!,
                    style: const TextStyle(fontSize: 15),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            context.t(body),
            style: const TextStyle(
              fontSize: 15,
              height: 1.4,
              color: AppColors.body,
            ),
          ),
          if (info.submittedAt != null) ...[
            const SizedBox(height: 8),
            Text(
              '${context.t('l_Submitted_at')}: ${formatOrderDate(info.submittedAt, locale)}',
              style: const TextStyle(fontSize: 13, color: AppColors.subtle),
            ),
          ],
          if (info.status != VerificationStatus.underReview &&
              info.status != VerificationStatus.approved) ...[
            const SizedBox(height: 16),
            PrimaryButton(
              icon: Icons.edit_document,
              label: context.t(
                info.status == VerificationStatus.rejected
                    ? 'l_Fix_and_resend'
                    : 'l_Start_verification',
              ),
              onPressed: onEdit,
            ),
          ],
          if (info.status == VerificationStatus.underReview) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    context.t('l_Auto_refresh_hint'),
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.subtle,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _LogoutLink extends ConsumerWidget {
  const _LogoutLink();

  @override
  Widget build(BuildContext context, WidgetRef ref) => Center(
    child: TextButton.icon(
      style: TextButton.styleFrom(foregroundColor: AppColors.subtle),
      icon: const Icon(Icons.logout_rounded, size: 18),
      label: Text(context.t('l_Log_out')),
      onPressed: () => ref.read(authControllerProvider.notifier).signOut(),
    ),
  );
}

// ---------------------------------------------------------------- form

class _VerificationForm extends ConsumerStatefulWidget {
  const _VerificationForm({
    required this.onSubmitted,
    this.onCancel,
    this.rejectionReason,
  });
  final VoidCallback onSubmitted;
  final VoidCallback? onCancel;
  final String? rejectionReason;

  @override
  ConsumerState<_VerificationForm> createState() => _VerificationFormState();
}

class _VerificationFormState extends ConsumerState<_VerificationForm> {
  int _step = 0;
  final _photos = <PickedUpload>[];
  PickedUpload? _certificate;
  LatLng? _location;
  GeoAddress? _address;
  bool _resolvingAddress = false;
  int _addressRequest = 0;
  bool _locating = false;
  bool _submitting = false;
  double _progress = 0;
  String? _error;

  bool get _photosOk => _photos.length >= minKitchenPhotos;
  bool get _certOk => _certificate != null;
  bool get _locationOk => _location != null;

  bool _stepDone(int i) => switch (i) {
    0 => _photosOk,
    1 => _certOk,
    2 => _locationOk,
    _ => false,
  };

  Future<void> _addPhotos({required bool camera}) async {
    final room = maxKitchenPhotos - _photos.length;
    if (room <= 0) return;
    final picked = camera
        ? [?await pickImage(camera: true)]
        : await pickImages(limit: room);
    final ok = <PickedUpload>[];
    for (final p in picked.take(room)) {
      final err = validateUpload(p);
      if (err != null) {
        if (mounted) showAppSnack(context, err, error: true);
      } else {
        ok.add(p);
      }
    }
    setState(() => _photos.addAll(ok));
  }

  Future<void> _pickCertificate() async {
    final p = await pickDocument();
    if (p == null) return;
    final err = validateUpload(p);
    if (err != null) {
      if (mounted) showAppSnack(context, err, error: true);
      return;
    }
    setState(() => _certificate = p);
  }

  Future<void> _useMyLocation() async {
    setState(() => _locating = true);
    final p = await currentPosition();
    if (!mounted) return;
    setState(() {
      _locating = false;
    });
    if (p == null) {
      showAppSnack(context, 'l_Location_unavailable', error: true);
      return;
    }
    _setLocation(p);
  }

  /// Keeps the point for the server and shows a street address instead of
  /// raw coordinates. [known] is the map picker's address, when it has one.
  Future<void> _setLocation(LatLng p, {GeoAddress? known}) async {
    final id = ++_addressRequest;
    final hasAddress =
        known != null && !RegExp(r'^[\d.,\s-]+$').hasMatch(known.displayName);
    setState(() {
      _location = p;
      _address = hasAddress ? known : null;
      _resolvingAddress = !hasAddress;
    });
    if (hasAddress) return;
    GeoAddress? a;
    try {
      a = await ref.read(geoRepositoryProvider).reverse(p);
    } catch (_) {
      a = null;
    }
    if (!mounted || id != _addressRequest) return;
    setState(() {
      _address = a;
      _resolvingAddress = false;
    });
  }

  String _locationLabel(BuildContext context, {bool short = false}) {
    final a = _address;
    if (a != null) return short ? a.shortLine : a.displayName;
    return context.t(
      _resolvingAddress ? 'l_Finding_address' : 'l_Location_pinned',
    );
  }

  Future<void> _pickOnMap() async {
    final r = await Navigator.of(context).push<GeoAddress>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => AddressMapPicker(
          initial: _location,
          checkZone: false,
          title: context.t('l_Kitchen_location'),
        ),
      ),
    );
    if (r != null) _setLocation(r.point, known: r);
  }

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
      _error = null;
      _progress = 0;
    });
    try {
      await ref
          .read(cookApiProvider)
          .submitVerification(
            kitchenPhotos: _photos,
            certificate: _certificate!,
            latitude: _location!.latitude,
            longitude: _location!.longitude,
            onProgress: (p) => setState(() => _progress = p),
          );
      if (!mounted) return;
      showAppSnack(context, 'l_Verification_sent');
      widget.onSubmitted();
    } on ApiException catch (e) {
      setState(() => _error = e.isNetwork ? 'l_Network_error' : e.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final steps = [
      'l_Kitchen_photos',
      'l_Certificate',
      'l_Kitchen_location',
      'l_Check_and_send',
    ];
    return Column(
      children: [
        // Step indicator
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Row(
            children: [
              for (var i = 0; i < steps.length; i++) ...[
                Expanded(
                  child: GestureDetector(
                    onTap:
                        (i <= _step || (i > 0 && _stepDone(i - 1))) &&
                            !_submitting
                        ? () => setState(() => _step = i)
                        : null,
                    child: Column(
                      children: [
                        CircleAvatar(
                          radius: 14,
                          backgroundColor: i == _step
                              ? AppColors.primary
                              : (_stepDone(i)
                                    ? AppColors.success
                                    : AppColors.border),
                          child: _stepDone(i) && i != _step
                              ? const Icon(
                                  Icons.check,
                                  size: 16,
                                  color: Colors.white,
                                )
                              : Text(
                                  '${i + 1}',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: i == _step
                                        ? Colors.white
                                        : AppColors.subtle,
                                  ),
                                ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          context.t(steps[i]),
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: i == _step
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: i == _step
                                ? AppColors.heading
                                : AppColors.subtle,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              if (widget.rejectionReason != null && _step == 0) ...[
                ErrorBanner(
                  '${context.t('l_Rejection_reason')}: ${widget.rejectionReason}',
                ),
                const SizedBox(height: 16),
              ],
              ...switch (_step) {
                0 => _photosStep(context),
                1 => _certificateStep(context),
                2 => _locationStep(context),
                _ => _reviewStep(context),
              },
            ],
          ),
        ),
        SafeArea(
          minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            children: [
              if (_step > 0 || widget.onCancel != null)
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: SizedBox(
                    width: 110,
                    child: OutlinedButton(
                      onPressed: _submitting
                          ? null
                          : () => _step > 0
                                ? setState(() => _step--)
                                : widget.onCancel!(),
                      child: Text(context.t(_step > 0 ? 'l_Back' : 'l_Cancel')),
                    ),
                  ),
                ),
              Expanded(
                child: _step < 3
                    ? PrimaryButton(
                        label: context.t('l_Next'),
                        onPressed: _stepDone(_step)
                            ? () => setState(() => _step++)
                            : null,
                      )
                    : PrimaryButton(
                        icon: Icons.send_rounded,
                        label: context.t('l_Send_for_review'),
                        loading: _submitting,
                        onPressed: _photosOk && _certOk && _locationOk
                            ? _submit
                            : null,
                      ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _hint(String key) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Text(
      context.t(key),
      style: const TextStyle(fontSize: 15, height: 1.4, color: AppColors.body),
    ),
  );

  List<Widget> _photosStep(BuildContext context) => [
    _hint('l_Kitchen_photos_hint'),
    Text(
      context.t('l_Photos_counter', {
        'count': _photos.length,
        'min': minKitchenPhotos,
        'max': maxKitchenPhotos,
      }),
      style: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: _photosOk ? AppColors.success : AppColors.subtle,
      ),
    ),
    const SizedBox(height: 10),
    GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      children: [
        for (var i = 0; i < _photos.length; i++)
          Stack(
            fit: StackFit.expand,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.file(File(_photos[i].path), fit: BoxFit.cover),
              ),
              Positioned(
                right: 4,
                top: 4,
                child: IconButton.filled(
                  tooltip: context.t('l_Delete'),
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.black54,
                    minimumSize: const Size(32, 32),
                    padding: EdgeInsets.zero,
                  ),
                  iconSize: 18,
                  onPressed: () => setState(() => _photos.removeAt(i)),
                  icon: const Icon(Icons.close, color: Colors.white),
                ),
              ),
            ],
          ),
        if (_photos.length < maxKitchenPhotos)
          Material(
            color: AppColors.peachWash,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => _addPhotos(camera: false),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.add_photo_alternate_outlined,
                    color: AppColors.primary,
                    size: 30,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    context.t('l_Gallery'),
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.primaryText,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
    const SizedBox(height: 12),
    if (_photos.length < maxKitchenPhotos)
      OutlinedButton.icon(
        icon: const Icon(Icons.photo_camera_outlined),
        label: Text(context.t('l_Take_photo')),
        onPressed: () => _addPhotos(camera: true),
      ),
  ];

  List<Widget> _certificateStep(BuildContext context) => [
    _hint('l_Certificate_hint'),
    if (_certificate != null)
      SurfaceCard(
        child: Row(
          children: [
            Icon(
              _certificate!.isPdf
                  ? Icons.picture_as_pdf_rounded
                  : Icons.image_rounded,
              color: AppColors.primary,
              size: 32,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _certificate!.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    '${(_certificate!.size / 1024 / 1024).toStringAsFixed(1)} MB',
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.subtle,
                    ),
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: _pickCertificate,
              child: Text(context.t('l_Change')),
            ),
          ],
        ),
      )
    else ...[
      PrimaryButton(
        icon: Icons.upload_file_rounded,
        label: context.t('l_Choose_file'),
        onPressed: _pickCertificate,
      ),
      const SizedBox(height: 10),
      OutlinedButton.icon(
        icon: const Icon(Icons.photo_camera_outlined),
        label: Text(context.t('l_Take_photo')),
        onPressed: () async {
          final p = await pickImage(camera: true);
          if (p != null) setState(() => _certificate = p);
        },
      ),
      const SizedBox(height: 8),
      Text(
        context.t('l_Certificate_formats'),
        style: const TextStyle(fontSize: 13, color: AppColors.subtle),
      ),
    ],
  ];

  List<Widget> _locationStep(BuildContext context) => [
    _hint('l_Kitchen_location_hint'),
    if (_location != null)
      Container(
        padding: const EdgeInsets.all(12),
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: AppColors.success.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            const Icon(Icons.check_circle_rounded, color: AppColors.success),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                _locationLabel(context),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    PrimaryButton(
      icon: Icons.my_location_rounded,
      label: context.t('l_Use_my_location'),
      loading: _locating,
      onPressed: _useMyLocation,
    ),
    const SizedBox(height: 10),
    OutlinedButton.icon(
      icon: const Icon(Icons.map_outlined),
      label: Text(context.t('l_Pick_on_map')),
      onPressed: _pickOnMap,
    ),
  ];

  List<Widget> _reviewStep(BuildContext context) => [
    _hint('l_Check_and_send_hint'),
    _ReviewRow(
      icon: Icons.photo_library_outlined,
      label: context.t('l_Kitchen_photos'),
      value: '${_photos.length}',
      ok: _photosOk,
      onEdit: () => setState(() => _step = 0),
    ),
    _ReviewRow(
      icon: Icons.description_outlined,
      label: context.t('l_Certificate'),
      value: _certificate?.name ?? '—',
      ok: _certOk,
      onEdit: () => setState(() => _step = 1),
    ),
    _ReviewRow(
      icon: Icons.place_outlined,
      label: context.t('l_Kitchen_location'),
      value: _location == null
          ? '—'
          : _locationLabel(context, short: true),
      ok: _locationOk,
      onEdit: () => setState(() => _step = 2),
    ),
    if (_submitting) ...[
      const SizedBox(height: 16),
      LinearProgressIndicator(
        value: _progress > 0 ? _progress : null,
        minHeight: 6,
      ),
      const SizedBox(height: 6),
      Text(
        '${context.t('l_Uploading')} ${(_progress * 100).round()}%',
        style: const TextStyle(fontSize: 13, color: AppColors.subtle),
      ),
    ],
    if (_error != null) ...[const SizedBox(height: 16), ErrorBanner(_error!)],
  ];
}

class _ReviewRow extends StatelessWidget {
  const _ReviewRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.ok,
    required this.onEdit,
  });
  final IconData icon;
  final String label;
  final String value;
  final bool ok;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: SurfaceCard(
      padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
      child: Row(
        children: [
          Icon(
            ok ? Icons.check_circle_rounded : icon,
            color: ok ? AppColors.success : AppColors.subtle,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, color: AppColors.subtle),
                ),
              ],
            ),
          ),
          TextButton(onPressed: onEdit, child: Text(context.t('l_Change'))),
        ],
      ),
    ),
  );
}
