import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jx3_tasks/data/local_store.dart';
import 'package:jx3_tasks/models/task_models.dart';
import 'package:jx3_tasks/state/app_state.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  AppState makeState(TaskFrequency frequency, {int targetCount = 3}) {
    final store = LocalStore()
      ..games = [const Game(id: 'g', name: '游戏')]
      ..characters = [
        const Character(
          id: 'c',
          gameId: 'g',
          account: '',
          name: '角色',
          occupation: '',
          color: 0xff3c8c72,
        ),
      ]
      ..tasks = [
        TaskRecord(
          id: 'task',
          templateId: 'template',
          title: '周期行为',
          characterId: 'c',
          frequency: frequency,
          targetCount: targetCount,
          createdAt: DateTime(2026, 12, 1),
        ),
      ];
    return AppState(store);
  }

  test('weekly behavior records at most one completion per day', () async {
    SharedPreferences.setMockInitialValues({});
    final state = makeState(TaskFrequency.weeklyCount);
    addTearDown(state.dispose);

    final monday = DateTime(2026, 12, 7);
    final tuesday = DateTime(2026, 12, 8);
    final wednesday = DateTime(2026, 12, 9);
    TaskRecord task() => state.store.tasks.single;
    int count() => task().countInRange(
          startOfWeek(monday),
          startOfWeek(monday).add(const Duration(days: 7)),
        );

    await state.setTaskCompleted(task(), completed: true, date: monday);
    await state.setTaskCompleted(task(), completed: true, date: monday);
    expect(count(), 1);

    await state.setTaskCount(task(), value: 3, date: monday);
    expect(count(), 1); // Cannot fill the week by editing one day.

    await state.setTaskCompleted(task(), completed: true, date: tuesday);
    await state.toggleTask(task(), date: wednesday);
    expect(count(), 3);
    expect(task().isCompletedOn(wednesday), isTrue);

    await state.setTaskCompleted(task(), completed: true, date: DateTime(2026, 12, 10));
    expect(count(), 3); // Weekly goal is a cap.

    await state.setTaskCompleted(task(), completed: false, date: tuesday);
    expect(count(), 2);
    await state.setTaskCompleted(task(), completed: true, date: tuesday);
    expect(count(), 3);
  });

  test('monthly count uses distinct days and does not fabricate records', () async {
    SharedPreferences.setMockInitialValues({});
    final state = makeState(TaskFrequency.monthlyCount, targetCount: 2);
    addTearDown(state.dispose);
    TaskRecord task() => state.store.tasks.single;
    final monday = DateTime(2026, 12, 7);
    final tuesday = DateTime(2026, 12, 8);

    await state.setTaskCount(task(), value: 2, date: monday);
    expect(task().completedDates, isEmpty);

    await state.setTaskCount(task(), value: 1, date: monday);
    expect(task().completedDates, [dateKey(monday)]);

    await state.setTaskCount(task(), value: 2, date: monday);
    expect(task().completedDates, [dateKey(monday)]);

    await state.setTaskCompletionForCharacters(
      templateId: 'template',
      characterIds: {'c'},
      date: monday,
      completed: true,
    );
    expect(task().completedDates, [dateKey(monday)]);

    await state.setTaskCompletionForCharacters(
      templateId: 'template',
      characterIds: {'c'},
      date: tuesday,
      completed: true,
    );
    expect(task().completedDates, [dateKey(monday), dateKey(tuesday)]);
    expect(task().isCompletedOn(tuesday), isTrue);
  });

  test('duplicate saved dates count once', () {
    final task = TaskRecord(
      id: 'task',
      templateId: 'template',
      title: '周期行为',
      characterId: 'c',
      frequency: TaskFrequency.weeklyCount,
      createdAt: DateTime(2026, 12, 1),
      targetCount: 2,
      completedDates: ['2026-12-07', '2026-12-07', '2026-12-08'],
    );
    expect(
      task.countInRange(
        DateTime(2026, 12, 7),
        DateTime(2026, 12, 14),
      ),
      2,
    );
  });
}
