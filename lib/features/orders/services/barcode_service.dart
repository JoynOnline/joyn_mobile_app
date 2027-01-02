<<<<<<< HEAD
import 'package:flutter/foundation.dart';
=======
import 'package:flutter/material.dart';
import 'package:joyn/core/services/toast_service.dart';
import 'package:flutter/services.dart';
import '../../../core/theme/joyn_typography.dart';
import '../../Inventory/presentation/scan_code_screen.dart';
import '../models/sales_models.dart';
import '../data/sales_repository.dart';
>>>>>>> MERGE_HEAD

import '../../../core/services/api_service.dart';
import '../data/sales_repository.dart';
import '../models/sales_models.dart';

/// Finds the item a scanned or typed code belongs to: on this phone first,
/// then in the cloud.
class BarcodeService {
  BarcodeService({Future<List<InventoryItemModel>> Function()? loadItems})
      : _loadItems = loadItems ?? SalesRepository().getItems;

  final Future<List<InventoryItemModel>> Function() _loadItems;

  /// Returns the item, or the reason there is none in words for the user.
  /// [known] are items the screen already has.
  Future<({InventoryItemModel? item, String problem})> find(
    String scanned, {
    List<InventoryItemModel> known = const [],
  }) async {
    final code = scanned.trim();
    var saved = const <InventoryItemModel>[];
    try {
      saved = await _loadItems();
    } catch (e) {
      debugPrint('Could not read the saved items: $e');
    }
    final local = matchItem([...known, ...saved], code);
    if (local != null) return (item: local, problem: '');

<<<<<<< HEAD
    final reply = await ApiService.searchBarcode(code);
    final found = reply['item'];
    if (reply['success'] == true && found is Map) {
      final item = InventoryItemModel.fromDb(Map<String, dynamic>.from(found));
      // The server falls back to items whose name merely contains the code.
      // Adding one of those to an order would sell the wrong thing.
      if (sameCode(item.barcode, code) || sameCode(item.sku, code)) {
        return (item: item, problem: '');
      }
    }
    final searched = reply['success'] == true || reply['statusCode'] == 404;
    return (
      item: null,
      problem: searched
          ? 'No item found with code "$code"'
          : '"$code" is not on this phone, and the cloud could not be '
              'checked. Check your internet and try again.',
    );
=======
  // Show message if item not found
  void showItemNotFound(BuildContext context, String barcode) {
    ToastService.show('No item found for barcode "$barcode"');
>>>>>>> MERGE_HEAD
  }

  /// An item's own code wins over its item number or name, which people type
  /// when a label will not scan.
  static InventoryItemModel? matchItem(
    List<InventoryItemModel> items,
    String code,
  ) {
    final typed = code.trim().toLowerCase();
    if (typed.isEmpty) return null;
    final tests = <bool Function(InventoryItemModel)>[
      (item) => sameCode(item.barcode, code),
      (item) => sameCode(item.sku, code),
      (item) => (item.itemCode ?? '').trim().toLowerCase() == typed,
      (item) => item.itemNumber?.toString() == typed,
      (item) => item.name.trim().toLowerCase() == typed,
    ];
    for (final test in tests) {
      for (final item in items) {
        if (test(item)) return item;
      }
    }
    return null;
  }

  static final _upcAsEan = RegExp(r'^0\d{12}$');
  static final _codabar = RegExp(r'^[a-d]([0-9$:/.+-]+)[a-d]$');

  /// Whether two codes are the same one. Scanners disagree on two details:
  /// a 12-digit UPC-A may come with a 0 in front, and a Codabar code with the
  /// letters that mark its ends.
  static bool sameCode(String a, String b) {
    final first = a.trim().toLowerCase();
    final second = b.trim().toLowerCase();
    if (first.isEmpty || second.isEmpty) return false;
    return first == second || _plain(first) == _plain(second);
  }

  static String _plain(String code) {
    if (_upcAsEan.hasMatch(code)) return code.substring(1);
    return _codabar.firstMatch(code)?.group(1) ?? code;
  }
}
