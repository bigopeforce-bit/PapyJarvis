import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:papyjarvis/services/app_update_service.dart';
import 'package:papyjarvis/services/conversational_memory_service.dart';
import 'package:papyjarvis/services/guardrail_service.dart';
import 'package:papyjarvis/services/offline_command_service.dart';
import 'package:papyjarvis/services/personality_service.dart';
import 'package:papyjarvis/services/security_alert_service.dart';
import 'package:papyjarvis/services/workflow_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
  });

  group('OfflineCommandService.match', () {
    test('parses volume and brightness levels', () {
      final volume = OfflineCommandService.match('set volume to 40 percent');
      expect(volume, isNotNull);
      expect(volume!.type, OfflineActionType.volumeSet);
      expect(volume.level, closeTo(0.4, 0.0001));

      final brightness =
          OfflineCommandService.match('set brightness to 20%');
      expect(brightness, isNotNull);
      expect(brightness!.type, OfflineActionType.brightnessSet);
      expect(brightness.level, closeTo(0.2, 0.0001));
    });

    test('parses torch on/off (off wins over on)', () {
      expect(
        OfflineCommandService.match('turn on the flashlight')!.type,
        OfflineActionType.torchOn,
      );
      expect(
        OfflineCommandService.match('turn off the flashlight')!.type,
        OfflineActionType.torchOff,
      );
      expect(
        OfflineCommandService.match('volume up')!.type,
        OfflineActionType.volumeUp,
      );
      expect(
        OfflineCommandService.match('volume down')!.type,
        OfflineActionType.volumeDown,
      );
    });

    test('calculates percentages and arithmetic offline', () {
      final percent =
          OfflineCommandService.match('calculate 25% of 600');
      expect(percent, isNotNull);
      expect(percent!.type, OfflineActionType.calculate);
      expect(percent.result, closeTo(150, 0.0001));
      expect(percent.reply, contains('150'));

      final maths = OfflineCommandService.match('calculate 12 * 8 + 4');
      expect(maths!.result, closeTo(100, 0.0001));

      final divided =
          OfflineCommandService.match('what is 100 divided by 4');
      expect(divided!.result, closeTo(25, 0.0001));
    });

    test('compound calculator requests fall through to the decoupler', () {
      final compound = OfflineCommandService.match(
        'calculate 25% of 600 and turn on the flashlight',
      );
      // The anchored percent-of pattern must not claim the whole compound
      // request as a calculator command; PapyJarvisService's compound gate
      // then leaves it for the multi-task decoupler.
      expect(compound?.type, isNot(OfflineActionType.calculate));
    });

    test('answers time/date locally but does not hijack other questions', () {
      final time = OfflineCommandService.match('what time is it');
      expect(time!.type, OfflineActionType.timeNow);
      expect(time.reply, contains(':'));

      final date = OfflineCommandService.match('what day is it');
      expect(date!.type, OfflineActionType.dateToday);
      expect(date.reply, isNotNull);

      expect(
        OfflineCommandService.match('what time does the movie start'),
        isNull,
      );
    });

    test('parses to-do additions', () {
      final toList =
          OfflineCommandService.match('add buy milk to my todo list');
      expect(toList!.type, OfflineActionType.addTodo);
      expect(toList.todoTitle, 'buy milk');

      final prefixed =
          OfflineCommandService.match('add todo: call mum');
      expect(prefixed!.type, OfflineActionType.addTodo);
      expect(prefixed.todoTitle, 'call mum');
    });

    test('returns null for anything that needs the LLM', () {
      expect(OfflineCommandService.match('play some music for me'), isNull);
      expect(OfflineCommandService.match('summarize this article'), isNull);
      expect(OfflineCommandService.match(''), isNull);
    });
  });

  group('GuardrailService', () {
    test('asks by default, allows and blocks per standing policy', () async {
      final service = GuardrailService.instance;
      await service.init();

      final byDefault = service.evaluate(goal: 'send money to John');
      expect(byDefault.decision, GuardrailDecision.confirm);
      expect(byDefault.riskLevel, RiskLevel.high);

      await service.setPolicy('TestAllowApp', AppGuardrailMode.allow);
      expect(
        service
            .evaluate(goal: 'send money to John', appLabel: 'TestAllowApp')
            .decision,
        GuardrailDecision.allow,
      );

      await service.setPolicy('TestBlockApp', AppGuardrailMode.block);
      expect(
        service
            .evaluate(goal: 'send money to John', appLabel: 'TestBlockApp')
            .decision,
        GuardrailDecision.block,
      );
    });

    test('refusing without a dialog is audited, never silently allowed',
        () async {
      final service = GuardrailService.instance;
      await service.init();
      await service.clearAuditLog();

      final allowed = await service.confirmIfNeeded(
        null,
        goal: 'delete all my photos',
      );
      expect(allowed, isFalse);
      expect(service.auditLog, isNotEmpty);
      expect(service.auditLog.first.action, contains('delete'));
    });
  });

  group('AppUpdateService.isNewer', () {
    test('compares release tags against installed builds', () {
      expect(AppUpdateService.isNewer('v1.2.0', '1.1.0+3'), isTrue);
      expect(AppUpdateService.isNewer('1.1.0+4', '1.1.0+3'), isTrue);
      expect(AppUpdateService.isNewer('v1.1.0', '1.1.0+3'), isFalse);
      expect(AppUpdateService.isNewer('1.0.9', '1.1.0'), isFalse);
      expect(AppUpdateService.isNewer('garbage', '1.0.0'), isFalse);
    });
  });

  group('WorkflowService skill packs', () {
    test('export, delete and re-import a routine round-trips', () async {
      final service = WorkflowService.instance;
      await service.init();

      await service.learnWorkflow(
        const PapyJarvisWorkflow(
          id: 'test-pack-wf',
          name: 'Pack Test Routine',
          triggerKeywords: ['pack test mode'],
          description: 'Round-trip test routine.',
          volume: 0.3,
          spokenConfirmation: 'Pack test running.',
        ),
      );

      final packJson = service.exportSkillPackJson();
      expect(packJson, contains('papyjarvis_skill_pack'));
      expect(packJson, contains('test-pack-wf'));

      await service.deleteWorkflow('test-pack-wf');
      expect(service.findMatch('please pack test mode now'), isNull);

      final imported = await service.importSkillPackJson(packJson);
      expect(imported, greaterThan(0));
      expect(
        service.findMatch('please pack test mode now'),
        isNotNull,
      );
    });

    test('rejects foreign or malformed packs', () async {
      final service = WorkflowService.instance;
      await expectLater(
        service.importSkillPackJson('{"format":"other","workflows":[]}'),
        throwsA(isA<FormatException>()),
      );
      await expectLater(
        service.importSkillPackJson('not json at all'),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('Memory editing & mentor personality', () {
    test('updateFact edits a learned fact in place', () async {
      final memory = ConversationalMemoryService.instance;
      await memory.init();
      await memory.clearAllFacts();

      final fact = await memory.addFact('Likes tea in the morning');
      await memory.updateFact(fact.id, 'Likes coffee in the morning');

      final updated =
          memory.facts.firstWhere((f) => f.id == fact.id);
      expect(updated.fact, 'Likes coffee in the morning');
    });

    test('mentor archetype is selectable and reaches the persona prompt',
        () async {
      final personality = PersonalityService.instance;
      await personality.init();
      await personality.setArchetype(PersonalityArchetype.mentor);

      expect(personality.archetype, PersonalityArchetype.mentor);
      expect(personality.archetypeDescription, contains('mentor'));
      expect(
        personality.buildPersonaPrompt('hello there').toLowerCase(),
        contains('mentor mode'),
      );
    });
  });
}
