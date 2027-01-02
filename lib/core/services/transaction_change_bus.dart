// lib/core/services/transaction_change_bus.dart

import 'dart:async';

/// Tells the transaction history to reload after a sale, purchase or payment
/// is saved or deleted on the server.
///
/// Repositories call [notify] once the backend has accepted a change, so a
/// reload never races the write. Offline changes notify nothing until they
/// are actually synced.
class TransactionChangeBus {
  TransactionChangeBus._();

  static final StreamController<void> _controller =
      StreamController<void>.broadcast();

  static Stream<void> get changes => _controller.stream;

  static void notify() {
    if (!_controller.isClosed) _controller.add(null);
  }
}
