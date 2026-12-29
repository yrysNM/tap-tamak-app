import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show Color;

import '../../../core/api/api_client.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/json.dart';
import '../../../core/utils/pickers.dart' show ReceiptFile;
import '../../auth/application/auth_controller.dart';
import '../../cooks/data/cook_models.dart';

enum OrderStatus {
  pending,
  awaitingPayment,
  awaitingCookAcceptance,
  confirmed,
  cooking,
  ready,
  courierNearby,
  onTheWay,
  delivered,
  completed,
  cancelled,
  rejected,
}

OrderStatus parseOrderStatus(Object? v) => switch ('$v'.toUpperCase()) {
  'AWAITING_PAYMENT' => OrderStatus.awaitingPayment,
  'AWAITING_COOK_ACCEPTANCE' => OrderStatus.awaitingCookAcceptance,
  'CONFIRMED' => OrderStatus.confirmed,
  'COOKING' || 'PREPARING' => OrderStatus.cooking,
  'READY' => OrderStatus.ready,
  'COURIER_NEARBY' => OrderStatus.courierNearby,
  'ON_THE_WAY' => OrderStatus.onTheWay,
  'DELIVERED' => OrderStatus.delivered,
  'COMPLETED' => OrderStatus.completed,
  'CANCELLED' => OrderStatus.cancelled,
  'REJECTED' => OrderStatus.rejected,
  _ => OrderStatus.pending,
};

String orderStatusToApi(OrderStatus s) => switch (s) {
  OrderStatus.pending => 'PENDING',
  OrderStatus.awaitingPayment => 'AWAITING_PAYMENT',
  OrderStatus.awaitingCookAcceptance => 'AWAITING_COOK_ACCEPTANCE',
  OrderStatus.confirmed => 'CONFIRMED',
  OrderStatus.cooking => 'COOKING',
  OrderStatus.ready => 'READY',
  OrderStatus.courierNearby => 'COURIER_NEARBY',
  OrderStatus.onTheWay => 'ON_THE_WAY',
  OrderStatus.delivered => 'DELIVERED',
  OrderStatus.completed => 'COMPLETED',
  OrderStatus.cancelled => 'CANCELLED',
  OrderStatus.rejected => 'REJECTED',
};

extension OrderStatusX on OrderStatus {
  String get labelKey => switch (this) {
    OrderStatus.pending => 'l_Order_status_pending',
    OrderStatus.awaitingPayment => 'l_Order_status_awaiting_payment',
    OrderStatus.awaitingCookAcceptance => 'l_Order_status_awaiting_cook',
    OrderStatus.confirmed => 'l_Order_status_confirmed',
    OrderStatus.cooking => 'l_Order_status_cooking',
    OrderStatus.ready => 'l_Order_status_ready',
    OrderStatus.courierNearby => 'l_Order_status_courier_nearby',
    OrderStatus.onTheWay => 'l_Order_status_on_the_way',
    OrderStatus.delivered ||
    OrderStatus.completed => 'l_Order_status_delivered',
    OrderStatus.cancelled => 'l_Order_status_cancelled',
    OrderStatus.rejected => 'l_Order_status_rejected',
  };

  Color get color => switch (this) {
    OrderStatus.cancelled || OrderStatus.rejected => AppColors.error,
    OrderStatus.delivered ||
    OrderStatus.completed ||
    OrderStatus.confirmed => AppColors.success,
    OrderStatus.ready ||
    OrderStatus.courierNearby ||
    OrderStatus.onTheWay => AppColors.section,
    _ => AppColors.warning,
  };

  /// CONFIRMED means the customer confirmed receipt of a delivered order.
  bool get isFinal =>
      this == OrderStatus.confirmed ||
      this == OrderStatus.completed ||
      this == OrderStatus.cancelled ||
      this == OrderStatus.rejected;

  /// Active orders also include DELIVERED until the customer confirms it.
  bool get isActive => !isFinal;

  /// Step index on the progress timeline (0..4), or -1 for cancelled.
  int get step => switch (this) {
    OrderStatus.pending || OrderStatus.awaitingPayment => 0,
    OrderStatus.awaitingCookAcceptance => 1,
    OrderStatus.cooking => 2,
    OrderStatus.ready || OrderStatus.courierNearby || OrderStatus.onTheWay => 3,
    OrderStatus.delivered ||
    OrderStatus.completed ||
    OrderStatus.confirmed => 4,
    OrderStatus.cancelled || OrderStatus.rejected => -1,
  };
}

/// Fallback payment window for servers that don't send `paymentDeadlineAt`.
/// The server cancels unpaid orders itself; the app only shows the countdown.
const paymentTimeout = Duration(minutes: 15);

/// Cook has 10 minutes to accept a paid order.
const cookAcceptanceTimeout = Duration(minutes: 10);

