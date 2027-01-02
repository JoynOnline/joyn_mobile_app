import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import '../database/database_helper.dart';
import 'api_service.dart';
import 'file_upload_service.dart';
import 'toast_service.dart';

enum OrderKind {
  sale('pending_sale_edits'),
  purchase('pending_purchase_edits');

  const OrderKind(this.storageKey);
  final String storageKey;
}

class SyncService {
  static const String _keyLastSync = 'last_sync_timestamp';
  static const String _keyPendingMutations = 'pending_offline_mutations';

  static SyncService? _instance;
  static SharedPreferences? _prefs;
  final _sendingEdits = <(OrderKind, String)>{};

  SyncService._();

  static Future<SyncService> getInstance() async {
    _instance ??= SyncService._();
    _prefs ??= await SharedPreferences.getInstance();
    return _instance!;
  }

  /// Get the last recorded sync ISO timestamp
  String? getLastSyncTimestamp() {
    return _prefs?.getString(_keyLastSync);
  }

  /// Set the last recorded sync ISO timestamp
  Future<void> setLastSyncTimestamp(String isoString) async {
    await _prefs?.setString(_keyLastSync, isoString);
  }

  /// Queue an offline mutation locally until network connection is restored
  Future<void> queueMutation({
    required String collection, // 'items', 'parties', 'salesOrders', etc.
    required Map<String, dynamic> data,
  }) async {
    try {
      final raw = _prefs?.getString(_keyPendingMutations);
      Map<String, dynamic> pending = {};
      if (raw != null && raw.isNotEmpty) {
        pending = jsonDecode(raw) as Map<String, dynamic>;
      }

      final list = List<Map<String, dynamic>>.from(pending[collection] ?? []);
      // Remove existing item with same id if any, to avoid duplicate queued mutations
      final entityId = data['id'];
      if (entityId != null) {
        list.removeWhere((item) => item['id'] == entityId);
      }
      data['updatedAt'] ??= DateTime.now().toUtc().toIso8601String();
      list.add(data);
      pending[collection] = list;

      await _prefs?.setString(_keyPendingMutations, jsonEncode(pending));
      debugPrint('SyncService: Queued offline mutation for $collection ($entityId)');
    } catch (e) {
      debugPrint('SyncService Queue Error: $e');
    }
  }

