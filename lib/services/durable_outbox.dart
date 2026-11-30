import 'dart:async';
import '../core/storage/outbox_store.dart';

/// A successful publisher must acknowledge a stable message ID on the server.
/// Exceptions retain the encrypted entry for a later retry, including restarts.
class DurableOutbox {
  final OutboxStore store;
  final String ownerId;
  final Future<void> Function(OutboxEntry) publish;
  final Duration? retryInterval;
  final void Function()? onChanged;
  final Map<String, OutboxEntry> _entries = {};
  Timer? _timer;
  bool _flushing = false;
  bool _closed = false;
  String? _publishingId;
  final Set<String> _updatingIds = {};

  DurableOutbox({
    required this.store,
    required this.ownerId,
    required this.publish,
    this.retryInterval = const Duration(seconds: 10),
    this.onChanged,
  });

  List<OutboxEntry> get entries => List.unmodifiable(_entries.values);
  bool get isFlushing => _flushing;

  Future<void> start() async {
    for (final entry in await store.readAll()) {
      if (entry.ownerId != ownerId) {
        throw StateError('Outbox identity mismatch');
      }
      _entries[entry.id] = entry;
    }
    onChanged?.call();
    if (retryInterval != null) {
      _timer = Timer.periodic(retryInterval!, (_) => unawaited(flush()));
    }
    unawaited(flush());
  }

  Future<void> enqueue(OutboxEntry entry) async {
    if (_closed || entry.ownerId != ownerId) {
      throw StateError('Invalid outbox session');
    }
    await store.put(entry);
    _entries[entry.id] = entry;
    onChanged?.call();
    unawaited(flush());
  }

  Future<void> updatePayload(
    String id,
    Map<String, dynamic> payload, {
    bool fromPublisher = false,
  }) async {
    if ((_publishingId == id && !fromPublisher) || _updatingIds.contains(id)) {
      throw StateError('Message is synchronizing. Try again in a moment.');
    }
    final entry = _entries[id];
    if (entry == null) return;
    final updated = entry.copyWith(payload: payload);
    _updatingIds.add(id);
    try {
      await store.put(updated);
      _entries[id] = updated;
      if (!_closed) onChanged?.call();
    } finally {
      _updatingIds.remove(id);
    }
  }

  Future<void> flush() async {
    if (_closed || _flushing) return;
    _flushing = true;
    onChanged?.call();
    try {
      for (final original in List<OutboxEntry>.from(_entries.values)) {
        if (_closed) break;
        if (_updatingIds.contains(original.id)) break;
        final entry = _entries[original.id]!;
        _publishingId = entry.id;
        try {
          await publish(entry);
          await store.remove(entry.id);
          _entries.remove(entry.id);
        } catch (error) {
          final latest = _entries[entry.id] ?? entry;
          final failed = latest.copyWith(
            attempts: latest.attempts + 1,
            error: error.toString(),
          );
          // Failure to record a retry must never erase the original message.
          try {
            await store.put(failed);
          } catch (_) {}
          _entries[entry.id] = failed;
          break; // Preserve order and avoid repeated failures while disconnected.
        } finally {
          _publishingId = null;
        }
        if (!_closed) onChanged?.call();
      }
    } finally {
      _flushing = false;
      if (!_closed) onChanged?.call();
    }
  }

  void dispose() {
    _closed = true;
    _timer?.cancel();
  }
}