class OrderLine {
  const OrderLine({
    required this.id,
    required this.name,
    required this.quantity,
    required this.price,
    this.imageUrl,
  });
  final String id;
  final String name;
  final int quantity;
  final double price;
  final String? imageUrl;

  double get subtotal => price * quantity;

  factory OrderLine.fromJson(Map<String, dynamic> j) {
    final dish = asMap(j['dish']);
    return OrderLine(
      id: asString(j['id']),
      name: asStringOrNull(dish['name']) ?? asString(j['name']),
      quantity: asInt(j['quantity'], 1),
      price: asDouble(j['price'] ?? j['unitPrice'] ?? dish['price']),
      imageUrl: asStringOrNull(dish['imageUrl']),
    );
  }
}

class Order {
  const Order({
    required this.id,
    required this.orderNumber,
    required this.status,
    required this.paymentCompleted,
    required this.totalAmount,
    this.payAmount,
    required this.deliveryFee,
    required this.deliveryAddress,
    required this.items,
    this.cook,
    this.contactPhone,
    this.commission,
    this.cookPayout,
    this.createdAt,
    this.updatedAt,
    this.estimatedMinutes,
    this.rejectionReason,
    this.hasReceipt = false,
    this.serverPaymentDeadline,
  });

  final String id;
  final String orderNumber;
  final OrderStatus status;
  final bool paymentCompleted;
  final double totalAmount;

  /// Exact amount to transfer (total minus a small discount that keeps it unique); null from older servers.
  final double? payAmount;
  final double deliveryFee;
  final String deliveryAddress;
  final List<OrderLine> items;
  final CookSummary? cook;
  final String? contactPhone;
  final double? commission;
  final double? cookPayout;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final int? estimatedMinutes;
  final String? rejectionReason;
  final bool hasReceipt;
  final DateTime? serverPaymentDeadline;

  bool get awaitingPayment =>
      status == OrderStatus.awaitingPayment && !paymentCompleted;
  /// Receipt attached: the payment window stops and the CRM reviews it.
  bool get receiptUnderReview => awaitingPayment && hasReceipt;
  bool get cancellableByCustomer =>
      status == OrderStatus.pending || (awaitingPayment && !hasReceipt);
  bool get needsDeliveryConfirmation => status == OrderStatus.delivered;

  double get itemsTotal => items.fold(0, (s, i) => s + i.subtotal);

  double get amountToPay => payAmount ?? totalAmount;
  double get payDiscount => totalAmount - amountToPay;

  DateTime? get paymentDeadline => hasReceipt
      ? null
      : serverPaymentDeadline ?? createdAt?.add(paymentTimeout);
  DateTime? get acceptanceDeadline =>
      (updatedAt ?? createdAt)?.add(cookAcceptanceTimeout);

  factory Order.fromJson(Map<String, dynamic> j) {
    final cook = j['cook'];
    return Order(
      id: asString(j['id']),
      orderNumber: asStringOrNull(j['orderNumber']) ?? asString(j['id']),
      status: parseOrderStatus(j['status']),
      paymentCompleted: '${j['paymentStatus']}'.toUpperCase() == 'COMPLETED',
      totalAmount: asDouble(j['totalAmount'] ?? j['itemsTotal']),
      payAmount: asDoubleOrNull(j['payAmount']),
      deliveryFee: asDouble(j['deliveryFee']),
      deliveryAddress: asString(j['deliveryAddress']),
      items: asMapList(j['items']).map(OrderLine.fromJson).toList(),
      cook: cook is Map && cook['id'] != null
          ? CookSummary.fromJson(asMap(cook))
          : null,
      contactPhone: asStringOrNull(j['contactPhone']),
      commission: asDoubleOrNull(j['commission'] ?? j['platformFee']),
      cookPayout: asDoubleOrNull(j['cookPayout']),
      createdAt: DateTime.tryParse(asString(j['createdAt'])),
      updatedAt: DateTime.tryParse(asString(j['updatedAt'])),
      estimatedMinutes: j['estimatedMinutes'] != null
          ? asInt(j['estimatedMinutes'])
          : (j['preparationTimeMin'] != null
                ? asInt(j['preparationTimeMin'])
                : null),
      rejectionReason: asStringOrNull(j['rejectionReason']),
      hasReceipt: asStringOrNull(j['paymentReceiptPath']) != null,
      serverPaymentDeadline: DateTime.tryParse(
        asString(j['paymentDeadlineAt']),
      ),
    );
  }
}

class CheckoutPayload {
  const CheckoutPayload({
    required this.addressLine,
    required this.contactPhone,
    this.city,
    this.entrance,
    this.intercom,
    this.floor,
    this.apartment,
    this.courierComment,
    this.saveAddress = false,
    this.latitude,
    this.longitude,
  });