  /// Retrieve all pending offline mutations
  Map<String, dynamic> getPendingMutations() {
    final raw = _prefs?.getString(_keyPendingMutations);
    if (raw == null || raw.isEmpty) {
      return {
        'items': [],
        'parties': [],
        'salesOrders': [],
        'purchaseOrders': [],
        'payments': [],
        'expenses': [],
        'locations': []
      };
    }
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  /// Clear pending offline mutations after successful push
  Future<void> clearPendingMutations() async {
    await _prefs?.remove(_keyPendingMutations);
  }

  // Edits use the order endpoints so inventory is reconciled against the old order.
  Map<String, dynamic> _edits(OrderKind kind) => jsonDecode(
    _prefs?.getString(kind.storageKey) ?? '{}',
  ) as Map<String, dynamic>;

  Set<String> get pendingSaleEditIds => _edits(OrderKind.sale).keys.toSet();
  Set<String> get pendingPurchaseEditIds => _edits(OrderKind.purchase).keys.toSet();

  Future<bool> syncOrderEdit(OrderKind kind, Map<String, dynamic> payload) async {
    final id = payload['id'] as String;
    final edits = _edits(kind);
    edits[id] = payload;
    if (!await _prefs!.setString(kind.storageKey, jsonEncode(edits))) {
      throw StateError('Could not persist the pending ${kind.name} edit');
    }
    return _pushEdit(kind, id);
  }

  Future<void> discardOrderEdit(OrderKind kind, String id) async {
    final edits = _edits(kind);
    if (edits.remove(id) != null) {
      await _prefs!.setString(kind.storageKey, jsonEncode(edits));
    }
  }

  Future<bool> _pushEdit(OrderKind kind, String id) async {
    final key = (kind, id);
    if (!_sendingEdits.add(key)) return false;
    try {
      final edit = _edits(kind)[id] as Map<String, dynamic>?;
      if (edit == null) return true;
      final businessId = edit['businessId'] as String?;
      final sale = kind == OrderKind.sale;
      var result = sale
          ? await ApiService.updateSaleOrder(id, edit, businessId)
          : await ApiService.updatePurchaseOrder(id, edit, businessId);
      if (result['notFound'] == true && _edits(kind).containsKey(id)) {
        result = sale
            ? await ApiService.createSaleOrder(edit, businessId)
            : await ApiService.createPurchaseOrder(edit, businessId);
      }
      if (result['success'] != true) return false;
      // A newer edit may have arrived while this request was in flight.
      if (jsonEncode(_edits(kind)[id]) == jsonEncode(edit)) {
        await discardOrderEdit(kind, id);
      }
      return !_edits(kind).containsKey(id);
    } finally {
      _sendingEdits.remove(key);
    }
  }

  /// Perform two-way delta synchronization (Push then Pull)
  Future<Map<String, dynamic>> performFullSync({String? businessId}) async {
    debugPrint('SyncService: Starting two-way delta sync...');
    final pending = getPendingMutations();

    final hasPendingMutations = (pending['items'] as List?)?.isNotEmpty == true ||
        (pending['parties'] as List?)?.isNotEmpty == true ||
        (pending['salesOrders'] as List?)?.isNotEmpty == true ||
        (pending['purchaseOrders'] as List?)?.isNotEmpty == true ||
        (pending['payments'] as List?)?.isNotEmpty == true ||
        (pending['expenses'] as List?)?.isNotEmpty == true ||
        (pending['locations'] as List?)?.isNotEmpty == true;

    Map<String, dynamic> pushStats = {};

    // 1. Push pending offline mutations if any exist
    if (hasPendingMutations) {
      debugPrint('SyncService: Pushing pending offline mutations to cloud...');
      final pushRes = await ApiService.pushDeltaSync(
        mutations: pending,
        businessId: businessId,
      );

      if (pushRes['success'] == true) {
        await clearPendingMutations();
        // Deletes refused because items still use the location: tell the user why.
        final conflicts = pushRes['locationConflicts'] as List? ?? [];
        if (conflicts.isNotEmpty) {
          ToastService.show(
            conflicts.map((c) => c['message']).join('\n'),
            duration: const Duration(seconds: 6),
          );
        }
        pushStats = pushRes['stats'] ?? pushRes['processed'] ?? {};
        debugPrint('SyncService: Push completed successfully. Stats: $pushStats');
      } else {
        debugPrint('SyncService: Push failed: ${pushRes['message']}');
        return {
          'success': false,
          'message': 'Failed to push mutations: ${pushRes['message']}',
          'phase': 'push'
        };
      }
    }

    // Offline sales are on the server now, so their files can follow.
    unawaited(FileUploadService.flush());

    var pendingEdits = false;
    for (final kind in OrderKind.values) {
      for (final entry in _edits(kind).entries) {
        if (businessId != null && entry.value['businessId'] != businessId) continue;
        if (!await _pushEdit(kind, entry.key)) pendingEdits = true;
      }
    }
    if (pendingEdits) {
      return {
        'success': false,
        'message': 'Order edits are still pending sync.',
        'phase': 'push',
      };
    }

    // 2. Pull incremental updates since last sync timestamp
    final lastSync = getLastSyncTimestamp();
    debugPrint('SyncService: Pulling updates from server since: $lastSync...');
    final pullRes = await ApiService.pullDeltaSync(
      since: lastSync,
      businessId: businessId,
    );

    if (pullRes['success'] == true) {
      final serverTimestamp = pullRes['serverTimestamp'] as String?;
      final delta = pullRes['delta'] as Map<String, dynamic>? ?? {};

      // Reconcile pulled delta into local SQLite database
      await _applyDeltaToLocalDb(delta);

      if (serverTimestamp != null) {
        await setLastSyncTimestamp(serverTimestamp);
      }
      debugPrint('SyncService: Pull & local SQLite reconciliation completed. Server timestamp: $serverTimestamp');
      return {
        'success': true,
        'pushed': pushStats,
        'delta': delta,
        'syncTimestamp': serverTimestamp,
      };
    } else {
      debugPrint('SyncService: Pull failed: ${pullRes['message']}');
      return {
        'success': false,
        'message': 'Failed to pull updates: ${pullRes['message']}',
        'phase': 'pull'
      };
    }
  }

  /// Trigger enterprise cloud backup creation
  Future<Map<String, dynamic>> createCloudBackup({
    String? backupName,
    String? deviceName,
    String? businessId,
  }) async {
    return await ApiService.createCloudBackup(
      backupName: backupName,
      deviceName: deviceName ?? 'JOYN Mobile Client',
      businessId: businessId,
    );
  }

  /// List all backups stored in cloud
  Future<List<dynamic>> listCloudBackups({String? businessId}) async {
    final res = await ApiService.listCloudBackups(businessId: businessId);
    if (res['success'] == true && res['backups'] is List) {
      return res['backups'] as List<dynamic>;
    }
    return [];
  }

  /// Restore business data from a cloud backup snapshot
  Future<Map<String, dynamic>> restoreCloudBackup({
    required String backupId,
    String? businessId,
  }) async {
    return await ApiService.restoreCloudBackup(
      backupId: backupId,
      businessId: businessId,
    );
  }

  /// Delete a cloud backup snapshot
  Future<Map<String, dynamic>> deleteCloudBackup({
    required String backupId,
    String? businessId,
  }) async {
    return await ApiService.deleteCloudBackup(
      backupId: backupId,
      businessId: businessId,
    );
  }

  /// Reconcile pulled delta into local SQLite database
  Future<void> _applyDeltaToLocalDb(Map<String, dynamic> delta) async {
    try {
      final db = await DatabaseHelper().database;
      final batch = db.batch();

      // The rows below are replaced whole, and the server does not send photos.
      Future<Map<String, String>> photosOf(String table) async => {
        for (final row in await db.query(table, columns: ['id', 'photoPath']))
          row['id'].toString(): row['photoPath'] as String? ?? '',
      };
      final itemPhotos = await photosOf('items');
      final partyPhotos = await photosOf('parties');

      // 1. Items
      final items = (delta['items'] as List?) ?? [];
      for (final i in items) {
        final id = i['id']?.toString() ?? '';
        if (id.isEmpty) continue;
        if (i['isDeleted'] == true || i['isDeleted'] == 1) {
          batch.delete('items', where: 'id = ?', whereArgs: [id]);
        } else {
          final name = (i['name'] ?? '').toString();
          if (name.trim().isNotEmpty) {
            // Remove any stale local row with same name & different ID to prevent duplicates
            batch.delete(
              'items',
              where: 'LOWER(TRIM(name)) = LOWER(TRIM(?)) AND id != ?',
              whereArgs: [name, id],
            );
          }
          batch.insert('items', {
            'id': id,
            'name': name,
            'qty': (i['stock'] as num?)?.toInt() ?? 0,
            'sku': i['sku']?.toString() ?? '',
            'barcode': i['barcode']?.toString() ?? '',
            'barcodeMode': i['barcodeMode']?.toString() ?? 'same',
            'unit': i['unit'] ?? 'Pcs',
            'category': i['category'] ?? 'General',
            'hsnSac': i['hsnSac']?.toString() ?? '',
            'location': i['location']?.toString() ?? '',
            'photoPath': itemPhotos[id] ?? '',
            'purchasePrice': (i['purchasePrice'] as num?)?.toDouble() ?? 0,
            'sellingPrice': (i['sellingPrice'] as num?)?.toDouble() ?? 0,
            'salePriceTaxMode': i['salePriceTaxMode']?.toString() ?? 'withoutTax',
            'purchasePriceTaxMode': i['purchasePriceTaxMode']?.toString() ?? 'withoutTax',
            'taxRateLabel': i['taxRateLabel']?.toString() ?? 'None',
            'taxRatePercent': (i['taxRatePercent'] as num?)?.toDouble() ?? 0,
            'stock': (i['stock'] as num?)?.toInt() ?? 0,
            'itemNumber': (i['itemNumber'] as num?)?.toInt(),
            'itemCode': i['itemCode']?.toString(),
            'createdAt': i['updatedAt']?.toString() ?? DateTime.now().toIso8601String(),
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        }
      }

      // 2. Parties
      final parties = (delta['parties'] as List?) ?? [];
      for (final p in parties) {
        final id = p['id']?.toString() ?? '';
        if (id.isEmpty) continue;
        if (p['isDeleted'] == true || p['isDeleted'] == 1) {
          batch.delete('parties', where: 'id = ?', whereArgs: [id]);
        } else {
          batch.insert('parties', {
            'id': id,
            'name': p['name'] ?? '',
            'category': p['category'] ?? 'General',
            'contactNumber': p['contactNumber'] ?? '',
            'email': p['email'] ?? '',
            'address': p['address'] ?? '',
            'city': p['city'] ?? '',
            'photoPath': partyPhotos[id] ?? '',
            'partyType': p['partyType'] ?? 'customer',
            'openingBalance': (p['openingBalance'] as num?)?.toDouble() ?? 0,
            'balanceType': p['balanceType'] ?? 'toReceive',
            'creditLimit': (p['creditLimit'] as num?)?.toDouble(),
            'createdAt': p['updatedAt']?.toString() ?? DateTime.now().toIso8601String(),
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        }
      }

      // 3. Sales Orders
      final sales = (delta['salesOrders'] as List?) ?? [];
      final pendingEdits = pendingSaleEditIds;
      for (final s in sales) {
        final id = s['id']?.toString() ?? '';
        if (id.isEmpty || pendingEdits.contains(id)) continue;
        if (s['isDeleted'] == true || s['isDeleted'] == 1) {
          batch.delete('sales_orders', where: 'id = ?', whereArgs: [id]);
        } else {
          final itemsRaw = s['items'];
          final itemsJson = itemsRaw is String ? itemsRaw : jsonEncode(itemsRaw ?? []);
          batch.insert('sales_orders', {
            'id': id,
            'invoiceNo': (s['invoiceNo'] as num?)?.toInt() ?? 0,
            'date': s['date']?.toString() ?? '',
            'paymentMode': s['paymentMode']?.toString() ?? 'Cash',
            'partyId': s['partyId']?.toString() ?? '',
            'customerName': s['customerName']?.toString() ?? '',
            'items': itemsJson,
            'totalAmount': (s['totalAmount'] as num?)?.toDouble() ?? 0,
            'receivedAmount': (s['receivedAmount'] as num?)?.toDouble() ?? 0,
            'paymentType': s['paymentType']?.toString() ?? 'Cash',
            'createdAt': s['updatedAt']?.toString() ?? DateTime.now().toIso8601String(),
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        }
      }

      // 4. Purchase Orders
      final purchases = (delta['purchaseOrders'] as List?) ?? [];
      final pendingPurchases = pendingPurchaseEditIds;
      for (final po in purchases) {
        final id = po['id']?.toString() ?? '';
        if (id.isEmpty || pendingPurchases.contains(id)) continue;
        if (po['isDeleted'] == true || po['isDeleted'] == 1) {
          batch.delete('purchase_orders', where: 'id = ?', whereArgs: [id]);
        } else {
          final itemsRaw = po['items'];
          final itemsJson = itemsRaw is String ? itemsRaw : jsonEncode(itemsRaw ?? []);
          batch.insert('purchase_orders', {
            'id': id,
            'orderNo': (po['orderNo'] as num?)?.toInt() ?? 0,
            'date': po['date']?.toString() ?? '',
            'partyName': po['partyName']?.toString() ?? '',
            'items': itemsJson,
            'totalAmount': (po['totalAmount'] as num?)?.toDouble() ?? 0,
            'createdAt': po['updatedAt']?.toString() ?? DateTime.now().toIso8601String(),
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        }
      }

      // 5. Payments
      final payments = (delta['payments'] as List?) ?? [];
      for (final pay in payments) {
        final id = pay['id']?.toString() ?? '';
        if (id.isEmpty) continue;
        if (pay['isDeleted'] == true || pay['isDeleted'] == 1) {
          batch.delete('payments', where: 'id = ?', whereArgs: [id]);
        } else {
          batch.insert('payments', {
            'id': id,
            'receiptNo': (pay['receiptNo'] as num?)?.toInt() ?? 0,
            'date': pay['date']?.toString() ?? '',
            'partyId': pay['partyId']?.toString() ?? '',
            'partyName': pay['partyName']?.toString() ?? '',
            'receivedAmount': (pay['receivedAmount'] as num?)?.toDouble() ?? 0,
            'paymentType': pay['paymentType']?.toString() ?? 'Cash',
            'isPaymentOut': (pay['isPaymentOut'] == true || pay['isPaymentOut'] == 1) ? 1 : 0,
            'createdAt': pay['updatedAt']?.toString() ?? DateTime.now().toIso8601String(),
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        }
      }

      await batch.commit(noResult: true);
      debugPrint('SyncService: Successfully reconciled delta into local SQLite database.');
    } catch (e) {
      debugPrint('SyncService SQLite reconciliation error: $e');
    }
  }
}

