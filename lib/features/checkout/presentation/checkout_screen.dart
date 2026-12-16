import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/format.dart';
import '../../../core/utils/phone.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/presentation/validators.dart';
import '../../basket/data/basket.dart';
import '../../basket/data/cook_open_status.dart';
import '../../basket/presentation/cook_closed_notice.dart';
import '../../geo/data/delivery_zone.dart';
import '../../geo/data/geo.dart';
import '../../orders/data/orders.dart';
import 'address_map_picker.dart';

/// Checkout in one scroll: address (search or map), details, contact,
/// server-side price quote, then a single "Place order" button.
class CheckoutScreen extends ConsumerStatefulWidget {
  const CheckoutScreen({super.key});

  @override
  ConsumerState<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends ConsumerState<CheckoutScreen> {
  final _form = GlobalKey<FormState>();
  final _search = TextEditingController();
  final _apartment = TextEditingController();
  final _entrance = TextEditingController();
  final _floor = TextEditingController();
  final _intercom = TextEditingController();
  final _comment = TextEditingController();
  late final TextEditingController _phone;

  GeoAddress? _address;
  List<GeoAddress> _suggestions = const [];
  bool _searching = false;
  String? _searchError;
  Timer? _debounce;
  int _searchId = 0;

  OrderQuote? _quote;
  bool _quoting = false;
  bool _submitting = false;
  bool _saveAddress = false;

  @override
  void initState() {
    super.initState();
    final phone = ref.read(authControllerProvider).user?.phone;
    _phone = TextEditingController(
      text: phone == null
          ? ''
          : KzPhoneInputFormatter()
                .formatEditUpdate(
                  TextEditingValue.empty,
                  TextEditingValue(text: phone),
                )
                .text,
    );
    // Working hours may have ended since the basket was filled.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.invalidate(basketCookStatusProvider);
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    for (final c in [
      _search,
      _apartment,
      _entrance,
      _floor,
      _intercom,
      _comment,
      _phone,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  // ------------------------------------------------------------ address

  void _onSearchChanged(String q) {
    _debounce?.cancel();
    if (q.trim().length < 3) {
      setState(() {
        _suggestions = const [];
        _searching = false;
        _searchError = null;
      });
      return;
    }
    setState(() => _searching = true);
    _debounce = Timer(const Duration(milliseconds: 450), () => _runSearch(q));
  }

  Future<void> _runSearch(String q) async {
    final id = ++_searchId;
    try {
      final near = ref.read(userLocationProvider).value;
      final results = await ref
          .read(geoRepositoryProvider)
          .search(q, near: near);
      if (!mounted || id != _searchId) return;
      setState(() {
        _suggestions = results;
        _searching = false;
        _searchError = results.isEmpty ? 'l_Address_geocode_not_found' : null;
      });
    } on ApiException catch (_) {
      if (!mounted || id != _searchId) return;
      setState(() {
        _suggestions = const [];
        _searching = false;
        _searchError = 'l_Address_geocode_failed';
      });
    }
  }

  Future<void> _select(GeoAddress a) async {
    FocusScope.of(context).unfocus();
    if (!a.precise || !inDeliveryZone(a.point)) {
      // Street-only match or outside the zone: confirm the exact point.
      await _openMap(a.point);
      return;
    }
    _setAddress(a);
  }

  Future<void> _openMap([LatLng? near]) async {
    FocusScope.of(context).unfocus();
    final result = await Navigator.of(context).push<GeoAddress>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => AddressMapPicker(initial: near ?? _address?.point),
      ),
    );
    if (result != null) _setAddress(result);
  }

  void _setAddress(GeoAddress a) {
    setState(() {
      _address = a;
      _suggestions = const [];
      _searchError = null;
      _search.clear();
    });
    _requote();
  }

  // ------------------------------------------------------------ order

  /// Basket cooks too far from the delivery address (none for test accounts
  /// listed in [distanceExemptUserIds]).
  List<CookOpenStatus> _farCooks(Map<String, CookOpenStatus>? statuses) =>
      isDistanceExempt(ref.read(authControllerProvider).user?.id)
      ? const []
      : farCooks(statuses, _address?.point);

  CheckoutPayload _payload() => CheckoutPayload(
    addressLine: _address!.displayName,
    city: _address!.city,
    apartment: _apartment.text,
    entrance: _entrance.text,
    floor: _floor.text,
    intercom: _intercom.text,
    courierComment: _comment.text,
    contactPhone: normalizePhone(_phone.text),
    saveAddress: _saveAddress,
    latitude: _address!.lat,
    longitude: _address!.lng,
  );

  Future<void> _requote() async {
    if (_address == null || !isValidKzPhone(_phone.text)) return;
    setState(() => _quoting = true);
    try {
      final q = await ref.read(ordersRepositoryProvider).prepare(_payload());
      if (mounted) setState(() => _quote = q);
    } catch (_) {
      if (mounted) setState(() => _quote = null);
    } finally {
      if (mounted) setState(() => _quoting = false);
    }
  }

  Future<void> _submit() async {
    final validForm = _form.currentState!.validate();
    if (_address == null) {
      showAppSnack(context, 'l_Enter_delivery_address', error: true);
      return;
    }
    if (!validForm) return;
    if (!inDeliveryZone(_address!.point)) {
      showAppSnack(context, 'l_Address_outside_delivery_zone', error: true);
      return;
    }
    setState(() => _submitting = true);
    try {
      // Last check right before the order: a cook's hours may just have ended.
      // The basket is kept, so the client can order once the cook is open.
      var statuses = const <String, CookOpenStatus>{};
      try {
        statuses = await ref.refresh(basketCookStatusProvider.future);
      } catch (_) {
        // Status unknown: the server still checks the hours on create.
      }
      final closed = closedCooks(statuses);
      if (closed.isNotEmpty) {
        if (mounted) {
          showAppSnack(
            context,
            cookClosedMessage(context, closed.first),
            error: true,
          );
        }
        return;
      }
      // Cooks deliver only within maxCookDistanceKm of the delivery address.
      final far = _farCooks(statuses);
      if (far.isNotEmpty) {
        if (mounted) {
          showAppSnack(
            context,
            cookTooFarMessage(context, far.first),
            error: true,
          );
        }
        return;
      }
      final ids = await ref.read(ordersRepositoryProvider).create(_payload());
      ref.invalidate(basketProvider);
      ref.invalidate(myOrdersProvider);
      if (!mounted) return;
      showAppSnack(
        context,
        ids.length > 1
            ? context.t('l_Orders_placed_count', {'count': ids.length})
            : 'l_Order_placed',
      );
      context.go('/orders');
    } on ApiException catch (e) {
      final closedName = closedCookFromError(e);
      if (closedName != null) ref.invalidate(basketCookStatusProvider);
      if (mounted) {
        showAppSnack(
          context,
          closedName != null
              ? context.t('l_Cook_not_accepting', {'name': closedName})
              : (_deliveryZoneError(context, e) ??
                    (e.isNetwork ? 'l_Network_error' : e.message)),
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final basket = ref.watch(basketProvider).value ?? Basket.empty;
    final itemsTotal = _quote?.itemsTotal ?? basket.total;
    final total = _quote?.total ?? basket.total;
    final statuses = ref.watch(basketCookStatusProvider).value;
    final closed = closedCooks(statuses);
    final far = _farCooks(statuses);

    return Scaffold(
      appBar: AppBar(title: Text(context.t('l_Checkout'))),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            for (final s in closed)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: CookClosedNotice(s),
              ),
            for (final s in far)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: CookClosedNotice(s, tooFar: true),
              ),
            _Section(
              title: context.t('l_Delivery_address'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_address != null)
                    _SelectedAddress(
                      address: _address!,
                      onChange: () => setState(() => _address = null),
                    )
                  else ...[
                    TextField(
                      controller: _search,
                      onChanged: _onSearchChanged,
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: context.t('l_Address_placeholder'),
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _searching
                            ? const Padding(
                                padding: EdgeInsets.all(14),
                                child: SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              )
                            : null,
                      ),
                    ),
                    if (_searchError != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          tr(context, _searchError!),
                          style: const TextStyle(
                            fontSize: 14,
                            color: AppColors.error,
                          ),
                        ),
                      ),
                    for (final s in _suggestions)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          s.precise
                              ? Icons.home_outlined
                              : Icons.signpost_outlined,
                          color: inDeliveryZone(s.point)
                              ? AppColors.primary
                              : AppColors.caption,
                        ),
                        title: Text(
                          s.shortLine,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          !inDeliveryZone(s.point)
                              ? context.t('l_Address_outside_delivery_zone')
                              : (s.precise
                                    ? s.displayName
                                    : context.t('l_Street_only_hint')),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: () => _select(s),
                      ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.map_outlined),
                      label: Text(context.t('l_Pick_on_map')),
                      onPressed: _openMap,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      context.t('l_Delivery_districts_notice'),
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.subtle,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: AppTextField(
                          label: context.t('l_Apartment_office'),
                          controller: _apartment,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: AppTextField(
                          label: context.t('l_Entrance'),
                          controller: _entrance,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: AppTextField(
                          label: context.t('l_Floor'),
                          controller: _floor,
                          keyboardType: TextInputType.number,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: AppTextField(
                          label: context.t('l_Intercom'),
                          controller: _intercom,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  AppTextField(
                    label: context.t('l_Courier_comment'),
                    hint: context.t('l_Courier_comment_placeholder'),
                    controller: _comment,
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: _saveAddress,
                    onChanged: (v) => setState(() => _saveAddress = v ?? false),
                    title: Text(
                      context.t('l_Save_address_for_next'),
                      style: const TextStyle(fontSize: 15),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _Section(
              title: context.t('l_Phone'),
              child: AppTextField(
                label: context.t('l_Contact_phone'),
                hint: context.t('l_Phone_mask_placeholder'),
                controller: _phone,
                keyboardType: TextInputType.phone,
                inputFormatters: [KzPhoneInputFormatter()],
                validator: (v) => phoneValidator(context, v),
                onSubmitted: (_) => _requote(),
              ),
            ),
            const SizedBox(height: 12),
            _Section(
              title: context.t('l_Payment'),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.account_balance_wallet_outlined,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      context.t('l_Kaspi_checkout_hint'),
                      style: const TextStyle(fontSize: 14, height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _Section(
              title: context.t('l_Total'),
              child: Column(
                children: [
                  _Row(context.t('l_Dishes'), formatTenge(itemsTotal)),
                  _Row(
                    context.t('l_Delivery'),
                    _quote != null
                        ? formatTenge(_quote!.deliveryFee)
                        : (_quoting ? '…' : context.t('l_After_address')),
                  ),
                  if ((_quote?.platformFee ?? 0) > 0)
                    _Row(
                      context.t('l_Service_fee'),
                      formatTenge(_quote!.platformFee),
                    ),
                  const Divider(height: 20),
                  _Row(context.t('l_Total'), formatTenge(total), bold: true),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              context.t('l_Proceed_to_payment_disclaimer'),
              style: const TextStyle(fontSize: 13, color: AppColors.subtle),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: PrimaryButton(
          label: '${context.t('l_Place_order')} · ${formatTenge(total)}',
          loading: _submitting,
          onPressed: basket.isEmpty || closed.isNotEmpty || far.isNotEmpty
              ? null
              : _submit,
        ),
      ),
    );
  }
}

/// The server's delivery-zone refusals (stable code at the start of the
/// message, see tap-tamak docs/delivery-zone.md) as the app's own notices.
String? _deliveryZoneError(BuildContext context, ApiException e) {
  final m = e.message;
  final name = RegExp(r'"(.+)"').firstMatch(m)?.group(1) ?? '';
  final km = maxCookDistanceKm.toStringAsFixed(0);
  if (m.startsWith('DELIVERY_OUTSIDE_ZONE')) {
    return 'l_Address_outside_delivery_zone';
  }
  if (m.startsWith('COOK_TOO_FAR')) {
    return context.t('l_Cook_too_far', {'name': name, 'km': km});
  }
  if (m.startsWith('COOK_LOCATION_UNKNOWN')) {
    return context.t('l_Cook_location_unknown', {'name': name});
  }
  if (m.startsWith('DELIVERY_COORDS_REQUIRED')) {
    return 'l_Enter_delivery_address';
  }
  return null;
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => SurfaceCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: AppColors.section,
          ),
        ),
        const SizedBox(height: 12),
        child,
      ],
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value, {this.bold = false});
  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: bold ? 18 : 14.5,
      fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
      color: bold ? AppColors.section : AppColors.body,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(value, style: style),
        ],
      ),
    );
  }
}

class _SelectedAddress extends StatelessWidget {
  const _SelectedAddress({required this.address, required this.onChange});
  final GeoAddress address;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
    decoration: BoxDecoration(
      color: AppColors.success.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: AppColors.success.withValues(alpha: 0.3)),
    ),
    child: Row(
      children: [
        const Icon(Icons.check_circle_rounded, color: AppColors.success),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                address.shortLine,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                context.t('l_Address_in_delivery_zone'),
                style: const TextStyle(fontSize: 13, color: AppColors.success),
              ),
            ],
          ),
        ),
        TextButton(onPressed: onChange, child: Text(context.t('l_Change'))),
      ],
    ),
  );
}
