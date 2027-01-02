import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import '../../../core/database/database_helper.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/file_upload_service.dart';
import '../../../core/services/sync_service.dart';
import '../../../core/services/transaction_change_bus.dart';
import '../../../core/services/toast_service.dart';
import 'package:joyn/features/orders/models/sales_models.dart';

/// A location could not be saved; [message] says why.
class LocationSaveException implements Exception {
  final String message;
  const LocationSaveException(this.message);

  @override
  String toString() => message;
}

class SalesRepository {
  final DatabaseHelper _dbHelper = DatabaseHelper();

  static bool _migrated = false;

  Future<Set<String>> _getPendingDeletes(String key) async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(key) ?? const <String>[]).toSet();
  }

  Future<void> _addPendingDelete(String key, String id) async {
    if (id.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final current = (prefs.getStringList(key) ?? const <String>[]).toSet();
    current.add(id);
    await prefs.setStringList(key, current.toList());
  }

  Future<void> _removePendingDelete(String key, String id) async {
    if (id.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final current = (prefs.getStringList(key) ?? const <String>[]).toSet();
    if (current.remove(id)) {
      await prefs.setStringList(key, current.toList());
    }
  }

  Future<Database> _readyDb() async {
    final db = await _dbHelper.database;
    if (_migrated) return db;

    Future<void> tryAlter(String sql) async {
      try {
        await db.execute(sql);
      } catch (_) {}
    }

    await tryAlter(
      "ALTER TABLE parties ADD COLUMN openingBalance REAL DEFAULT 0",
    );
    await tryAlter(
      "ALTER TABLE parties ADD COLUMN balanceType TEXT DEFAULT 'toReceive'",
    );
    await tryAlter("ALTER TABLE parties ADD COLUMN creditLimit REAL");
    await tryAlter("ALTER TABLE parties ADD COLUMN city TEXT DEFAULT ''");
    await tryAlter(
      "ALTER TABLE parties ADD COLUMN partyType TEXT DEFAULT 'customer'",
    );
    await tryAlter(
      "ALTER TABLE parties ADD COLUMN priorityLevel TEXT DEFAULT 'medium'",
    );
    await tryAlter("ALTER TABLE parties ADD COLUMN photoPath TEXT DEFAULT ''");
    await tryAlter("ALTER TABLE parties ADD COLUMN avatarIndex INTEGER");

    await tryAlter("ALTER TABLE items ADD COLUMN qty INTEGER DEFAULT 0");
    await tryAlter("ALTER TABLE items ADD COLUMN hsnSac TEXT DEFAULT ''");
    await tryAlter("ALTER TABLE items ADD COLUMN location TEXT DEFAULT ''");
    await tryAlter(
      "ALTER TABLE items ADD COLUMN barcodeMode TEXT DEFAULT 'same'",
    );
    await tryAlter(
      "ALTER TABLE items ADD COLUMN salePriceTaxMode TEXT DEFAULT 'withoutTax'",
    );
    await tryAlter(
      "ALTER TABLE items ADD COLUMN discountOnSalePrice REAL DEFAULT 0",
    );
    await tryAlter(
      "ALTER TABLE items ADD COLUMN discountType TEXT DEFAULT 'percentage'",
    );
    await tryAlter(
      "ALTER TABLE items ADD COLUMN purchasePriceTaxMode TEXT DEFAULT 'withoutTax'",
    );
    await tryAlter(
      "ALTER TABLE items ADD COLUMN taxRateLabel TEXT DEFAULT 'None'",
    );
    await tryAlter(
      "ALTER TABLE items ADD COLUMN taxRatePercent REAL DEFAULT 0",
    );

    await tryAlter(
      "ALTER TABLE sales_orders ADD COLUMN partyId TEXT DEFAULT ''",
    );
    await tryAlter(
      "ALTER TABLE sales_orders ADD COLUMN receivedAmount REAL DEFAULT 0",
    );
    await tryAlter(
      "ALTER TABLE sales_orders ADD COLUMN paymentType TEXT DEFAULT 'Cash'",
    );
    await tryAlter(
      "ALTER TABLE sales_orders ADD COLUMN stateOfSupply TEXT DEFAULT ''",
    );
    await tryAlter(
      "ALTER TABLE sales_orders ADD COLUMN description TEXT DEFAULT ''",
    );
    await tryAlter(
      "ALTER TABLE sales_orders ADD COLUMN termsAndConditions TEXT DEFAULT ''",
    );

    // ✅ purchase_orders me partyId column
    await tryAlter(
      "ALTER TABLE purchase_orders ADD COLUMN partyId TEXT DEFAULT ''",
    );

    // ✅ Unique ID and Numbers for Parties and Items
    await tryAlter("ALTER TABLE parties ADD COLUMN partyNumber INTEGER");
    await tryAlter("ALTER TABLE parties ADD COLUMN partyCode TEXT");
    await tryAlter("ALTER TABLE items ADD COLUMN itemNumber INTEGER");
    await tryAlter("ALTER TABLE items ADD COLUMN itemCode TEXT");

    // Backfill existing parties missing numbers
    try {
      final partiesMissing = await db.query(
        'parties',
        where: 'partyNumber IS NULL OR partyNumber = 0',
        orderBy: 'createdAt ASC',
      );
      if (partiesMissing.isNotEmpty) {
        int currentPartyNum =
            (Sqflite.firstIntValue(
              await db.rawQuery('SELECT MAX(partyNumber) FROM parties'),
            ) ??
            1000);
        if (currentPartyNum < 1000) currentPartyNum = 1000;
        for (final p in partiesMissing) {
          currentPartyNum++;
          final id = p['id'] as String;
          final code = 'PRT-$currentPartyNum';
          await db.update(
            'parties',
            {'partyNumber': currentPartyNum, 'partyCode': code},
            where: 'id = ?',
            whereArgs: [id],
          );
        }
      }
    } catch (e) {
      debugPrint('Party backfill error: $e');
    }

    // Backfill existing items missing numbers
    try {
      final itemsMissing = await db.query(
        'items',
        where: 'itemNumber IS NULL OR itemNumber = 0',
        orderBy: 'createdAt ASC',
      );
      if (itemsMissing.isNotEmpty) {
        int currentItemNum =
            (Sqflite.firstIntValue(
              await db.rawQuery('SELECT MAX(itemNumber) FROM items'),
            ) ??
            1000);
        if (currentItemNum < 1000) currentItemNum = 1000;
        for (final i in itemsMissing) {
          currentItemNum++;
          final id = i['id'] as String;
          final code = 'ITM-$currentItemNum';
          await db.update(
            'items',
            {'itemNumber': currentItemNum, 'itemCode': code},
            where: 'id = ?',
            whereArgs: [id],
          );
        }
      }
    } catch (e) {
      debugPrint('Item backfill error: $e');
    }

    await db.execute('''
      CREATE TABLE IF NOT EXISTS payments (
        id TEXT PRIMARY KEY,
        receiptNo INTEGER,
        date TEXT,
        partyId TEXT,
        partyName TEXT,
        partyPhone TEXT,
        receivedAmount REAL,
        paymentType TEXT,
        isPaymentOut INTEGER DEFAULT 0,
        createdAt TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS categories (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT UNIQUE NOT NULL,
        createdAt TEXT
      )
    ''');

    final catCount =
        Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM categories'),
        ) ??
        0;
    if (catCount == 0) {
      final now = DateTime.now().toIso8601String();
      final defaults = [
        'Grocery',
        'Electronics',
        'Garments',
        'Stationery',
        'Other',
      ];
      for (final c in defaults) {
        await db.insert('categories', {
          'name': c,
          'createdAt': now,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
    }

    await db.execute('''
      CREATE TABLE IF NOT EXISTS locations (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT UNIQUE NOT NULL,
        createdAt TEXT
      )
    ''');

    // No default locations: the list comes from the server, like on the web.

    _migrated = true;
    return db;
  }

  Future<String> _activeBusinessId([String? explicitBusinessId]) async {
    if (explicitBusinessId != null && explicitBusinessId.isNotEmpty) {
      return explicitBusinessId;
    }
    return (await ApiService.getActiveBusinessId()) ?? '';
  }

  Map<String, dynamic> _withBiz(Map<String, dynamic> row, String bizId) => {
    ...row,
    'businessId': bizId,
  };

  // ============ PHOTOS ============
  /// The photo path stored for a record, or ''.
  Future<String> _storedPhoto(Database db, String table, String id) async {
    final rows = await db.query(
      table,
      columns: ['photoPath'],
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? '' : rows.first['photoPath'] as String? ?? '';
  }

  /// Compresses a newly picked photo. If that fails, the record is still saved,
  /// with the photo it had.
  Future<String> _preparePhoto(String path, String previous) async {
    if (path.isEmpty) {
      // The forms also show no photo when the file is missing on this phone.
      // That is not the user removing it, so the server must keep its copy.
      final missing = previous.isNotEmpty && !File(previous).existsSync();
      return missing ? previous : '';
    }
    try {
      return await FileUploadService.storePhoto(path);
    } catch (e) {
      // Not one the user just picked: its file is simply gone from this phone.
      if (path != previous) ToastService.show('Photo not saved: $e');
      return previous;
    }
  }

  void _uploadPhotoIfChanged(
    String owner,
    String id,
    String path,
    String previous,
  ) {
    if (path == previous) return;
    unawaited(
      FileUploadService.upload(
        owner: owner,
        id: id,
        kind: 'photo',
        path: path.isEmpty ? null : path,
      ),
    );
  }

  // ============ PARTIES ============
  Future<List<PartyModel>> getParties() async {
    final db = await _readyDb();
    final bizId = await _activeBusinessId();
    final maps = await db.query(
      'parties',
      where: 'businessId = ?',
      whereArgs: [bizId],
      orderBy: 'name ASC',
    );
    final rawList = maps.map((map) => PartyModel.fromDb(map)).toList();

    // Deduplicate in memory by lowercase trimmed name so UI NEVER sees duplicates
    final uniqueMap = <String, PartyModel>{};
    final duplicateIdsToDelete = <String>[];

    for (final p in rawList) {
      final key = p.name.trim().toLowerCase();
      if (!uniqueMap.containsKey(key)) {
        uniqueMap[key] = p;
      } else {
        // Mark redundant duplicate ID for background cleanup
        duplicateIdsToDelete.add(p.id);
      }
    }

    // Clean up duplicate rows from SQLite in background
    if (duplicateIdsToDelete.isNotEmpty) {
      for (final dupId in duplicateIdsToDelete) {
        db
            .delete('parties', where: 'id = ?', whereArgs: [dupId])
            .catchError((_) => 0);
      }
    }

    return uniqueMap.values.toList();
  }

  Future<PartyModel?> getPartyById(String id) async {
    if (id.isEmpty) return null;
    final db = await _readyDb();
    final maps = await db.query(
      'parties',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (maps.isEmpty) return null;
    return PartyModel.fromDb(maps.first);
  }

  /// Upsert party strictly from remote sync — NEVER triggers ApiService.createParty
  /// Pulls the active business's parties from the server into local SQLite, so
  /// party pickers work before the party list has been opened. Parties already
  /// on this phone (same id or name) are kept as they are, as on the party list.
  /// Returns false when the server gave no parties; local parties still work.
  Future<bool> pullPartiesFromCloud() async {
    final res = await ApiService.fetchParties();
    final rawList = (res['parties'] ?? res['data']) as List? ?? [];
    if (rawList.isEmpty) return false;

    final localParties = await getParties();
    final localIds = localParties.map((p) => p.id).toSet();
    final localNames = localParties
        .map((p) => p.name.trim().toLowerCase())
        .toSet();

    var updated = false;
    for (final raw in rawList) {
      final pMap = raw as Map<String, dynamic>;
      final pid = (pMap['id'] ?? pMap['party_id'] ?? '').toString();
      final pName = (pMap['name'] ?? '').toString().trim().toLowerCase();
      if (pid.isEmpty ||
          localIds.contains(pid) ||
          (pName.isNotEmpty && localNames.contains(pName))) {
        continue;
      }
      await upsertPartyFromRemote(
        PartyModel(
          id: pid,
          name: pMap['name']?.toString() ?? '',
          category: pMap['category']?.toString() ?? '',
          contactNumber: (pMap['contact_number'] ?? pMap['phone'] ?? '')
              .toString(),
          email: pMap['email']?.toString() ?? '',
          address: (pMap['billing_address'] ?? pMap['address'] ?? '')
              .toString(),
          city: pMap['city']?.toString() ?? '',
          partyType: (pMap['party_type'] ?? pMap['type'] ?? 'customer')
              .toString(),
          priorityLevel: (pMap['priority_level'] ?? 'medium').toString(),
          photoPath: '',
          createdAt:
              DateTime.tryParse(pMap['created_at']?.toString() ?? '') ??
              DateTime.now(),
          openingBalance: (pMap['opening_balance'] as num?)?.toDouble() ?? 0,
          balanceType: (pMap['balance_type'] ?? 'toReceive').toString(),
          creditLimit: (pMap['credit_limit'] as num?)?.toDouble() ?? 0,
          partyNumber: (pMap['party_number'] as num?)?.toInt(),
          partyCode: pMap['party_code']?.toString(),
        ),
      );
      updated = true;
    }
    if (await syncPartyPhotos(rawList)) updated = true;
    return updated;
  }

  Future<void> upsertPartyFromRemote(PartyModel party) async {
    final db = await _readyDb();
    // Remote lists do not carry the photo, so keep the one on this phone.
    final cleanName = party.name.trim().toLowerCase();
    final existing = await db.query(
      'parties',
      where: 'id = ? OR (LOWER(TRIM(name)) = ? AND ? != "")',
      whereArgs: [party.id, cleanName, party.name.trim()],
      limit: 1,
    );

    if (existing.isNotEmpty) {
      final existingId = existing.first['id'] as String;
      final existingNum = existing.first['partyNumber'] as int?;
      final existingCode = existing.first['partyCode'] as String?;
      final merged = party.copyWith(
        id: existingId,
        partyNumber: party.partyNumber ?? existingNum,
        partyCode: party.partyCode ?? existingCode,
        photoPath: party.photoPath.isNotEmpty
            ? party.photoPath
            : existing.first['photoPath'] as String? ?? '',
      );
      await db.update(
        'parties',
        _withBiz(merged.toDb(), await _activeBusinessId()),
        where: 'id = ?',
        whereArgs: [existingId],
      );
    } else {
      await db.insert(
        'parties',
        _withBiz(party.toDb(), await _activeBusinessId()),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
  }

  /// Matches party photos to a server party list, downloading missing ones.
  /// True if any changed already.
  Future<bool> syncPartyPhotos(List<dynamic> remoteParties) async {
    var changed = false;
    final db = await _readyDb();
    final photos = await FileUploadService.photoSync(FileOwner.party);
    Future<void> save(String id, String path) => db.update(
      'parties',
      {'photoPath': path},
      where: 'id = ?',
      whereArgs: [id],
    );
    for (final raw in remoteParties) {
      final id = raw['id']?.toString() ?? '';
      if (id.isEmpty) continue;
      final current = await _storedPhoto(db, 'parties', id);
      final path = photos.resolve(id, raw['photoVersion']?.toString(), current);
      if (path != current) {
        await save(id, path);
        changed = true;
      }
    }
    photos.downloadMissing(save);
    return changed;
  }

  Future<void> insertParty(PartyModel party) async {
    final db = await _readyDb();
    final bizId = await _activeBusinessId();

    // Check if party with same ID or same Name already exists in SQLite for this business
    final cleanName = party.name.trim().toLowerCase();
    final existing = await db.query(
      'parties',
      where:
          '(id = ? OR (LOWER(TRIM(name)) = ? AND ? != "")) AND businessId = ?',
      whereArgs: [party.id, cleanName, party.name.trim(), bizId],
      limit: 1,
    );

    int partyNum = party.partyNumber ?? 0;
    String partyCode = party.partyCode ?? '';
    String targetId = party.id;

    if (existing.isNotEmpty) {
      targetId = existing.first['id'] as String;
      partyNum = (existing.first['partyNumber'] as int?) ?? partyNum;
      partyCode = (existing.first['partyCode'] as String?) ?? partyCode;
    }

    if (partyNum <= 0) {
      final maxVal =
          Sqflite.firstIntValue(
            await db.rawQuery('SELECT MAX(partyNumber) FROM parties'),
          ) ??
          1000;
      partyNum = (maxVal < 1000 ? 1000 : maxVal) + 1;
      partyCode = 'PRT-$partyNum';
    }

    final previousPhoto = existing.isEmpty
        ? ''
        : existing.first['photoPath'] as String? ?? '';
    final partyToSave = party.copyWith(
      id: targetId,
      photoPath: party.photoPath.isEmpty
          ? previousPhoto
          : await _preparePhoto(party.photoPath, previousPhoto),
      partyNumber: partyNum,
      partyCode: partyCode,
    );

    if (existing.isNotEmpty) {
      await db.update(
        'parties',
        _withBiz(partyToSave.toDb(), bizId),
        where: 'id = ?',
        whereArgs: [targetId],
      );
    } else {
      await db.insert(
        'parties',
        _withBiz(partyToSave.toDb(), bizId),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }

    // party_added is recorded by the backend (parties and sync paths), not here.

    final apiPayload = {
      'id': partyToSave.id,
      'name': partyToSave.name,
      'category': partyToSave.category,
      'contact_number': partyToSave.contactNumber,
      'email': partyToSave.email,
      'billing_address': partyToSave.address,
      'city': partyToSave.city,
      'party_type': partyToSave.partyType,
      'opening_balance': partyToSave.openingBalance,
      'balance_type': partyToSave.balanceType,
      'credit_limit': partyToSave.creditLimit ?? 0,
      'party_number': partyNum,
      'party_code': partyCode,
    };

    try {
      ApiService.createParty(apiPayload)
          .then((res) async {
            if (res['success'] != true) {
              final sync = await SyncService.getInstance();
              await sync.queueMutation(collection: 'parties', data: apiPayload);
            }
          })
          .catchError((_) async {
            final sync = await SyncService.getInstance();
            await sync.queueMutation(collection: 'parties', data: apiPayload);
          });
    } catch (_) {
      SyncService.getInstance().then(
        (sync) => sync.queueMutation(collection: 'parties', data: apiPayload),
      );
    }
    _uploadPhotoIfChanged(
      FileOwner.party,
      partyToSave.id,
      partyToSave.photoPath,
      previousPhoto,
    );
  }

  Future<void> updateParty(PartyModel party) async {
    final db = await _readyDb();
    final previousPhoto = await _storedPhoto(db, 'parties', party.id);
    party = party.copyWith(
      photoPath: await _preparePhoto(party.photoPath, previousPhoto),
    );
    await db.update(
      'parties',
      party.toDb(),
      where: 'id = ?',
      whereArgs: [party.id],
    );

    final apiPayload = {
      'id': party.id,
      'name': party.name,
      'category': party.category,
      'contact_number': party.contactNumber,
      'email': party.email,
      'billing_address': party.address,
      'city': party.city,
      'party_type': party.partyType,
      'opening_balance': party.openingBalance,
      'balance_type': party.balanceType,
      'credit_limit': party.creditLimit ?? 0,
      'priority_level': party.priorityLevel,
      'avatar_index': party.avatarIndex,
      'party_number': party.partyNumber,
      'party_code': party.partyCode,
    };

    try {
      ApiService.createParty(apiPayload)
          .then((res) async {
            if (res['success'] != true) {
              final sync = await SyncService.getInstance();
              await sync.queueMutation(collection: 'parties', data: apiPayload);
            }
          })
          .catchError((_) async {
            final sync = await SyncService.getInstance();
            await sync.queueMutation(collection: 'parties', data: apiPayload);
          });
    } catch (_) {
      SyncService.getInstance().then(
        (sync) => sync.queueMutation(collection: 'parties', data: apiPayload),
      );
    }
    _uploadPhotoIfChanged(
      FileOwner.party,
      party.id,
      party.photoPath,
      previousPhoto,
    );
  }

  Future<void> deleteParty(String id) async {
    await _addPendingDelete('pending_deleted_parties', id);
    await FileUploadService.discard(FileOwner.party, id);
    final db = await _readyDb();
    await db.delete('parties', where: 'id = ?', whereArgs: [id]);
    try {
      final res = await ApiService.deleteParty(id);
      if (res['success'] == true) {
        await _removePendingDelete('pending_deleted_parties', id);
      } else {
        final sync = await SyncService.getInstance();
        await sync.queueMutation(
          collection: 'parties',
          data: {'id': id, 'isDeleted': 1},
        );
      }
    } catch (_) {
      final sync = await SyncService.getInstance();
      await sync.queueMutation(
        collection: 'parties',
        data: {'id': id, 'isDeleted': 1},
      );
    }
  }

  Future<Map<String, Map<String, dynamic>>> getAllPartyBalances() async {
    final parties = await getParties();
    final result = <String, Map<String, dynamic>>{};
    for (final p in parties) {
      result[p.id] = await getPartyBalance(p.id);
    }
    return result;
  }

  // ============ ITEMS ============
  Future<List<InventoryItemModel>> getItems() async {
    final db = await _readyDb();
    final bizId = await _activeBusinessId();
    final maps = await db.query(
      'items',
      where: 'businessId = ?',
      whereArgs: [bizId],
      orderBy: 'name ASC',
    );
    return maps.map((map) => InventoryItemModel.fromDb(map)).toList();
  }

  /// Sync Items from Cloud PostgreSQL Backend into local SQLite
  Future<List<InventoryItemModel>> syncItemsFromCloud([
    String? businessId,
  ]) async {
    try {
      final res = await ApiService.fetchItems(businessId);
      if (res['success'] == true && res['items'] is List) {
        final db = await _readyDb();
        final bizId = await _activeBusinessId(businessId);
        final pendingDeleted = await _getPendingDeletes(
          'pending_deleted_items',
        );
        final photos = await FileUploadService.photoSync(FileOwner.item);
        final photoPaths = {
          for (final row in await db.query(
            'items',
            columns: ['id', 'photoPath'],
          ))
            row['id'] as String: row['photoPath'] as String? ?? '',
        };
        final cloudItems = (res['items'] as List)
            .map((raw) {
              final it = InventoryItemModel.fromDb(
                Map<String, dynamic>.from(raw as Map),
              );
              return it.copyWith(
                photoPath: photos.resolve(
                  it.id,
                  raw['photoVersion']?.toString(),
                  photoPaths[it.id] ?? '',
                ),
              );
            })
            .where((it) => !pendingDeleted.contains(it.id))
            .toList();
        for (final it in cloudItems) {
          await db.insert(
            'items',
            _withBiz(it.toDb(), bizId),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
        photos.downloadMissing(
          (id, path) => db.update(
            'items',
            {'photoPath': path},
            where: 'id = ?',
            whereArgs: [id],
          ),
        );
        return getItems();
      }
    } catch (e) {
      debugPrint('⚠️ Error syncing items from cloud: $e');
    }
    return getItems();
  }

  Map<String, dynamic> _buildItemApiPayload(
    InventoryItemModel item, {
    int? itemNum,
    String? itemCode,
  }) {
    return {
      'id': item.id,
      'name': item.name,
      'sku': item.sku,
      'barcode': item.barcode,
      'barcodeMode': item.barcodeMode,
      'sellingPrice': item.sellingPrice,
      'purchasePrice': item.purchasePrice,
      'salePriceTaxMode': item.salePriceTaxMode.name,
      'purchasePriceTaxMode': item.purchasePriceTaxMode.name,
      'discountOnSalePrice': item.discountOnSalePrice,
      'discountType': item.discountType.name,
      'taxRateLabel': item.taxRateLabel,
      'taxRatePercent': item.taxRatePercent,
      'stock': item.stock,
      'unit': item.unit,
      'category': item.category,
      'hsnSac': item.hsnSac,
      'location': item.location,
      'itemNumber': itemNum ?? item.itemNumber,
      'itemCode': itemCode ?? item.itemCode,
    };
  }

  Future<InventoryItemModel> insertItem(InventoryItemModel item) async {
    final db = await _readyDb();
    final bizId = await _activeBusinessId();

    // Prevent local duplicate items with the same trimmed name
    final existingByName = await db.query(
      'items',
      where: 'LOWER(TRIM(name)) = LOWER(TRIM(?))',
      whereArgs: [item.name],
      limit: 1,
    );

    final targetId = existingByName.isNotEmpty
        ? (existingByName.first['id'] as String)
        : item.id;
    final previousPhoto = existingByName.isEmpty
        ? ''
        : existingByName.first['photoPath'] as String? ?? '';
    final photoPath = item.photoPath.isEmpty
        ? previousPhoto
        : await _preparePhoto(item.photoPath, previousPhoto);

    int itemNum =
        item.itemNumber ??
        (existingByName.isNotEmpty
            ? (existingByName.first['itemNumber'] as num?)?.toInt() ?? 0
            : 0);
    String itemCode =
        item.itemCode ??
        (existingByName.isNotEmpty
            ? (existingByName.first['itemCode'] as String?) ?? ''
            : '');
    if (itemNum <= 0) {
      final maxVal =
          Sqflite.firstIntValue(
            await db.rawQuery('SELECT MAX(itemNumber) FROM items'),
          ) ??
          1000;
      itemNum = (maxVal < 1000 ? 1000 : maxVal) + 1;
      itemCode = 'ITM-$itemNum';
    }

    var itemToSave = InventoryItemModel(
      id: targetId,
      name: item.name,
      qty: item.qty,
      sku: item.sku,
      barcode: item.barcode,
      unit: item.unit,
      category: item.category,
      hsnSac: item.hsnSac,
      location: item.location,
      barcodeMode: item.barcodeMode,
      photoPath: photoPath,
      purchasePrice: item.purchasePrice,
      sellingPrice: item.sellingPrice,
      salePriceTaxMode: item.salePriceTaxMode,
      discountOnSalePrice: item.discountOnSalePrice,
      discountType: item.discountType,
      purchasePriceTaxMode: item.purchasePriceTaxMode,
      taxRateLabel: item.taxRateLabel,
      taxRatePercent: item.taxRatePercent,
      stock: item.stock,
      createdAt: item.createdAt,
      itemNumber: itemNum,
      itemCode: itemCode,
    );

    await db.insert(
      'items',
      _withBiz(itemToSave.toDb(), bizId),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );

    final apiPayload = _buildItemApiPayload(
      itemToSave,
      itemNum: itemNum,
      itemCode: itemCode,
    );

    try {
      final res = await ApiService.createItem(apiPayload);
      if (res['success'] == true && res['item'] is Map) {
        final remote = Map<String, dynamic>.from(res['item'] as Map);
        final remoteId = remote['id']?.toString() ?? '';
        final remoteNum = (remote['itemNumber'] as num?)?.toInt() ?? itemNum;
        final remoteCode = remote['itemCode']?.toString() ?? itemCode;
        if (remoteId.isNotEmpty && remoteId != itemToSave.id) {
          await db.delete('items', where: 'id = ?', whereArgs: [itemToSave.id]);
          itemToSave = InventoryItemModel(
            id: remoteId,
            name: itemToSave.name,
            qty: itemToSave.qty,
            sku: itemToSave.sku,
            barcode: itemToSave.barcode,
            unit: itemToSave.unit,
            category: itemToSave.category,
            hsnSac: itemToSave.hsnSac,
            location: itemToSave.location,
            barcodeMode: itemToSave.barcodeMode,
            photoPath: itemToSave.photoPath,
            purchasePrice: itemToSave.purchasePrice,
            sellingPrice: itemToSave.sellingPrice,
            salePriceTaxMode: itemToSave.salePriceTaxMode,
            discountOnSalePrice: itemToSave.discountOnSalePrice,
            discountType: itemToSave.discountType,
            purchasePriceTaxMode: itemToSave.purchasePriceTaxMode,
            taxRateLabel: itemToSave.taxRateLabel,
            taxRatePercent: itemToSave.taxRatePercent,
            stock: itemToSave.stock,
            createdAt: itemToSave.createdAt,
            itemNumber: remoteNum,
            itemCode: remoteCode,
          );
          await db.insert(
            'items',
            _withBiz(itemToSave.toDb(), bizId),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        } else if (remoteNum != itemNum || remoteCode != itemCode) {
          itemToSave = itemToSave.copyWith(
            itemNumber: remoteNum,
            itemCode: remoteCode,
          );
          await db.update(
            'items',
            _withBiz(itemToSave.toDb(), bizId),
            where: 'id = ?',
            whereArgs: [itemToSave.id],
          );
        }
      } else {
        final sync = await SyncService.getInstance();
        await sync.queueMutation(collection: 'items', data: apiPayload);
      }
    } catch (_) {
      final sync = await SyncService.getInstance();
      await sync.queueMutation(collection: 'items', data: apiPayload);
    }

    // item_added is recorded by the backend (items and sync paths), not here.
    _uploadPhotoIfChanged(
      FileOwner.item,
      itemToSave.id,
      photoPath,
      previousPhoto,
    );

    return itemToSave;
  }

  Future<void> updateItem(InventoryItemModel item) async {
    final db = await _readyDb();
    final bizId = await _activeBusinessId();
    final previousPhoto = await _storedPhoto(db, 'items', item.id);
    item = item.copyWith(
      photoPath: await _preparePhoto(item.photoPath, previousPhoto),
    );
    await db.update(
      'items',
      _withBiz(item.toDb(), bizId),
      where: 'id = ?',
      whereArgs: [item.id],
    );

    final apiPayload = _buildItemApiPayload(item);

    try {
      final res = await ApiService.createItem(apiPayload);
      if (res['success'] != true) {
        final sync = await SyncService.getInstance();
        await sync.queueMutation(collection: 'items', data: apiPayload);
      }
    } catch (_) {
      final sync = await SyncService.getInstance();
      await sync.queueMutation(collection: 'items', data: apiPayload);
    }
    _uploadPhotoIfChanged(
      FileOwner.item,
      item.id,
      item.photoPath,
      previousPhoto,
    );
  }

  Future<void> deleteItem(String id) async {
    await _addPendingDelete('pending_deleted_items', id);
    await FileUploadService.discard(FileOwner.item, id);
    final db = await _readyDb();
    await db.delete('items', where: 'id = ?', whereArgs: [id]);
    try {
      final res = await ApiService.deleteItem(id);
      if (res['success'] == true) {
        await _removePendingDelete('pending_deleted_items', id);
      } else {
        final sync = await SyncService.getInstance();
        await sync.queueMutation(
          collection: 'items',
          data: {'id': id, 'isDeleted': 1},
        );
      }
    } catch (_) {
      final sync = await SyncService.getInstance();
      await sync.queueMutation(
        collection: 'items',
        data: {'id': id, 'isDeleted': 1},
      );
    }
  }

  Future<void> deleteAllItems() async {
    final db = await _readyDb();
    await db.delete('items');
  }

  Future<void> updateItemStock(String itemId, int newStock) async {
    final db = await _readyDb();
    await db.update(
      'items',
      {'stock': newStock},
      where: 'id = ?',
      whereArgs: [itemId],
    );
  }

  // ============ SALES ORDERS ============

  Future<List<SaleOrderModel>> getSaleOrders() async {
    final db = await _readyDb();
    final bizId = await _activeBusinessId();
    final maps = await db.query(
      'sales_orders',
      where: 'businessId = ?',
      whereArgs: [bizId],
      orderBy: 'createdAt DESC',
    );
    return maps.map((map) => SaleOrderModel.fromDb(map)).toList();
  }

  // ✅ partyId se match karega, agar khaali ho to customerName se fallback
  Future<List<SaleOrderModel>> getSaleOrdersForParty(
    String partyId,
    String partyName,
  ) async {
    final db = await _readyDb();
    final bizId = await _activeBusinessId();
    final nameKey = partyName.trim().toLowerCase();
    final List<Map<String, Object?>> maps;

    try {
      // Primary: partyId match OR (partyId empty aur customerName match)
      maps = await db.query(
        'sales_orders',
        where:
            'businessId = ? AND (partyId = ? OR (COALESCE(partyId, "") = "" AND TRIM(LOWER(customerName)) = ?))',
        whereArgs: [bizId, partyId, nameKey],
        orderBy: 'createdAt DESC',
      );
      debugPrint(
        '🔎 getSaleOrdersForParty("$partyId","$partyName") → ${maps.length} rows',
      );
      return maps.map((map) => SaleOrderModel.fromDb(map)).toList();
    } catch (e) {
      debugPrint('⚠️ Sale primary failed: $e');
      try {
        final fallback = await db.query(
          'sales_orders',
          where: 'businessId = ? AND TRIM(LOWER(customerName)) = ?',
          whereArgs: [bizId, nameKey],
          orderBy: 'createdAt DESC',
        );
        debugPrint('🔎 Sale fallback → ${fallback.length} rows');
        return fallback.map((map) => SaleOrderModel.fromDb(map)).toList();
      } catch (e2) {
        debugPrint('❌ Sale fallback failed: $e2');
        return [];
      }
    }
  }

  // Overload: calls with only partyId → fetch party name from DB
  Future<List<SaleOrderModel>> getSaleOrdersForPartyById(String partyId) async {
    final db = await _readyDb();
    String partyName = '';
    try {
      final partyRows = await db.query(
        'parties',
        where: 'id = ?',
        whereArgs: [partyId],
        limit: 1,
      );
      if (partyRows.isNotEmpty) {
        partyName = (partyRows.first['name'] as String? ?? '');
      }
    } catch (_) {}
    return getSaleOrdersForParty(partyId, partyName);
  }

  Future<int> getNextInvoiceNo() async {
    final db = await _readyDb();
    final bizId = await _activeBusinessId();
    final result = await db.rawQuery(
      'SELECT MAX(invoiceNo) as maxNo FROM sales_orders WHERE businessId = ?',
      [bizId],
    );
    final maxNo = (result.first['maxNo'] as int?) ?? 0;
    return maxNo + 1;
  }

  Future<void> insertSaleOrder(SaleOrderModel order) async {
    final db = await _readyDb();
    final bizId = await _activeBusinessId();
    await db.insert(
      'sales_orders',
      _withBiz(order.toDb(), bizId),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await _updateInventoryForSale(order.items);

    // invoice_created is recorded by the backend (sales/sync paths), not here.

    // Cloud Sync to Backend API with offline queueing
    final apiPayload = order.toApiJson();
    try {
      ApiService.createSaleOrder(apiPayload)
          .then((res) async {
            if (res['success'] == true) {
              debugPrint(
                '✅ Sales invoice #${order.invoiceNo} synced to cloud backend.',
              );
              TransactionChangeBus.notify();
            } else {
              final sync = await SyncService.getInstance();
              await sync.queueMutation(
                collection: 'salesOrders',
                data: apiPayload,
              );
            }
          })
          .catchError((e) async {
            final sync = await SyncService.getInstance();
            await sync.queueMutation(
              collection: 'salesOrders',
              data: apiPayload,
            );
          });
    } catch (_) {
      SyncService.getInstance().then(
        (sync) =>
            sync.queueMutation(collection: 'salesOrders', data: apiPayload),
      );
    }
  }

  /// Phase 3: Sync Sale Orders from Cloud Backend into SQLite
  Future<List<SaleOrderModel>> syncSaleOrdersFromCloud([
    String? businessId,
  ]) async {
    try {
      final sync = await SyncService.getInstance();
      final pendingEditsAtFetch = sync.pendingSaleEditIds;
      final res = await ApiService.fetchSaleOrders(businessId);
      if (res['success'] == true && res['orders'] is List) {
        final db = await _readyDb();
        final pendingDeleted = await _getPendingDeletes(
          'pending_deleted_sales',
        );
        final cloudOrders = (res['orders'] as List)
            .map((o) => SaleOrderModel.fromApi(o as Map<String, dynamic>))
            .where((o) => !pendingDeleted.contains(o.id))
            .toList();
        final bizId = await _activeBusinessId(businessId);
        for (final o in cloudOrders) {
          if (pendingEditsAtFetch.contains(o.id) ||
              sync.pendingSaleEditIds.contains(o.id)) {
            continue;
          }
          await db.insert(
            'sales_orders',
            _withBiz(o.toDb(), bizId),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
        return getSaleOrders();
      }
    } catch (e) {
      debugPrint('⚠️ Error syncing sale orders from cloud: $e');
    }
    return getSaleOrders();
  }

  Future<bool> updateSaleOrder(SaleOrderModel order) async {
    final db = await _readyDb();

    final oldMaps = await db.query(
      'sales_orders',
      where: 'id = ?',
      whereArgs: [order.id],
    );
    if (oldMaps.isNotEmpty) {
      final oldOrder = SaleOrderModel.fromDb(oldMaps.first);
      await _reverseInventoryForSale(oldOrder.items);
    }

    final bizId = await _activeBusinessId();
    await db.update(
      'sales_orders',
      _withBiz(order.toDb(), bizId),
      where: 'id = ?',
      whereArgs: [order.id],
    );

    await _updateInventoryForSale(order.items);

    final sync = await SyncService.getInstance();
    final saved = await sync.syncOrderEdit(
      OrderKind.sale,
      order.toApiJson(bizId),
    );
    if (saved) TransactionChangeBus.notify();
    return saved;
  }

  Future<void> deleteSaleOrder(String id) async {
    await _addPendingDelete('pending_deleted_sales', id);
    await (await SyncService.getInstance()).discardOrderEdit(
      OrderKind.sale,
      id,
    );
    await FileUploadService.discard(FileOwner.sale, id);
    final db = await _readyDb();
    final oldMaps = await db.query(
      'sales_orders',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (oldMaps.isNotEmpty) {
      final oldOrder = SaleOrderModel.fromDb(oldMaps.first);
      await _reverseInventoryForSale(oldOrder.items);
    }
    await db.delete('sales_orders', where: 'id = ?', whereArgs: [id]);
    try {
      final res = await ApiService.deleteSaleOrder(id);
      if (res['success'] == true) {
        await _removePendingDelete('pending_deleted_sales', id);
        TransactionChangeBus.notify();
      } else {
        final sync = await SyncService.getInstance();
        await sync.queueMutation(
          collection: 'salesOrders',
          data: {'id': id, 'isDeleted': 1},
        );
      }
    } catch (_) {
      final sync = await SyncService.getInstance();
      await sync.queueMutation(
        collection: 'salesOrders',
        data: {'id': id, 'isDeleted': 1},
      );
    }
  }

  Future<void> _updateInventoryForSale(List<Map<String, dynamic>> items) async {
    if (items.isEmpty) return;
    final allItems = await getItems();
    for (final soldItem in items) {
      final itemName = soldItem['name'] as String? ?? '';
      final qty = (soldItem['qty'] as num?)?.toInt() ?? 0;
      for (final invItem in allItems) {
        if (invItem.name.toLowerCase() == itemName.toLowerCase()) {
          await updateItemStock(invItem.id, invItem.stock - qty);
          break;
        }
      }
    }
  }

  Future<void> _reverseInventoryForSale(
    List<Map<String, dynamic>> items,
  ) async {
    if (items.isEmpty) return;
    final allItems = await getItems();
    for (final soldItem in items) {
      final itemName = soldItem['name'] as String? ?? '';
      final qty = (soldItem['qty'] as num?)?.toInt() ?? 0;
      for (final invItem in allItems) {
        if (invItem.name.toLowerCase() == itemName.toLowerCase()) {
          await updateItemStock(invItem.id, invItem.stock + qty);
          break;
        }
      }
    }
  }

  // ============ PAYMENTS ============
  Future<List<PaymentModel>> getPaymentsForParty(
    String partyId, [
    String? partyName,
  ]) async {
    final db = await _readyDb();
    final bizId = await _activeBusinessId();
    final nameKey = (partyName ?? '').trim().toLowerCase();
    if (nameKey.isNotEmpty) {
      final maps = await db.query(
        'payments',
        where:
            'businessId = ? AND (partyId = ? OR (COALESCE(partyId, "") = "" AND TRIM(LOWER(partyName)) = ?))',
        whereArgs: [bizId, partyId, nameKey],
        orderBy: 'createdAt DESC',
      );
      return maps.map((map) => PaymentModel.fromDb(map)).toList();
    }
    final maps = await db.query(
      'payments',
      where: 'businessId = ? AND partyId = ?',
      whereArgs: [bizId, partyId],
      orderBy: 'createdAt DESC',
    );
    return maps.map((map) => PaymentModel.fromDb(map)).toList();
  }

  Future<PaymentModel?> getPaymentById(String id) async {
    final db = await _readyDb();
    final maps = await db.query(
      'payments',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (maps.isNotEmpty) {
      return PaymentModel.fromDb(maps.first);
    }
    return null;
  }

  Future<int> getNextReceiptNo() async {
    final db = await _readyDb();
    final bizId = await _activeBusinessId();
    final result = await db.rawQuery(
      'SELECT MAX(receiptNo) as maxNo FROM payments WHERE businessId = ?',
      [bizId],
    );
    final maxNo = (result.first['maxNo'] as int?) ?? 0;
    return maxNo + 1;
  }

  Future<void> insertPayment(PaymentModel payment) async {
    final db = await _readyDb();
    final bizId = await _activeBusinessId();
    await db.insert(
      'payments',
      _withBiz(payment.toDb(), bizId),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );

    // payment_recorded is recorded by the backend (payments/sync paths), not here.

    // Cloud Sync to Backend API with offline queueing
    final apiPayload = payment.toApiJson();
    if (!payment.hasValidDate) {
      // Saved locally; never queued for sync, because the backend would reject the date forever.
      debugPrint(
        'Payment #${payment.receiptNo} not sent to cloud: invalid date "${payment.date}".',
      );
      return;
    }
    try {
      ApiService.createPayment(apiPayload)
          .then((res) async {
            if (res['success'] == true) {
              debugPrint(
                '✅ Payment receipt #${payment.receiptNo} synced to cloud backend.',
              );
              TransactionChangeBus.notify();
            } else {
              final sync = await SyncService.getInstance();
              await sync.queueMutation(
                collection: 'payments',
                data: apiPayload,
              );
            }
          })
          .catchError((e) async {
            final sync = await SyncService.getInstance();
            await sync.queueMutation(collection: 'payments', data: apiPayload);
          });
    } catch (_) {
      SyncService.getInstance().then(
        (sync) => sync.queueMutation(collection: 'payments', data: apiPayload),
      );
    }
  }

  /// Phase 3: Sync Payments from Cloud Backend into SQLite
  Future<List<PaymentModel>> syncPaymentsFromCloud([
    String? businessId,
    String? partyId,
  ]) async {
    try {
      final res = await ApiService.fetchPayments(businessId, partyId);
      if (res['success'] == true && res['payments'] is List) {
        final db = await _readyDb();
        final pendingDeleted = await _getPendingDeletes(
          'pending_deleted_payments',
        );
        final cloudPayments = (res['payments'] as List)
            .map((p) => PaymentModel.fromApi(p as Map<String, dynamic>))
            .where((p) => !pendingDeleted.contains(p.id))
            .toList();
        final bizId = await _activeBusinessId(businessId);
        for (final p in cloudPayments) {
          await db.insert(
            'payments',
            _withBiz(p.toDb(), bizId),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
        return cloudPayments;
      }
    } catch (e) {
      debugPrint('⚠️ Error syncing payments from cloud: $e');
    }
    return [];
  }

  Future<void> deletePayment(String id) async {
    await _addPendingDelete('pending_deleted_payments', id);
    final db = await _readyDb();
    await db.delete('payments', where: 'id = ?', whereArgs: [id]);
    try {
      final res = await ApiService.deletePayment(id);
      if (res['success'] == true) {
        await _removePendingDelete('pending_deleted_payments', id);
        TransactionChangeBus.notify();
      } else {
        final sync = await SyncService.getInstance();
        await sync.queueMutation(
          collection: 'payments',
          data: {'id': id, 'isDeleted': 1},
        );
      }
    } catch (_) {
      final sync = await SyncService.getInstance();
      await sync.queueMutation(
        collection: 'payments',
        data: {'id': id, 'isDeleted': 1},
      );
    }
  }

  Future<Map<String, dynamic>> getPartyBalance(String partyId) async {
    final db = await _readyDb();
    String partyName = '';
    double openingBalance = 0;
    String balanceType = 'toReceive';

    try {
      final rows = await db.query(
        'parties',
        where: 'id = ?',
        whereArgs: [partyId],
        limit: 1,
      );
      if (rows.isNotEmpty) {
        final r = rows.first;
        partyName = (r['name'] as String? ?? '');
        openingBalance = (r['openingBalance'] as num?)?.toDouble() ?? 0;
        balanceType = (r['balanceType'] as String? ?? 'toReceive');
      }
    } catch (_) {}

    // Net Receivable convention:
    // +ve = Party owes us / Receivable ("Get" / Green)
    // -ve = We owe party / Payable ("Give" / Red)
    double netReceivable = 0;

    // 1. Opening Balance
    if (balanceType.toLowerCase() == 'tocharge' ||
        balanceType.toLowerCase() == 'toreceive') {
      netReceivable += openingBalance;
    } else if (balanceType.toLowerCase() == 'topay') {
      netReceivable -= openingBalance;
    }

    // 2. Sales Orders (Unpaid amount is receivable from party)
    final sales = await getSaleOrdersForParty(partyId, partyName);
    for (final s in sales) {
      netReceivable += s.balanceDue; // (totalAmount - receivedAmount)
    }

    // 3. Purchase Orders (Unpaid amount is payable to party, reduces net receivable)
    final purchases = await getPurchaseOrdersForParty(partyId, partyName);
    for (final p in purchases) {
      netReceivable -= p.totalAmount;
    }

    // 4. Standalone Payments
    final payments = await getPaymentsForParty(partyId, partyName);
    for (final p in payments) {
      if (p.isPaymentOut) {
        // Payment Out: We paid money to the party. Reduces our payable (increases net receivable)
        netReceivable += p.receivedAmount;
      } else {
        // Payment In: Party paid money to us. Reduces receivable
        netReceivable -= p.receivedAmount;
      }
    }

    final double balance = netReceivable.abs();
    final bool isReceivable = netReceivable >= 0;

    return {
      'balance': balance,
      'isReceivable': isReceivable,
      'netReceivable': netReceivable,
    };
  }

  // ============ PURCHASE ORDERS ============
  Future<List<PurchaseOrderModel>> getPurchaseOrders() async {
    final db = await _readyDb();
    final bizId = await _activeBusinessId();
    final maps = await db.query(
      'purchase_orders',
      where: 'businessId = ?',
      whereArgs: [bizId],
      orderBy: 'createdAt DESC',
    );
    return maps.map((map) => PurchaseOrderModel.fromDb(map)).toList();
  }

  // ✅ Purchase: partyId match, ya partyName match (case-insensitive, trimmed)
  Future<List<PurchaseOrderModel>> getPurchaseOrdersForParty(
    String partyId,
    String partyName,
  ) async {
    final db = await _readyDb();
    final bizId = await _activeBusinessId();
    final nameKey = partyName.trim().toLowerCase();

    List<Map<String, dynamic>> maps = [];
    try {
      maps = await db.query(
        'purchase_orders',
        where:
            'businessId = ? AND (partyId = ? OR (COALESCE(partyId, "") = "" AND TRIM(LOWER(partyName)) = ?))',
        whereArgs: [bizId, partyId, nameKey],
        orderBy: 'createdAt DESC',
      );
    } catch (e) {
      try {
        maps = await db.query(
          'purchase_orders',
          where: 'businessId = ? AND TRIM(LOWER(partyName)) = ?',
          whereArgs: [bizId, nameKey],
          orderBy: 'createdAt DESC',
        );
      } catch (e2) {
        return [];
      }
    }
    final rawList = maps.map((map) => PurchaseOrderModel.fromDb(map)).toList();
    final seen = <String>{};
    final deduplicated = <PurchaseOrderModel>[];
    for (final po in rawList) {
      final key =
          '${po.partyName.trim().toLowerCase()}_${po.totalAmount.toStringAsFixed(2)}_${po.date.trim()}';
      if (!seen.contains(key)) {
        seen.add(key);
        deduplicated.add(po);
      }
    }
    return deduplicated;
  }

  // 🔍 DEBUG helpers
  Future<void> debugPrintAllSales() async {
    try {
      final db = await _readyDb();
      final rows = await db.rawQuery(
        'SELECT invoiceNo, partyId, customerName FROM sales_orders ORDER BY createdAt DESC LIMIT 20',
      );
      debugPrint('=== ALL SALES (max 20) ===');
      if (rows.isEmpty) {
        debugPrint('  (sales_orders EMPTY)');
      } else {
        for (final r in rows) {
          debugPrint(
            '  inv#${r['invoiceNo']} | partyId="${r['partyId']}" | name="${r['customerName']}"',
          );
        }
      }
      debugPrint('=== END SALES ===');
    } catch (e) {
      debugPrint('❌ debugPrintAllSales: $e');
    }
  }

  Future<void> debugPrintAllPurchaseParties() async {
    try {
      final db = await _readyDb();
      final rows = await db.rawQuery(
        'SELECT orderNo, partyName, partyId FROM purchase_orders ORDER BY createdAt DESC LIMIT 20',
      );
      debugPrint('=== ALL PURCHASES (max 20) ===');
      if (rows.isEmpty) {
        debugPrint('  (purchase_orders EMPTY)');
      } else {
        for (final r in rows) {
          debugPrint(
            '  order#${r['orderNo']} | partyName="${r['partyName']}" | partyId="${r['partyId']}"',
          );
        }
      }
      debugPrint('=== END PURCHASES ===');
    } catch (e) {
      debugPrint('❌ debugPrintAllPurchaseParties: $e');
    }
  }

  Future<void> insertPurchaseOrder(PurchaseOrderModel order) async {
    final db = await _readyDb();
    final bizId = await _activeBusinessId();
    await db.insert(
      'purchase_orders',
      _withBiz(order.toDb(), bizId),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await _updateInventoryForPurchase(order.items);
    // purchase_created is recorded by the backend (purchases and sync paths), not here.

    // Cloud Sync to Backend API with offline queueing
    final apiPayload = order.toApiJson();
    try {
      ApiService.createPurchaseOrder(apiPayload)
          .then((res) async {
            if (res['success'] == true) {
              debugPrint(
                '✅ Purchase order #${order.orderNo} synced to cloud backend.',
              );
              TransactionChangeBus.notify();
            } else {
              final sync = await SyncService.getInstance();
              await sync.queueMutation(
                collection: 'purchaseOrders',
                data: apiPayload,
              );
            }
          })
          .catchError((e) async {
            final sync = await SyncService.getInstance();
            await sync.queueMutation(
              collection: 'purchaseOrders',
              data: apiPayload,
            );
          });
    } catch (_) {
      SyncService.getInstance().then(
        (sync) =>
            sync.queueMutation(collection: 'purchaseOrders', data: apiPayload),
      );
    }
  }

  /// Phase 3: Sync Purchase Orders from Cloud Backend into SQLite
  Future<List<PurchaseOrderModel>> syncPurchaseOrdersFromCloud([
    String? businessId,
  ]) async {
    try {
      final sync = await SyncService.getInstance();
      final pendingAtFetch = sync.pendingPurchaseEditIds;
      final res = await ApiService.fetchPurchaseOrders(businessId);
      if (res['success'] == true && res['orders'] is List) {
        final db = await _readyDb();
        final pendingDeleted = await _getPendingDeletes(
          'pending_deleted_purchases',
        );
        final cloudOrders = (res['orders'] as List)
            .map((o) => PurchaseOrderModel.fromApi(o as Map<String, dynamic>))
            .where((o) => !pendingDeleted.contains(o.id))
            .toList();
        final bizId = await _activeBusinessId(businessId);
        for (final o in cloudOrders) {
          final existing = await db.rawQuery(
            'SELECT id FROM purchase_orders WHERE businessId = ? AND (id = ? OR orderNo = ? OR (TRIM(LOWER(partyName)) = ? AND totalAmount = ? AND date = ?)) LIMIT 1',
            [
              bizId,
              o.id,
              o.orderNo,
              o.partyName.trim().toLowerCase(),
              o.totalAmount,
              o.date,
            ],
          );
          // The cloud order may match a local row by order number instead of ID.
          final localId = existing.isEmpty
              ? o.id
              : existing.first['id'] as String;
          final pending = sync.pendingPurchaseEditIds;
          if (pendingAtFetch.contains(o.id) ||
              pendingAtFetch.contains(localId) ||
              pending.contains(o.id) ||
              pending.contains(localId)) {
            continue;
          }
          if (existing.isNotEmpty) {
            await db.update(
              'purchase_orders',
              _withBiz(o.toDb(), bizId),
              where: 'id = ?',
              whereArgs: [localId],
            );
          } else {
            await db.insert(
              'purchase_orders',
              _withBiz(o.toDb(), bizId),
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
          }
        }
        return getPurchaseOrders();
      }
    } catch (e) {
      debugPrint('⚠️ Error syncing purchase orders from cloud: $e');
    }
    return getPurchaseOrders();
  }

  Future<bool> updatePurchaseOrder(PurchaseOrderModel order) async {
    final db = await _readyDb();

    final oldMaps = await db.query(
      'purchase_orders',
      where: 'id = ?',
      whereArgs: [order.id],
    );
    if (oldMaps.isNotEmpty) {
      final oldOrder = PurchaseOrderModel.fromDb(oldMaps.first);
      await _reverseInventoryForPurchase(oldOrder.items);
    }

    final bizId = await _activeBusinessId();
    await db.update(
      'purchase_orders',
      _withBiz(order.toDb(), bizId),
      where: 'id = ?',
      whereArgs: [order.id],
    );

    await _updateInventoryForPurchase(order.items);

    final sync = await SyncService.getInstance();
    final saved = await sync.syncOrderEdit(
      OrderKind.purchase,
      order.toApiJson(bizId),
    );
    if (saved) TransactionChangeBus.notify();
    return saved;
  }

  Future<void> deletePurchaseOrder(String id) async {
    await _addPendingDelete('pending_deleted_purchases', id);
    await (await SyncService.getInstance()).discardOrderEdit(
      OrderKind.purchase,
      id,
    );
    await FileUploadService.discard(FileOwner.purchase, id);
    final db = await _readyDb();
    final oldMaps = await db.query(
      'purchase_orders',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (oldMaps.isNotEmpty) {
      final oldOrder = PurchaseOrderModel.fromDb(oldMaps.first);
      await _reverseInventoryForPurchase(oldOrder.items);
    }
    await db.delete('purchase_orders', where: 'id = ?', whereArgs: [id]);
    try {
      await db.delete('payments', where: 'id = ?', whereArgs: ['${id}_pay']);
    } catch (_) {}
    try {
      final res = await ApiService.deletePurchaseOrder(id);
      if (res['success'] == true) {
        await _removePendingDelete('pending_deleted_purchases', id);
        TransactionChangeBus.notify();
      } else {
        final sync = await SyncService.getInstance();
        await sync.queueMutation(
          collection: 'purchaseOrders',
          data: {'id': id, 'isDeleted': 1},
        );
      }
    } catch (_) {
      final sync = await SyncService.getInstance();
      await sync.queueMutation(
        collection: 'purchaseOrders',
        data: {'id': id, 'isDeleted': 1},
      );
    }
  }

  Future<void> _updateInventoryForPurchase(
    List<Map<String, dynamic>> items,
  ) async {
    if (items.isEmpty) return;
    final allItems = await getItems();
    for (final purchasedItem in items) {
      final itemName = purchasedItem['name'] as String? ?? '';
      final qty = (purchasedItem['qty'] as num?)?.toInt() ?? 0;
      for (final invItem in allItems) {
        if (invItem.name.toLowerCase() == itemName.toLowerCase()) {
          await updateItemStock(invItem.id, invItem.stock + qty);
          break;
        }
      }
    }
  }

  Future<void> _reverseInventoryForPurchase(
    List<Map<String, dynamic>> items,
  ) async {
    if (items.isEmpty) return;
    final allItems = await getItems();
    for (final purchasedItem in items) {
      final itemName = purchasedItem['name'] as String? ?? '';
      final qty = (purchasedItem['qty'] as num?)?.toInt() ?? 0;
      for (final invItem in allItems) {
        if (invItem.name.toLowerCase() == itemName.toLowerCase()) {
          await updateItemStock(invItem.id, invItem.stock - qty);
          break;
        }
      }
    }
  }

  // ============ REPORTS ============
  Future<Map<String, dynamic>> getReportsData() async {
    return {
      'youllGet': await getYoullGet(),
      'youllGive': await getYoullGive(),
      'saleOverview': await getSaleOverview(),
      'purchasesThisMonth': await getPurchasesThisMonth(),
      'expensesThisMonth': 0.0,
      'cashInHand': await getCashInHand(),
      'inventorySummary': await getInventorySummary(),
      'lowStockItems': await getLowStockItems(),
      'mostSellingItems': await getMostSellingItems(),
      'openPurchaseOrders': await getOpenPurchaseOrders(),
      'expenses': [],
    };
  }

  Future<Map<String, double>> getSaleOverview() async {
    final db = await _readyDb();
    final now = DateTime.now();
    final result = <String, double>{};
    for (int i = 2; i >= 0; i--) {
      final month = DateTime(now.year, now.month - i, 1);
      final monthEnd = DateTime(now.year, now.month - i + 1, 0);
      final monthName = _getMonthName(month.month);
      final monthStartStr =
          '${month.day.toString().padLeft(2, '0')}/${month.month.toString().padLeft(2, '0')}/${month.year}';
      final monthEndStr =
          '${monthEnd.day.toString().padLeft(2, '0')}/${monthEnd.month.toString().padLeft(2, '0')}/${monthEnd.year}';
      final bizId = await _activeBusinessId();
      try {
        final sales = await db.rawQuery(
          'SELECT SUM(totalAmount) as total FROM sales_orders WHERE businessId = ? AND date >= ? AND date <= ?',
          [bizId, monthStartStr, monthEndStr],
        );
        result[monthName] = (sales.first['total'] as double?) ?? 0.0;
      } catch (e) {
        result[monthName] = 0.0;
      }
    }
    return result;
  }

  Future<double> getYoullGet() async {
    final db = await _readyDb();
    final bizId = await _activeBusinessId();
    try {
      final result = await db.rawQuery(
        'SELECT SUM(totalAmount) as total FROM sales_orders WHERE businessId = ? AND paymentMode = "Credit"',
        [bizId],
      );
      return (result.first['total'] as double?) ?? 0.0;
    } catch (e) {
      return 0.0;
    }
  }

  Future<double> getYoullGive() async {
    final db = await _readyDb();
    final bizId = await _activeBusinessId();
    try {
      final result = await db.rawQuery(
        'SELECT SUM(totalAmount) as total FROM purchase_orders WHERE businessId = ?',
        [bizId],
      );
      return (result.first['total'] as double?) ?? 0.0;
    } catch (e) {
      return 0.0;
    }
  }

  Future<double> getPurchasesThisMonth() async {
    final db = await _readyDb();
    final bizId = await _activeBusinessId();
    final now = DateTime.now();
    final monthStart = '01/${now.month.toString().padLeft(2, '0')}/${now.year}';
    final monthEnd =
        '${DateTime(now.year, now.month + 1, 0).day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year}';
    try {
      final result = await db.rawQuery(
        'SELECT SUM(totalAmount) as total FROM purchase_orders WHERE businessId = ? AND date >= ? AND date <= ?',
        [bizId, monthStart, monthEnd],
      );
      return (result.first['total'] as double?) ?? 0.0;
    } catch (e) {
      return 0.0;
    }
  }

  Future<double> getCashInHand() async {
    final db = await _readyDb();
    final bizId = await _activeBusinessId();
    try {
      final cashSales = await db.rawQuery(
        'SELECT SUM(totalAmount) as total FROM sales_orders WHERE businessId = ? AND paymentMode = "Cash"',
        [bizId],
      );
      return (cashSales.first['total'] as double?) ?? 0.0;
    } catch (e) {
      return 0.0;
    }
  }

  Future<Map<String, dynamic>> getInventorySummary() async {
    final db = await _readyDb();
    final bizId = await _activeBusinessId();
    try {
      final stockValue = await db.rawQuery(
        'SELECT SUM(stock * purchasePrice) as total FROM items WHERE businessId = ?',
        [bizId],
      );
      final noOfItems = await db.rawQuery(
        'SELECT COUNT(*) as count FROM items WHERE businessId = ?',
        [bizId],
      );
      return {
        'stockValue': (stockValue.first['total'] as double?) ?? 0.0,
        'noOfItems': (noOfItems.first['count'] as int?) ?? 0,
      };
    } catch (e) {
      return {'stockValue': 0.0, 'noOfItems': 0};
    }
  }

  Future<List<Map<String, dynamic>>> getLowStockItems() async {
    final db = await _readyDb();
    final bizId = await _activeBusinessId();
    try {
      return await db.rawQuery(
        'SELECT name, stock FROM items WHERE businessId = ? ORDER BY stock ASC LIMIT 5',
        [bizId],
      );
    } catch (e) {
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> getMostSellingItems() async {
    final db = await _readyDb();
    final bizId = await _activeBusinessId();
    try {
      final saleOrders = await db.query(
        'sales_orders',
        where: 'businessId = ?',
        whereArgs: [bizId],
      );
      final itemSales = <String, Map<String, double>>{};
      for (final order in saleOrders) {
        final items = jsonDecode(order['items'] as String? ?? '[]') as List;
        for (final item in items) {
          final itemMap = Map<String, dynamic>.from(item as Map);
          final name = itemMap['name'] as String? ?? 'Unknown';
          final qty = (itemMap['qty'] as num?)?.toDouble() ?? 0.0;
          final amount = (itemMap['amount'] as num?)?.toDouble() ?? 0.0;
          itemSales.putIfAbsent(name, () => {'quantity': 0, 'revenue': 0});
          itemSales[name]!['quantity'] = itemSales[name]!['quantity']! + qty;
          itemSales[name]!['revenue'] = itemSales[name]!['revenue']! + amount;
        }
      }
      final sortedItems = itemSales.entries.toList()
        ..sort((a, b) => b.value['quantity']!.compareTo(a.value['quantity']!));
      return sortedItems
          .take(5)
          .map(
            (entry) => {
              'name': entry.key,
              'quantity': entry.value['quantity'],
              'revenue': entry.value['revenue'],
            },
          )
          .toList();
    } catch (e) {
      return [];
    }
  }

  Future<Map<String, dynamic>> getOpenPurchaseOrders() async {
    final db = await _readyDb();
    final bizId = await _activeBusinessId();
    try {
      final result = await db.rawQuery(
        'SELECT COUNT(*) as count, SUM(totalAmount) as total_amount FROM purchase_orders WHERE businessId = ?',
        [bizId],
      );
      return {
        'count': (result.first['count'] as int?) ?? 0,
        'amount': (result.first['total_amount'] as double?) ?? 0.0,
      };
    } catch (e) {
      return {'count': 0, 'amount': 0.0};
    }
  }

  String _getMonthName(int month) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return months[month - 1];
  }

  // ============ CATEGORIES & LOCATIONS ============
  Future<List<String>> getCategories() async {
    final db = await _readyDb();
    final maps = await db.query('categories', orderBy: 'name ASC');
    return maps.map((m) => m['name'] as String).toList();
  }

  Future<void> insertCategory(String name) async {
    final db = await _readyDb();
    await db.insert('categories', {
      'name': name,
      'createdAt': DateTime.now().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  Future<void> deleteCategory(String name) async {
    final db = await _readyDb();
    await db.delete('categories', where: 'name = ?', whereArgs: [name]);
  }

  /// The entry in [locations] that is the same location as [name], ignoring case
  /// and outer spaces like the server does, or null if there is none.
  static String? matchLocation(Iterable<String> locations, String name) {
    final key = name.trim().toLowerCase();
    for (final location in locations) {
      if (location.trim().toLowerCase() == key) return location;
    }
    return null;
  }

  /// The saved locations. A name that only exists on an item is not listed, so a
  /// deleted location does not come back because an old item still mentions it.
  Future<List<String>> getLocations() async {
    final db = await _readyDb();
    final maps = await db.query('locations', orderBy: 'id ASC');
    // Keyed by lowercase name; saved locations come first, so their spelling wins.
    final byKey = <String, String>{};
    for (final m in maps) {
      final name = (m['name'] as String?)?.trim() ?? '';
      if (name.isNotEmpty) byKey.putIfAbsent(name.toLowerCase(), () => name);
    }
    final list = byKey.values.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return list;
  }

  Future<List<String>> syncLocationsFromCloud([String? businessId]) async {
    try {
      final res = await ApiService.fetchLocations(businessId);
      if (res['success'] == true && res['locations'] is List) {
        final db = await _readyDb();
        final now = DateTime.now().toIso8601String();
        // The server is the source of truth: replace the local list with it,
        // so locations deleted elsewhere (or old built-in samples) disappear.
        await db.transaction((txn) async {
          await txn.delete('locations');
          for (final raw in res['locations'] as List) {
            final name =
                (raw is Map ? raw['name'] : raw)?.toString().trim() ?? '';
            if (name.isNotEmpty) {
              await txn.insert('locations', {
                'name': name,
                'createdAt': now,
              }, conflictAlgorithm: ConflictAlgorithm.ignore);
            }
          }
          // Keep offline changes that the server has not received yet.
          final pending = (await SyncService.getInstance())
              .getPendingMutations();
          for (final m in (pending['locations'] as List?) ?? const []) {
            await txn.delete(
              'locations',
              where: 'LOWER(TRIM(name)) = LOWER(?)',
              whereArgs: [m['name']],
            );
            if (m['isDeleted'] != 1) {
              await txn.insert('locations', {
                'name': m['name'],
                'createdAt': now,
              });
            }
          }
        });
      }
    } catch (e) {
      debugPrint('⚠️ Error syncing locations from cloud: $e');
    }
    return getLocations();
  }

  /// Queued under its lowercase name, so only the latest change to a location is
  /// kept. With [onlyIfQueued], it only replaces an older change still waiting,
  /// which would otherwise undo this one at the next sync.
  Future<void> _queueLocation(
    String name, {
    required bool isDeleted,
    bool onlyIfQueued = false,
  }) async {
    final sync = await SyncService.getInstance();
    final queued = (sync.getPendingMutations()['locations'] as List?) ?? [];
    if (onlyIfQueued && !queued.any((m) => m['id'] == name.toLowerCase()))
      return;
    await sync.queueMutation(
      collection: 'locations',
      data: {
        'id': name.toLowerCase(),
        'name': name,
        'isDeleted': isDeleted ? 1 : 0,
      },
    );
  }

  /// Saves a location and returns the name to use: the existing spelling when
  /// the location already exists ("noida" returns "Noida").
  /// Offline, it is saved on the phone and queued like other records. If the
  /// server refuses it, nothing is stored and [LocationSaveException] is thrown.
  Future<String> insertLocation(String name) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) return '';
    // The database limit. Queued, a longer name would make every sync fail.
    if (cleanName.length > 100) {
      throw const LocationSaveException('Use 100 characters or fewer.');
    }
    final res = await ApiService.createLocation(cleanName);
    if (res['success'] == true) {
      await _queueLocation(cleanName, isDeleted: false, onlyIfQueued: true);
    } else {
      // Already listed: it can still be selected, nothing needs saving.
      final existing = matchLocation(await getLocations(), cleanName);
      if (existing != null) return existing;
      if (res['offline'] != true) {
        throw LocationSaveException(
          res['message']?.toString() ?? 'Failed to save location.',
        );
      }
      await _queueLocation(cleanName, isDeleted: false);
    }
    final location = res['location'];
    final serverName = location is Map
        ? location['name']?.toString().trim() ?? ''
        : '';
    final savedName = serverName.isNotEmpty ? serverName : cleanName;
    final db = await _readyDb();
    await db.delete(
      'locations',
      where: 'LOWER(TRIM(name)) = LOWER(?)',
      whereArgs: [savedName],
    );
    await db.insert('locations', {
      'name': savedName,
      'createdAt': DateTime.now().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
    return savedName;
  }

  /// Deletes a location, or returns why it could not be deleted (null on success).
  /// The server refuses while items still use the location. Offline, the items on
  /// the phone are checked and the delete is queued like other records.
  Future<String?> deleteLocation(String name) async {
    final cleanName = name.trim();
    final sync = await SyncService.getInstance();

    // Items moved offline must reach the server before it checks the location.
    if ((sync.getPendingMutations()['items'] as List?)?.isNotEmpty == true) {
      await sync.performFullSync();
    }

    final res = await ApiService.deleteLocation(cleanName);
    if (res['success'] == true) {
      await _queueLocation(cleanName, isDeleted: true, onlyIfQueued: true);
    } else if (res['offline'] == true) {
      final inUse = (await getItems())
          .where((i) => matchLocation([cleanName], i.location) != null)
          .length;
      if (inUse > 0) {
        return '"$cleanName" is assigned to $inUse item${inUse == 1 ? '' : 's'}. '
            'Move them to another location before deleting it.';
      }
      await _queueLocation(cleanName, isDeleted: true);
    } else {
      return res['message']?.toString() ?? 'Failed to delete location.';
    }
    final db = await _readyDb();
    await db.delete(
      'locations',
      where: 'LOWER(TRIM(name)) = LOWER(?)',
      whereArgs: [cleanName],
    );
    return null;
  }
}
