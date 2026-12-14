import 'package:flutter_test/flutter_test.dart';
import 'package:stepquest/cloud.dart';

void main() {
  test('only the public quest link can navigate', () {
    expect(isQuestLink({'route': 'stepquest://quest'}), isTrue);
    for (final route in [
      null,
      'https://example.org',
      'stepquest://quest?uid=other',
      'stepquest://award',
    ]) {
      expect(isQuestLink({'route': route}), isFalse);
    }
  });
  test('only confirmed outcomes advance the quest funnel', () {
    expect(confirmedEvent('assigned'), QuestEvent.accepted);
    expect(confirmedEvent('awarded'), QuestEvent.claimed);
    expect(confirmedEvent('rest-completed'), QuestEvent.claimed);
    for (final status in [
      'expired',
      'already-claimed',
      'short-of-target',
      'counter-needs-review',
      null,
    ]) {
      expect(confirmedEvent(status), isNull);
    }
  });
}
