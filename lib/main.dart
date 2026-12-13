import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'quests.dart';

void main() => runApp(const MaterialApp(home: StepIngestion()));

class StepIngestion extends StatefulWidget {
  const StepIngestion({super.key, this.sync});
  final Future<void> Function()? sync;

  @override
  State<StepIngestion> createState() => _StepIngestionState();
}

class _StepIngestionState extends State<StepIngestion> {
  static const channel = MethodChannel('stepquest/steps');
  int? steps;
  Timer? syncTimer;
  late final AppLifecycleListener lifecycle;
  bool foreground = true;
  bool syncing = false;
  String? syncNotice;
  String status = 'Ready';
  bool tracking = false;
  int? fixtureSteps;

  @override
  void initState() {
    super.initState();
    channel.setMethodCallHandler((call) async {
      if (call.method == 'updated') update(call.arguments as Map);
    });
    lifecycle = AppLifecycleListener(
      onPause: () {
        foreground = false;
        syncTimer?.cancel();
      },
      onResume: () {
        foreground = true;
        refresh('snapshot', sync: true);
      },
    );
    refresh('snapshot', sync: true);
  }

  void update(Map data, {bool sync = false}) {
    if (!mounted) return;
    final wasTracking = tracking;
    final hadReading = steps != null;
    setState(() {
      steps = data['hasReading'] == false ? null : data['steps'] as int;
      status = data['status'] as String;
      tracking = data['tracking'] as bool;
      if (!tracking) syncNotice = null;
    });
    if (!tracking || !foreground) {
      syncTimer?.cancel();
      return;
    }
    if (syncTimer?.isActive != true) {
      syncTimer = Timer.periodic(const Duration(seconds: 30), (_) {
        refresh('snapshot', sync: true);
      });
    }
    if (sync || !wasTracking || (!hadReading && steps != null)) {
      syncActivity();
    }
  }

  Future<void> syncActivity() async {
    if (syncing || !foreground || !tracking) return;
    syncing = true;
    String? notice;
    try {
      final sync = widget.sync;
      if (sync != null) {
        await sync();
      } else {
        final repo = await QuestRepository.connect();
        if (mounted && foreground && tracking) await repo.syncSteps();
      }
    } catch (_) {
      notice = 'Steps saved on this device. Sync will retry automatically.';
    } finally {
      syncing = false;
      if (mounted && tracking && notice != syncNotice) {
        setState(() => syncNotice = notice);
      }
    }
  }

  Future<void> refresh(String method, {bool sync = false}) async {
    try {
      final data = await channel.invokeMapMethod<String, dynamic>(method);
      if (data != null) update(data, sync: sync);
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
    lifecycle.dispose();
    syncTimer?.cancel();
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
        if (steps != null)
          Text('$steps', style: Theme.of(context).textTheme.displayMedium)
        else if (tracking)
          const Text('Waiting for the first activity reading')
        else
          const Text('No activity data today'),
        if (syncNotice != null) Text(syncNotice!),
        Text(status),
        if (!tracking)
          const Text(
            'Enabling tracking syncs daily step totals to your player account.',
          ),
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
