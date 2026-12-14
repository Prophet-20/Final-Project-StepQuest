import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stepquest/data/game_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late DemoRepository repo;
  var clock = DateTime.utc(2026, 12, 6, 12);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    clock = DateTime.utc(2026, 12, 6, 12);
    repo = DemoRepository(
      await SharedPreferences.getInstance(),
      clock: () => clock,
    );
  });
  Future<void> hero() => repo.command('character', {
    'name': ' Mohamed ',
    'avatar': 'Knight',
  }, 'hero');
  Future<void> steps(String id) =>
      repo.command('stepsFixture', {'amount': 500}, id);
  test('CharacterOwnership validates, trims, persists and restores', () async {
    await expectLater(
      repo.command('character', {'name': ' ', 'avatar': 'Knight'}, 'bad'),
      throwsStateError,
    );
    await expectLater(
      repo.command('character', {
        'name': 'Mo',
        'avatar': 'Dragon',
      }, 'bad-avatar'),
      throwsStateError,
    );
    await hero();
    final restored = DemoRepository(await SharedPreferences.getInstance());
    expect(restored.state.name, 'Mohamed');
    expect(restored.state.avatar, 'Knight');
    expect(validateName('a'), isNotNull);
    expect(validateName('a' * 20), isNull);
    expect(validateName('a' * 21), isNotNull);
  });
  test('EncounterReplay replays same receipt without a second spend', () async {
    await hero();
    await steps('s');
    final first = await repo.command('encounter', {}, 'battle');
    final repeat = await repo.command('encounter', {}, 'battle');
    expect(repeat, first);
    expect(repo.state.energy, 0);
    expect(repo.state.xp, 10);
    expect(repo.state.runes, 1);
  });
  test(
    'EncounterReplay concurrent requests cannot overspend 500 energy',
    () async {
      await hero();
      await steps('s');
      final outcomes = await Future.wait(
        ['a', 'b'].map((id) async {
          try {
            await repo.command('encounter', {}, id);
            return true;
          } on StateError {
            return false;
          }
        }),
      );
      expect(outcomes.where((v) => v).length, 1);
      expect(repo.state.energy, 0);
      expect(repo.state.runes, 1);
    },
  );
  test(
    'EncounterReplay rejects client rewards and insufficient energy',
    () async {
      await hero();
      await expectLater(
        repo.command('encounter', {}, 'empty'),
        throwsStateError,
      );
      await steps('s');
      await expectLater(
        repo.command('encounter', {'xp': 999}, 'tamper'),
        throwsStateError,
      );
      expect(repo.state.energy, 500);
    },
  );
  test('GuildRace caps daily points and unlocks cosmetic at five', () async {
    await hero();
    await repo.command('createGuild', {'name': 'Dawnward'}, 'g');
    await steps('s1');
    await steps('s2');
    await repo.command('claimDemoQuest', {}, 'q');
    await repo.command('guildFixture', {}, 'fixture');
    await repo.command('guildContribute', {}, 'point');
    await repo.command('guildContribute', {}, 'point');
    await expectLater(
      repo.command('guildContribute', {}, 'point2'),
      throwsStateError,
    );
    expect((repo.state.guild!['scores'] as Map).length, 5);
    expect(repo.state.data['cosmetic'], contains('Dawnkeeper'));
    await repo.command('leaveGuild', {}, 'leave');
    await repo.command('joinGuild', {'code': 'DEMO42'}, 'join');
    await expectLater(
      repo.command('guildContribute', {}, 'point3'),
      throwsStateError,
    );
  });
  test('GuildRace requires membership at quest claim', () async {
    await hero();
    await steps('s1');
    await steps('s2');
    await repo.command('claimDemoQuest', {}, 'q');
    await repo.command('joinGuild', {'code': 'DEMO42'}, 'j');
    await expectLater(
      repo.command('guildContribute', {}, 'p'),
      throwsStateError,
    );
  });
  test(
    'Daily UTC rollover resets quest eligibility while preserving inventory',
    () async {
      await hero();
      await steps('s1');
      await steps('s2');
      await repo.command('claimDemoQuest', {}, 'q');
      clock = DateTime.utc(2026, 12, 7);
      await expectLater(
        repo.command('claimDemoQuest', {}, 'tomorrow'),
        throwsStateError,
      );
      await steps('newday');
      expect(repo.state.steps, 500);
      expect(repo.state.xp, 20);
    },
  );
  test('reusing an id with different contents is rejected', () async {
    await hero();
    await expectLater(
      repo.command('character', {'name': 'Other', 'avatar': 'Mage'}, 'hero'),
      throwsStateError,
    );
  });
}
