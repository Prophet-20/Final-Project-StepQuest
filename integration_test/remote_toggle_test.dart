import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:stepquest/quests.dart';
import 'package:stepquest/services/app_services.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Remote flag updates activate without an app restart', (
    tester,
  ) async {
    await QuestRepository.initialize();
    await AppServices.start();
    expect(AppServices.banner.value, isNotEmpty);
    Future<void> publish(String value) async {
      final client = HttpClient();
      try {
        final request = await client.postUrl(
          Uri.parse('http://10.0.2.2:8766/$value'),
        );
        request.headers.set(
          'X-Test-Nonce',
          const String.fromEnvironment('STEPQUEST_TEST_NONCE'),
        );
        final response = await request.close();
        expect(response.statusCode, 200);
        await response.drain<void>();
      } finally {
        client.close(force: true);
      }
    }

    Future<void> waitFor(bool visible) async {
      for (
        var i = 0;
        i < 60 && AppServices.banner.value.isNotEmpty != visible;
        i++
      ) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(AppServices.banner.value.isNotEmpty, visible);
    }

    try {
      await publish('off');
      await waitFor(false);
      await publish('on');
      await waitFor(true);
    } finally {
      await publish('on');
    }
  });
}
