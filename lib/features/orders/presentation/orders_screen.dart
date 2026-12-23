import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/config/env.dart';
import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/format.dart';
import '../../../core/utils/pickers.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/common.dart';
import '../data/orders.dart';
import 'order_timeline.dart';

/// Customer orders split into Active and History, refreshed every 20 s
/// while visible (the backend has no live updates yet).
class OrdersScreen extends ConsumerStatefulWidget {
  const OrdersScreen({super.key});

  @override
  ConsumerState<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends ConsumerState<OrdersScreen>
    with WidgetsBindingObserver {
  Timer? _poll;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  void _start() {
    _poll?.cancel();
    _tick?.cancel();
    _poll = Timer.periodic(
      const Duration(seconds: 20),
      (_) => ref.invalidate(myOrdersProvider),
    );
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
  }

  void _stop() {
    _poll?.cancel();
    _tick?.cancel();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(myOrdersProvider);
      _start();
    } else if (state == AppLifecycleState.paused) {
      _stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stop();
    super.dispose();
  }

  /// Repaints payment countdowns. The server cancels expired unpaid orders;
  /// the 20 s poll brings the new status in.
  void _onTick() {
    final orders = ref.read(myOrdersProvider).value;
    if (orders == null || !orders.any((o) => o.paymentDeadline != null)) return;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final orders = ref.watch(myOrdersProvider);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(context.t('l_My_orders')),
          bottom: PillTabBar(
            tabs: [
              Tab(text: context.t('l_Active')),
              Tab(text: context.t('l_History')),
            ],
          ),
        ),
        body: AsyncValueView(
          value: orders,
          onRetry: () => ref.invalidate(myOrdersProvider),
          data: (list) => TabBarView(
            children: [
              _OrderList(
                orders: list.where((o) => o.status.isActive).toList(),
                active: true,
              ),
              _OrderList(
                orders: list.where((o) => !o.status.isActive).toList(),
                active: false,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OrderList extends ConsumerWidget {
  const _OrderList({required this.orders, required this.active});
  final List<Order> orders;
  final bool active;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return RefreshIndicator(
      onRefresh: () => ref.refresh(myOrdersProvider.future),
      child: orders.isEmpty
          ? ListView(
              children: [
                const SizedBox(height: 80),
                EmptyState(
                  icon: Icons.receipt_long_outlined,
                  title: context.t(
                    active ? 'l_No_active_orders' : 'l_Orders_empty_title',
                  ),
                  subtitle: context.t('l_Orders_empty_hint'),
                ),
              ],
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              itemCount: orders.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (_, i) => CustomerOrderCard(order: orders[i]),
            ),
    );
  }
}

class CustomerOrderCard extends ConsumerStatefulWidget {
  const CustomerOrderCard({super.key, required this.order});
  final Order order;

  @override
  ConsumerState<CustomerOrderCard> createState() => _CustomerOrderCardState();
}

class _CustomerOrderCardState extends ConsumerState<CustomerOrderCard> {
  bool _busy = false;
  bool _expanded = false;

  Order get o => widget.order;

  Future<void> _act(Future<void> Function() action, String successKey) async {
    setState(() => _busy = true);
    try {
      await action();
      ref.invalidate(myOrdersProvider);
      if (mounted) showAppSnack(context, successKey);
    } on ApiException catch (e) {
      if (mounted) {
        showAppSnack(
          context,
          e.isNetwork ? 'l_Network_error' : e.message,
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.t('l_Cancel_order_q')),
        content: Text(context.t('l_Cancel_order_hint')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(context.t('l_Keep_order')),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(context.t('l_Cancel_order')),
          ),
        ],
      ),
    );
    if (ok == true) {
      await _act(
        () => ref.read(ordersRepositoryProvider).cancel(o.id),
        'l_Order_cancelled',
      );
    }
  }

  Future<void> _dispute() async {
    final reason = await showReasonSheet(
      context,
      title: context.t('l_Reject_dishes_title'),
      hint: context.t('l_Reject_dishes_hint'),
      placeholder: context.t('l_Reject_reason_placeholder'),
      submitLabel: context.t('l_Send'),
    );
    if (reason != null) {
      await _act(
        () => ref.read(ordersRepositoryProvider).disputeDelivery(o.id, reason),
        'l_Feedback_received',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).languageCode;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                ClipOval(
                  child: SizedBox(
                    width: 40,
                    height: 40,
                    child: NetImage(
                      o.cook?.profileImageUrl,
                      icon: Icons.person,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        o.cook?.businessName ?? context.t('l_Cook'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        '№ ${o.orderNumber} · ${formatOrderDate(o.createdAt, locale)}',
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.subtle,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: StatusPill(
                context.t(o.status.labelKey),
                color: o.status.color,
              ),
            ),
            if (o.status.isActive) ...[
              const SizedBox(height: 10),
              OrderTimeline(status: o.status),
            ],
            if (o.rejectionReason != null && o.status.isFinal) ...[
              const SizedBox(height: 10),
              Text(
                '${context.t('l_Reason')}: ${o.rejectionReason}',
                style: const TextStyle(fontSize: 14, color: AppColors.body),
              ),
            ],
            if (o.receiptUnderReview) ...[
              const SizedBox(height: 12),
              _ReceiptReviewBox(),
            ] else if (o.awaitingPayment) ...[
              const SizedBox(height: 12),
              _PaymentBox(order: o),
            ],
            const SizedBox(height: 12),
            InkWell(
              onTap: () => setState(() => _expanded = !_expanded),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _expanded
                            ? context.t('l_Order_menu')
                            : o.items
                                  .map((i) => '${i.name} ×${i.quantity}')
                                  .join(', '),
                        maxLines: _expanded ? null : 1,
                        overflow: _expanded ? null : TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          color: AppColors.body,
                        ),
                      ),
                    ),
                    Icon(
                      _expanded ? Icons.expand_less : Icons.expand_more,
                      color: AppColors.subtle,
                    ),
                  ],
                ),
              ),
            ),
            if (_expanded) ...[
              for (final i in o.items)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      Expanded(child: Text('${i.name} × ${i.quantity}')),
                      Text(formatTenge(i.subtotal)),
                    ],
                  ),
                ),
              if (o.deliveryFee > 0)
                Row(
                  children: [
                    Expanded(child: Text(context.t('l_Delivery'))),
                    Text(formatTenge(o.deliveryFee)),
                  ],
                ),
              if (o.deliveryAddress.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    o.deliveryAddress,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.subtle,
                    ),
                  ),
                ),
            ],
            const Divider(height: 20),
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.t('l_Total'),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  formatTenge(o.totalAmount),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            if (o.needsDeliveryConfirmation) ...[
              const SizedBox(height: 12),
              Text(
                context.t('l_Did_you_receive'),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              PrimaryButton(
                label: context.t('l_Confirm_received'),
                loading: _busy,
                onPressed: () => _act(
                  () =>
                      ref.read(ordersRepositoryProvider).confirmDelivery(o.id),
                  'l_Thanks_for_order',
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _busy ? null : _dispute,
                child: Text(context.t('l_Report_problem')),
              ),
            ] else if (o.cancellableByCustomer) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  style: TextButton.styleFrom(foregroundColor: AppColors.error),
                  onPressed: _busy ? null : _cancel,
                  child: Text(context.t('l_Cancel_order')),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Shown once the customer attached a receipt: no timer, the CRM checks it.
class _ReceiptReviewBox extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.peachWash,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            context.t('l_Receipt_under_review'),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            context.t('l_Receipt_sent_hint'),
            style: const TextStyle(fontSize: 14, height: 1.35),
          ),
        ],
      ),
    );
  }
}

