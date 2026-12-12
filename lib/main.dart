import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'quests.dart';

void main() => runApp(const MaterialApp(home: StepIngestion()));

class StepIngestion extends StatefulWidget {
  const StepIngestion({super.key});

  @override
  State<StepIngestion> createState() => _StepIngestionState();
}

class _StepIngestionState extends State<StepIngestion> {
  static const channel = MethodChannel('stepquest/steps');
  int steps = 0;
  String status = 'Ready';
  bool tracking = false;
  int? fixtureSteps;

  @override
  void initState() {
    super.initState();
    channel.setMethodCallHandler((call) async {
      if (call.method == 'updated') update(call.arguments as Map);
    });
    refresh('snapshot');
  }

  void update(Map data) {
    if (!mounted) return;
    setState(() {
      steps = data['steps'] as int;
      status = data['status'] as String;
      tracking = data['tracking'] as bool;
    });
  }

  Future<void> refresh(String method) async {
    try {
      final data = await channel.invokeMapMethod<String, dynamic>(method);
      if (data != null) update(data);
    } on PlatformException {
      if (mounted) setState(() => status = 'Could not read the step counter.');
    }
  }

  Future<void> replay() async {
    final total = await channel.invokeMethod<int>('replay');
    if (mounted) setState(() => fixtureSteps = total);
  }

  @override
  void dispose() {
    channel.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('StepQuest')),
    body: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          'Steps today (UTC)',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        Text('$steps', style: Theme.of(context).textTheme.displayMedium),
        Text(status),
        if (!tracking)
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
              onPressed: () => refresh('enable'),
              child: const Text('Enable tracking'),
            ),
          ),
        OutlinedButton(
          onPressed: () => Navigator.of(
            context,
          ).push(MaterialPageRoute<void>(builder: (_) => const QuestScreen())),
          child: const Text('Progression and daily quest'),
        ),
        const Divider(height: 48),
        const Text('Sensor replay · simulated data'),
        OutlinedButton(onPressed: replay, child: const Text('Run replay')),
        if (fixtureSteps != null)
          Text('Replay credited $fixtureSteps steps. Expected 60.'),
      ],
    ),
  );
}
