import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:duo_connect/core/storage/outbox_store.dart';
import 'package:duo_connect/services/durable_outbox.dart';

Future<void> settled(DurableOutbox box) async {
  for (var i = 0; i < 500 && box.isFlushing; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  expect(box.isFlushing, isFalse);
}

class FailOneRemoveStore extends OutboxStore {
  bool fail = true;
  FailOneRemoveStore({required super.directory, required super.key});
  @override
  Future<void> remove(String id) async {
    if (fail) {
      fail = false;
      throw const FileSystemException(
        'simulated interruption after server acknowledgement',
      );
    }
    return super.remove(id);
  }
}

void main() {
  late Directory directory;
  late SecretKey key;
  late OutboxStore store;
  OutboxEntry entry(String id) => OutboxEntry(
    id: id,
    ownerId: 'owner',
    createdAt: DateTime.utc(2026, 11, 30),
    payload: {'content': 'private offline message 👋'},
  );
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('duoconnect-outbox-');
    key = await AesGcm.with256bits().newSecretKey();
    store = OutboxStore(directory: directory, key: key);
  });
  tearDown(() async {
    await directory.delete(recursive: true);
  });

  test(
    'Editing or cancelling during an active publish cannot be silently lost',
    () async {
      final started = Completer<void>();
      final finish = Completer<void>();
      final box = DurableOutbox(
        store: store,
        ownerId: 'owner',
        retryInterval: null,
        publish: (_) async {
          started.complete();
          await finish.future;
        },
      );
      await box.start();
      await box.enqueue(entry('in-flight'));
      await started.future;
      await expectLater(
        box.updatePayload('in-flight', {'cancelled': true}),
        throwsStateError,
      );
      expect(
        (await store.readAll()).single.payload['content'],
        'private offline message 👋',
      );
      finish.complete();
      await settled(box);
      expect(await store.readAll(), isEmpty);
      box.dispose();
    },
  );

  test(
    'Offline messages survive a new store/worker and are encrypted on disk',
    () async {
      final first = DurableOutbox(
        store: store,
        ownerId: 'owner',
        retryInterval: null,
        publish: (_) async {
          throw const SocketException('offline');
        },
      );
      await first.start();
      await first.enqueue(entry('stable-id'));
      await settled(first);
      final encrypted = await File(
        '${directory.path}/stable-id.enc',
      ).readAsBytes();
      expect(
        utf8.decode(encrypted, allowMalformed: true),
        isNot(contains('private offline message')),
      );
      first.dispose();
      final sent = <String>[];
      final restored = DurableOutbox(
        store: OutboxStore(directory: directory, key: key),
        ownerId: 'owner',
        retryInterval: null,
        publish: (message) async {
          sent.add(message.id);
        },
      );
      await restored.start();
      await settled(restored);
      expect(sent, ['stable-id']);
      expect(await store.readAll(), isEmpty);
      restored.dispose();
    },
  );

  test(
    'Interruption after acknowledgement retains the same ID for an idempotent retry',
    () async {
      final server = <String>{};
      var commits = 0;
      final requests = <String>[];
      final box = DurableOutbox(
        store: FailOneRemoveStore(directory: directory, key: key),
        ownerId: 'owner',
        retryInterval: null,
        publish: (message) async {
          requests.add(message.id);
          if (server.add(message.id)) commits++;
        },
      );
      await box.start();
      await box.enqueue(entry('once'));
      await settled(box);
      expect((await store.readAll()).single.id, 'once');
      await box.flush();
      await settled(box);
      expect(requests, ['once', 'once']);
      expect(commits, 1);
      expect(await store.readAll(), isEmpty);
      box.dispose();
    },
  );

  test(
    'Partial writes are ignored and corrupted entries are preserved for recovery',
    () async {
      await store.put(entry('committed'));
      await File(
        '${directory.path}/unfinished.enc.tmp',
      ).writeAsString('incomplete');
      expect((await store.readAll()).single.id, 'committed');
      final file = File('${directory.path}/committed.enc');
      final bytes = await file.readAsBytes();
      bytes[15] ^= 1;
      await file.writeAsBytes(bytes, flush: true);
      await expectLater(store.readAll(), throwsA(anything));
      expect(await file.exists(), isTrue);
    },
  );

  test(
    'A different session cannot restore or enqueue another account outbox',
    () async {
      await store.put(entry('private'));
      final box = DurableOutbox(
        store: store,
        ownerId: 'another',
        retryInterval: null,
        publish: (_) async {},
      );
      await expectLater(box.start(), throwsStateError);
      await expectLater(box.enqueue(entry('wrong-owner')), throwsStateError);
      expect((await store.readAll()).single.id, 'private');
      box.dispose();
    },
  );
}