/// Kaspi transfer instructions with copy button, countdown and receipt upload.
class _PaymentBox extends ConsumerStatefulWidget {
  const _PaymentBox({required this.order});
  final Order order;

  @override
  ConsumerState<_PaymentBox> createState() => _PaymentBoxState();
}

class _PaymentBoxState extends ConsumerState<_PaymentBox> {
  bool _uploading = false;

  Order get order => widget.order;

  /// Photo from the gallery (false) or a PDF file (true); null when dismissed.
  Future<bool?> _askReceiptKind() => showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: Text(context.t('l_Receipt_from_gallery')),
            onTap: () => Navigator.pop(ctx, false),
          ),
          ListTile(
            leading: const Icon(Icons.picture_as_pdf_outlined),
            title: Text(context.t('l_Receipt_pdf_file')),
            onTap: () => Navigator.pop(ctx, true),
          ),
        ],
      ),
    ),
  );

  Future<void> _attachReceipt() async {
    final pdf = await _askReceiptKind();
    if (pdf == null) return;
    final ReceiptFile? file;
    try {
      file = pdf ? await pickReceiptPdf() : await pickReceiptPhoto();
    } on ReceiptPickException catch (e) {
      if (mounted) showAppSnack(context, e.messageKey, error: true);
      return;
    }
    if (file == null || !mounted) return;
    if (file.bytes.length > maxReceiptBytes) {
      showAppSnack(context, 'l_Receipt_max_8mb', error: true);
      return;
    }
    setState(() => _uploading = true);
    try {
      await ref.read(ordersRepositoryProvider).uploadReceipt(order.id, file);
      ref.invalidate(myOrdersProvider);
      if (mounted) showAppSnack(context, 'l_Receipt_uploaded');
    } on ApiException catch (e) {
      if (mounted) {
        showAppSnack(
          context,
          e.isNetwork ? 'l_Network_error' : e.message,
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final left =
        order.paymentDeadline?.difference(DateTime.now()) ?? paymentTimeout;
    final urgent = left.inSeconds < 60;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.peachWash,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  context.t('l_Pay_with_kaspi_title'),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: urgent ? AppColors.error : AppColors.primary,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  formatCountdown(left),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${context.t('l_Transfer_to_kaspi')} ${formatTenge(order.amountToPay)} ${context.t('l_Kaspi_payment_hint')}',
            style: const TextStyle(fontSize: 14, height: 1.35),
          ),
          const SizedBox(height: 10),
          Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () {
                Clipboard.setData(
                  ClipboardData(
                    text: Env.kaspiPaymentNumber.replaceAll(
                      RegExp(r'[^\d+]'),
                      '',
                    ),
                  ),
                );
                showAppSnack(context, 'l_Copied');
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.t('l_Payment_number'),
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppColors.subtle,
                            ),
                          ),
                          Text(
                            Env.kaspiPaymentNumber,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.copy_rounded, color: AppColors.primary),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          _CopyTile(
            label: context.t('l_Payment_amount'),
            value: formatTenge(order.amountToPay),
            copyText: order.amountToPay.round().toString(),
          ),
          const SizedBox(height: 6),
          Text(
            order.payDiscount > 0
                ? '${context.t('l_Exact_amount_discount')} ${formatTenge(order.payDiscount)}. ${context.t('l_Exact_amount_hint')}'
                : context.t('l_Exact_amount_hint'),
            style: const TextStyle(fontSize: 13, color: AppColors.subtle),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _uploading ? null : _attachReceipt,
            icon: _uploading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.upload_rounded),
            label: Text(context.t('l_Receipt_upload')),
          ),
          const SizedBox(height: 8),
          Text(
            context.t('l_Receipt_upload_hint'),
            style: const TextStyle(fontSize: 13, color: AppColors.subtle),
          ),
        ],
      ),
    );
  }
}

