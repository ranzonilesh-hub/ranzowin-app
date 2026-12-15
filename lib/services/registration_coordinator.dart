import 'dart:async';

class RegistrationCoordinator {
  static Completer<void>? _pending;

  static void begin() {
    if (_pending == null || _pending!.isCompleted) {
      _pending = Completer<void>();
    }
  }

  static void end() {
    final pending = _pending;
    if (pending != null && !pending.isCompleted) {
      pending.complete();
    }
    _pending = null;
  }

  static Future<void> waitIfPending() async {
    final pending = _pending;
    if (pending == null || pending.isCompleted) return;
    try {
      await pending.future.timeout(const Duration(seconds: 20));
    } catch (_) {}
  }
}
