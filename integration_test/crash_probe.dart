// Explicit diagnostic only. A native crash intentionally terminates the runner.
// Never include this probe in a normal passing test suite.
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:stepquest/quests.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Explicit native Crashlytics submission probe', (tester) async {
    await QuestRepository.initialize();
    await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(true);
    await FirebaseCrashlytics.instance.log(
      'StepQuest deliberate submission QA crash, disposable emulator',
    );
    await FirebaseCrashlytics.instance.setCustomKey(
      'stepquest_diagnostic',
      'submission_2026_12_13',
    );
    FirebaseCrashlytics.instance.crash();
    await Future<void>.delayed(const Duration(seconds: 30));
    fail('Native crash did not terminate the app');
  }, skip: !const bool.fromEnvironment('STEPQUEST_CRASH_PROBE'));
}