/// Bottom sheet asking for a free-text reason (≥ 3 characters).
Future<String?> showReasonSheet(
  BuildContext context, {
  required String title,
  required String hint,
  required String placeholder,
  required String submitLabel,
}) {
  final controller = TextEditingController();
  String? error;
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: SafeArea(
          minimum: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: 6),
              Text(
                hint,
                style: const TextStyle(fontSize: 14, color: AppColors.subtle),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                autofocus: true,
                maxLines: 3,
                decoration: InputDecoration(
                  hintText: placeholder,
                  errorText: error,
                ),
              ),
              const SizedBox(height: 14),
              PrimaryButton(
                label: submitLabel,
                onPressed: () {
                  final text = controller.text.trim();
                  if (text.length < 3) {
                    setState(() => error = ctx.t('l_Reject_reason_min_length'));
                    return;
                  }
                  Navigator.pop(ctx, text);
                },
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// White tile with a label and a value; tapping copies [copyText].
class _CopyTile extends StatelessWidget {
  const _CopyTile({
    required this.label,
    required this.value,
    required this.copyText,
  });

  final String label;
  final String value;
  final String copyText;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          Clipboard.setData(ClipboardData(text: copyText));
          showAppSnack(context, 'l_Copied');
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.subtle,
                      ),
                    ),
                    Text(
                      value,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.copy_rounded, color: AppColors.primary),
            ],
          ),
        ),
      ),
    );
  }
}
