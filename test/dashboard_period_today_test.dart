import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jx3_tasks/data/local_store.dart';
import 'package:jx3_tasks/models/task_models.dart';
import 'package:jx3_tasks/state/app_state.dart';
import 'package:jx3_tasks/ui/screens/dashboard_screen.dart';
import 'package:jx3_tasks/ui/widgets/common.dart';

final day = DateTime(2026, 12, 9);
class FixedDayState extends AppState {
  FixedDayState(super.store);
  @override
  DateTime get currentTaskDate => day;
  @override
  DateTime taskDateFor(TaskRecord task, [DateTime? moment]) => day;
}

void main() {
  testWidgets('undated once tasks do not appear in Today or its pending count', (tester) async {
    SharedPreferences.setMockInitialValues({});
    TaskRecord once(String id, DateTime? due) => TaskRecord(
      id:id, templateId:id, title:id, characterId:'c', frequency:TaskFrequency.once,
      createdAt:day.subtract(const Duration(days:1)), dueDate:due,
    );
    final store = LocalStore()
      ..games = const [Game(id:'g', name:'游戏')]
      ..characters = const [Character(id:'c', gameId:'g', account:'', name:'测试角色', occupation:'', color:0xff2f7d72)]
      ..tasks = [
        once('无截止日期', null),
        once('有截止日期', day.add(const Duration(days:3))),
        TaskRecord(id:'daily', templateId:'daily', title:'每日任务', characterId:'c', frequency:TaskFrequency.daily, createdAt:day.subtract(const Duration(days:1))),
      ];
    final state = FixedDayState(store);
    addTearDown(state.dispose);
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:DashboardScreen(state:state))));
    await tester.pumpAndSettle();
    expect(find.text('无截止日期'), findsNothing);
    expect(find.text('有截止日期'), findsOneWidget);
    expect(find.text('每日任务'), findsOneWidget);
    expect(find.text('2 个待办'), findsOneWidget);
    expect(find.text('1 个角色 · 2 个今日待办'), findsOneWidget);
    expect(store.tasks.any((task)=>task.title=='无截止日期'), true);
  });

  for (final frequency in [TaskFrequency.weeklyCount, TaskFrequency.monthlyCount]) {
    testWidgets('$frequency shows unfinished period tasks in Today and updates after completion', (tester) async {
      SharedPreferences.setMockInitialValues({});
      TaskRecord task(String id, List<String> dates, {DateTime? start}) => TaskRecord(
        id: id, templateId: id, title: id, characterId: 'c', frequency: frequency,
        targetCount: 2, createdAt: day.subtract(const Duration(days: 10)),
        startDate: start, completedDates: dates,
      );
      final store = LocalStore()
        ..games = const [Game(id: 'g', name: '游戏')]
        ..characters = const [Character(id:'c', gameId:'g', account:'', name:'测试角色', occupation:'', color:0xff2f7d72)]
        ..tasks = [
          task('还差一次', [dateKey(day.subtract(const Duration(days:1)))]),
          task('今天做过', [dateKey(day)]),
          task('周期已满', [dateKey(day.subtract(const Duration(days:1))),dateKey(day.subtract(const Duration(days:2)))]),
          task('尚未开始', [], start: day.add(const Duration(days:1))),
        ];
      final state = FixedDayState(store);
      addTearDown(state.dispose);
      await tester.pumpWidget(AnimatedBuilder(animation:state,builder:(context,_) => MaterialApp(home:Scaffold(body:DashboardScreen(state:state)))));
      await tester.pumpAndSettle();
      // One row in Today plus the existing cycle overview; other rows only in overview.
      expect(find.text('还差一次'), findsNWidgets(2));
      expect(find.text('今天做过'), findsOneWidget);
      expect(find.text('周期已满'), findsOneWidget);
      expect(find.text('尚未开始'), findsNothing);
      expect(find.text('1 个待办'), findsOneWidget); // Not counted twice across sections.
      expect(find.text('1 个角色 · 1 个今日待办'), findsOneWidget);
      await tester.tap(find.byType(TaskCheck).first);
      await tester.pumpAndSettle();
      expect(find.text('还差一次'), findsOneWidget); // Leaves Today, stays in cycle overview.
      expect(store.tasks.first.isDoneOn(day), true);
      expect(store.tasks.first.isCompletedOn(day), true);
      expect(find.text('1 个待办'), findsNothing);
      expect(find.text('1 个角色 · 0 个今日待办'), findsOneWidget);
      // Undoing today's record brings the task back to Today.
      await state.setTaskCompleted(store.tasks.first, completed:false, date:day);
      await tester.pumpAndSettle();
      expect(find.text('还差一次'), findsNWidgets(2));
      expect(find.text('1 个待办'), findsOneWidget);
    });
  }
}