  final String addressLine;
  final String contactPhone;
  final String? city;
  final String? entrance;
  final String? intercom;
  final String? floor;
  final String? apartment;
  final String? courierComment;
  final bool saveAddress;

  /// Delivery point; the server checks the delivery districts and the
  /// distance to each cook with it. Only send to a server that accepts it.
  final double? latitude;
  final double? longitude;

  Map<String, dynamic> toJson() {
    String? clean(String? s) =>
        (s == null || s.trim().isEmpty) ? null : s.trim();
    return {
      'addressLine': addressLine.trim(),
      'contactPhone': contactPhone,
      if (clean(city) != null) 'city': clean(city),
      if (clean(entrance) != null) 'entrance': clean(entrance),
      if (clean(intercom) != null) 'intercom': clean(intercom),
      if (clean(floor) != null) 'floor': clean(floor),
      if (clean(apartment) != null) 'apartment': clean(apartment),
      if (clean(courierComment) != null)
        'courierComment': clean(courierComment),
      'saveAddress': saveAddress,
      'discountAmount': 0,
      if (latitude != null && longitude != null) ...{
        'deliveryLatitude': latitude,
        'deliveryLongitude': longitude,
      },
    };
  }
}

class OrderQuote {
  const OrderQuote({
    required this.itemsTotal,
    required this.deliveryFee,
    required this.platformFee,
    required this.discount,
    required this.total,
  });
  final double itemsTotal;
  final double deliveryFee;
  final double platformFee;
  final double discount;
  final double total;

  factory OrderQuote.fromJson(Map<String, dynamic> j) => OrderQuote(
    itemsTotal: asDouble(j['itemsTotal']),
    deliveryFee: asDouble(j['deliveryFee']),
    platformFee: asDouble(j['platformFee']),
    discount: asDouble(j['discountAmount']),
    total: asDouble(j['totalAmount']),
  );
}

class OrdersRepository {
  OrdersRepository(this._api, {this.asCustomer = false});
  final ApiClient _api;

  /// Set for a cook in client mode: without it the server answers a cook with
  /// their kitchen orders. Not sent for customers, who only have their own.
  final bool asCustomer;

  Future<List<Order>> list({String? status, int limit = 50}) async {
    final data = await _api.get<Object?>(
      '/orders',
      query: {
        'page': 1,
        'limit': limit,
        'status': status,
        'as': asCustomer ? 'customer' : null,
      },
    );
    final raw = data is Map ? (data['items'] ?? data['data']) : data;
    final orders = asMapList(raw).map(Order.fromJson).toList()
      ..sort(
        (a, b) =>
            (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)),
      );
    return orders;
  }

  Future<Order> get(String id) async => Order.fromJson(
    await _api.get<Map<String, dynamic>>('/orders/${Uri.encodeComponent(id)}'),
  );

  Future<OrderQuote> prepare(CheckoutPayload p) async => OrderQuote.fromJson(
    await _api.post<Map<String, dynamic>>('/orders/prepare', body: p.toJson()),
  );

  /// Returns the created order ids (one per cook).
  Future<List<String>> create(CheckoutPayload p) async {
    final data = await _api.post<Map<String, dynamic>>(
      '/orders',
      body: p.toJson(),
    );
    final ids = asStringList(data['orderIds']);
    return ids.isNotEmpty ? ids : [asString(data['orderId'])];
  }

  Future<void> cancel(String id, {String? reason}) => _api.post<Object?>(
    '/orders/${Uri.encodeComponent(id)}/cancel',
    body: {'reason': ?reason},
  );

  /// Kaspi transfer receipt (photo or PDF); stops the server payment window.
  Future<void> uploadReceipt(String id, ReceiptFile file) =>
      _api.upload<Object?>(
        '/orders/${Uri.encodeComponent(id)}/payment-receipt',
        FormData.fromMap({
          'receipt': MultipartFile.fromBytes(
            file.bytes,
            filename: file.name,
            contentType: DioMediaType.parse(file.mime),
          ),
        }),
      );

  Future<void> confirmDelivery(String id) =>
      _api.post<Object?>('/orders/${Uri.encodeComponent(id)}/delivery/accept');

  Future<void> disputeDelivery(String id, String reason) => _api.post<Object?>(
    '/orders/${Uri.encodeComponent(id)}/delivery/reject',
    body: {'reason': reason},
  );
}

final ordersRepositoryProvider = Provider(
  (ref) => OrdersRepository(
    ref.watch(apiClientProvider),
    asCustomer: ref.watch(authControllerProvider.select((s) => s.isCook)),
  ),
);

final myOrdersProvider = FutureProvider.autoDispose<List<Order>>(
  (ref) => ref.watch(ordersRepositoryProvider).list(),
);
