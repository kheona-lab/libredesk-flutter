import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:libredesk_flutter/libredesk_flutter.dart';
import 'package:libredesk_flutter/src/core/campaign_tracker.dart';

import 'fake_libredesk.dart';

void main() {
  test('a failed settings call is silent, and asked again', () {
    fakeAsync((async) {
      final server = FakeLibredesk();
      server.failures['/chat/settings'] = 500;
      final controller = server.controller();
      final tracker = LibredeskCampaignTracker(
        controller: controller,
        onDelivery: (_) {},
        baseUrl: () => Uri.parse('https://app.example.com'),
      );
      // A visitor needs no session; the settings are not read yet.
      controller.loginUnidentifiedUser().ignore();
      async.flushMicrotasks();
      expect(controller.identity, LibredeskIdentity.visitor);
      expect(controller.settings, isNull);

      // An uncaught asynchronous error fails the test here.
      tracker.trackScreen('home');
      async.elapse(const Duration(seconds: 3));
      expect(controller.settings, isNull);

      server.failures.clear();
      async.elapse(const Duration(seconds: 2));
      expect(controller.settings, isNotNull);

      tracker.dispose();
      controller.dispose();
      async.flushMicrotasks();
    });
  });
}
