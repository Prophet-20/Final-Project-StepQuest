import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stepquest/main.dart';

void main() {
  testWidgets('denied tracking leaves the isolated replay available', (
    tester,
  ) async {
    const channel = MethodChannel('stepquest/steps');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      if (call.method == 'replay') return 60;
      return {
        'tracking': false,
        'steps': 7,
        'status': call.method == 'enable' ? 'Activity access denied' : 'Ready',
      };
    });
    await tester.pumpWidget(const MaterialApp(home: StepIngestion()));
    await tester.tap(find.text('Enable tracking'));
    await tester.pumpAndSettle();
    expect(find.text('Activity access denied'), findsOneWidget);
    await tester.tap(find.text('Run replay'));
    await tester.pumpAndSettle();
    expect(find.text('Replay credited 60 steps. Expected 60.'), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
  });

  testWidgets(
    'missing activity, measured zero, failed sync and foreground retry',
    (tester) async {
      const channel = MethodChannel('stepquest/steps');
      var reading = false;
      var attempts = 0;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        return {
          'tracking': true,
          'hasReading': reading,
          'steps': 0,
          'status': 'Tracking',
        };
      });
      await tester.pumpWidget(
        MaterialApp(
          home: StepIngestion(
            sync: () async {
              attempts++;
              if (attempts == 1) throw StateError('offline');
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Waiting for the first'), findsOneWidget);
      expect(find.textContaining('retry automatically'), findsOneWidget);
      expect(find.text('0'), findsNothing);
      reading = true;
      await tester.pump(const Duration(seconds: 30));
      await tester.pumpAndSettle();
      expect(find.text('0'), findsOneWidget);
      expect(find.textContaining('retry automatically'), findsNothing);
      expect(attempts, 2);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(minutes: 1));
      expect(attempts, 2);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(attempts, 3);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
