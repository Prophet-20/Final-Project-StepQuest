import 'dart:convert';
import 'dart:io';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:stepquest/quests.dart';
import 'package:stepquest/services/app_services.dart';
import 'package:stepquest/services/push_messages.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Live Remote Config and foreground FCM delivery', (tester) async {
    await QuestRepository.initialize();
    await AppServices.start();
    await PushMessages.start();
    await FirebaseRemoteConfig.instance.fetchAndActivate();
    AppServices.applyConfig();
    expect(
      FirebaseRemoteConfig.instance.getBool('show_adventure_banner'),
      true,
    );
    expect(AppServices.banner.value, contains('Every step counts'));
    // This REST v1 delivery fixture targets a legacy registration token.
    // ignore: deprecated_member_use
    final token = await FirebaseMessaging.instance.getToken();
    expect(token, isNotNull);
    final client = HttpClient();
    try {
      final request = await client.postUrl(
        Uri.parse('http://10.0.2.2:8765/push'),
      );
      request.headers.set(
        'X-Test-Nonce',
        const String.fromEnvironment('STEPQUEST_TEST_NONCE'),
      );
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode({'token': token}));
      final response = await request.close();
      expect(response.statusCode, 200);
      await response.drain<void>();
      for (var i = 0; i < 60 && PushMessages.notice.value == null; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(PushMessages.notice.value?.title, 'StepQuest QA notification');
      expect(PushMessages.notice.value?.page, 2);
    } finally {
      client.close(force: true);
    }
  });
}
