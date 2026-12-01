import 'package:flutter_test/flutter_test.dart';
import 'package:duo_connect/services/notification_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Cold-start notification waits for home navigation and delivers once',
    () {
      final notifications = NotificationService();
      final delivered = <String?>[];
      notifications.onNotificationTapped = delivered.add;
      notifications.setNavigationReady(false);
      notifications.retainPayload('{"type":"test"}');

      notifications.deliverPending();
      notifications.deliverPending();
      expect(delivered, isEmpty);

      notifications.setNavigationReady(true);
      notifications.deliverPending();
      notifications.deliverPending();
      expect(delivered, ['{"type":"test"}']);

      notifications.setNavigationReady(false);
      notifications.retainPayload('{"type":"message"}');
      notifications.deliverPending();
      expect(delivered.length, 1);
      notifications.setNavigationReady(true);
      notifications.deliverPending();
      expect(delivered, ['{"type":"test"}', '{"type":"message"}']);

      notifications.onNotificationTapped = null;
      notifications.retainPayload(null);
      notifications.setNavigationReady(false);
    },
  );
}
