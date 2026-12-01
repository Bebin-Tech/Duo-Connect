import 'package:flutter_test/flutter_test.dart';
import 'package:duo_connect/models/call_model.dart';

void main() {
  final call = CallModel(
    id: 'test-call',
    callerId: 'alice',
    callerEmail: 'alice@example.com',
    callerName: 'Alice',
    receiverId: 'bob',
    receiverEmail: 'bob@example.com',
    type: CallType.audio,
    timestamp: DateTime.utc(2026, 12, 1),
  );
  test('Call screen names the other person for both call directions', () {
    expect(call.peerDisplayName('alice'), 'bob');
    expect(call.peerDisplayName('bob'), 'Alice');
  });
  test('Unknown identity does not display either person as its partner', () {
    expect(call.peerDisplayName('unknown'), 'Partner');
  });
}
