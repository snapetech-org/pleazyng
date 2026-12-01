import 'package:flutter_inapp_purchase/flutter_inapp_purchase.dart';

import 'lifetime_account_client.dart';

/// Amazon Fire OS bridge for the lifetime unlock.
///
/// The Android store provider is selected at build time with
/// `openiapStore=amazon`; the same Dart API then talks to Amazon Appstore IAP.
class AmazonSupporterStore {
  AmazonSupporterStore({FlutterInappPurchase? iap}) : _iap = iap ?? FlutterInappPurchase.instance;

  final FlutterInappPurchase _iap;
  Future<bool>? _connection;

  Stream<Purchase> get purchases => _iap.purchaseUpdatedListener;

  Stream<PurchaseError> get purchaseErrors => _iap.purchaseErrorListener;

  Future<bool> initialize() async {
    final connection = _connection ??= _initialize();
    try {
      return await connection;
    } catch (_) {
      if (identical(_connection, connection)) _connection = null;
      rethrow;
    }
  }

  Future<bool> _initialize() async {
    final connected = await _iap.initConnection();
    if (!connected) throw StateError('Amazon Appstore billing is unavailable');
    return true;
  }

  Future<List<Product>> queryProducts(Set<String> productIds) async {
    await initialize();
    return _iap.fetchProducts<Product>(skus: productIds.toList(), type: ProductQueryType.InApp);
  }

  Future<void> purchase(String productId) async {
    await initialize();
    await _iap.requestPurchase(
      RequestPurchaseProps.inApp((apple: null, google: RequestPurchaseAndroidProps(skus: [productId]))),
    );
  }

  Future<void> syncForRestore() async {
    await initialize();
    await _iap.restorePurchases();
  }

  Future<List<Purchase>> queryHistory() async {
    await initialize();
    return _iap.getAvailablePurchases();
  }

  static LifetimeStoreProof? lifetimeAccountProof(Purchase purchase) {
    if (purchase is! PurchaseAndroid || purchase.storeId != 'amazon') return null;
    final receipt = purchase.purchaseToken ?? purchase.transactionId;
    final user = purchase.userIdAmazon;
    return receipt != null && user != null ? (receipt: receipt, aux: user) : null;
  }

  Future<void> finish(Purchase purchase, {bool consumable = false}) async {
    await _iap.finishTransaction(purchase: purchase, isConsumable: consumable);
  }

  Future<void> dispose() async {
    if (_connection == null) return;
    await _iap.endConnection();
  }
}
