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
}
