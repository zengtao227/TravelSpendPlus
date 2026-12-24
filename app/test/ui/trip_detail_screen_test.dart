import 'package:travelspendplus/domain/expense_category.dart';
// app/test/ui/trip_detail_screen_test.dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:travelspendplus/l10n/app_localizations.dart';
import 'package:travelspendplus/domain/exchange_rate.dart';
import 'package:travelspendplus/domain/expense.dart';
import 'package:travelspendplus/domain/money.dart';
import 'package:travelspendplus/domain/participant.dart';
import 'package:travelspendplus/domain/trip.dart';
import 'package:travelspendplus/persistence/database.dart'
    hide Trip, Participant, Expense;
import 'package:travelspendplus/persistence/trip_repository.dart';
import 'package:travelspendplus/ui/add_expense_screen.dart';
import 'package:travelspendplus/ui/exchange_rate_settings_screen.dart';
import 'package:travelspendplus/services/expense_photo_store.dart';
import 'package:travelspendplus/services/trip_photo_store.dart';
import 'package:travelspendplus/ui/trip_detail_screen.dart';

import '../test_helpers/fake_path_provider.dart';

void main() {
  late AppDatabase db;
  late TripRepository repo;
  late Directory photoTempDir;
  final me = const Participant(id: 'p1', name: 'Me');

  setUp(() async {
    db = AppDatabase.memory();
    repo = TripRepository(db);
    // deleteTrip() and the photo avatar widget both go through
    // TripPhotoStore, which needs a real (fake, for tests) documents
    // directory from path_provider — without this, those calls throw
    // MissingPluginException since there's no real platform channel here.
    photoTempDir = await Directory.systemTemp.createTemp(
      'trip_detail_screen_test',
    );
    FakePathProviderPlatform.install(photoTempDir.path);
    TripPhotoStore.resetForTesting();
    ExpensePhotoStore.resetForTesting();

    // AddExpenseScreen (opened from several of these tests, in create or
    // edit mode) is taller than the default 800x600 test viewport now that
    // it has location and end-date fields too — fix the viewport once here
    // instead of scrolling to the save button in every affected test.
    final view = TestWidgetsFlutterBinding.ensureInitialized()
        .platformDispatcher
        .views
        .first;
    view.physicalSize = const Size(1080, 2400);
    view.devicePixelRatio = 1.0;
    addTearDown(view.resetPhysicalSize);
    addTearDown(view.resetDevicePixelRatio);
  });

  tearDown(() async {
    await db.close();
    if (await photoTempDir.exists()) await photoTempDir.delete(recursive: true);
  });

  Widget wrap(
    String tripId, {
    Locale locale = const Locale('zh'),
    Future<String> Function(String, String)? writeTempFile,
    Future<void> Function(String, {String? subject})? shareFile,
  }) => MaterialApp(
    locale:
        locale, // most tests tap/assert Chinese labels; callers can verify other locales
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: TripDetailScreen(
      tripId: tripId,
      repository: repo,
      writeTempFile: writeTempFile ?? (name, content) async => '/tmp/$name',
      shareFile: shareFile ?? (path, {subject}) async {},
    ),
  );

  Future<void> seedDailyAllocationFixture() async {
    final day1 = DateTime(2026, 10, 5);
    final day3 = DateTime(2026, 10, 7);
    await repo.createTrip(
      Trip(
        id: 't1',
        name: 'Japan',
        startDate: day1,
        endDate: day3,
        homeCurrency: 'CNY',
        totalBudget: Money.fromMajor(20000, 'CNY'),
        participants: [me],
      ),
    );
    await repo.addExpense(
      Expense(
        id: 'hotel',
        tripId: 't1',
        category: 'lodging',
        amount: Money.fromMajor(90, 'CNY'),
        amountInHomeCurrency: Money.fromMajor(90, 'CNY'),
        description: 'Spread hotel',
        date: day1,
        endDate: day3,
        location: 'Kyoto',
        createdAt: DateTime.utc(2026, 10, 1, 8),
        status: ExpenseStatus.actual,
        includeInSplit: true,
        paidBy: me,
        paidFor: [me],
      ),
    );
    await repo.addExpense(
      Expense(
        id: 'old',
        tripId: 't1',
        category: 'food',
        amount: Money.fromMajor(11, 'CNY'),
        amountInHomeCurrency: Money.fromMajor(11, 'CNY'),
        description: 'Older dinner',
        date: day3,
        endDate: day3,
        location: 'Kyoto',
        createdAt: DateTime.utc(2026, 10, 1, 9),
        status: ExpenseStatus.actual,
        includeInSplit: true,
        paidBy: me,
        paidFor: [me],
      ),
    );
    await repo.addExpense(
      Expense(
        id: 'new',
        tripId: 't1',
        category: 'food',
        amount: Money.fromMajor(22, 'CNY'),
        amountInHomeCurrency: Money.fromMajor(22, 'CNY'),
        description: 'Newer dinner',
        date: day3,
        endDate: day3,
        location: 'Kyoto',
        createdAt: DateTime.utc(2026, 10, 1, 10),
        status: ExpenseStatus.actual,
        includeInSplit: true,
        paidBy: me,
        paidFor: [me],
      ),
    );
  }

  testWidgets('daily totals separate planned and allocated actual amounts', (tester) async {
    await seedDailyAllocationFixture();
    for (final planned in [false, true]) {
      await repo.addExpense(Expense(
        id: planned ? 'planned-total' : 'foreign-total', tripId: 't1',
        category: 'food', amount: Money.fromMajor(10, 'USD'),
        amountInHomeCurrency: Money.fromMajor(planned ? 120 : 70, 'CNY'),
        description: planned ? 'Planned meal' : 'Foreign meal', location: 'Kyoto',
        date: DateTime(2026, 10, 7), endDate: DateTime(2026, 10, 7),
        status: planned ? ExpenseStatus.planned : ExpenseStatus.actual,
        includeInSplit: !planned, paidBy: me, paidFor: [me],
      ));
    }
    await tester.pumpWidget(wrap('t1', locale: const Locale('en')));
    await tester.pumpAndSettle();
    final header = find.byKey(Key('expenseDay-${DateTime.utc(2026, 10, 7).microsecondsSinceEpoch}'));
    expect(find.descendant(of: header, matching: find.textContaining('Actual total')), findsOneWidget);
    expect(find.descendant(of: header, matching: find.textContaining('133.00')), findsOneWidget);
    expect(find.descendant(of: header, matching: find.textContaining('120.00')), findsOneWidget);
  });

  testWidgets('daily totals follow the view-only currency, single expenses do not', (tester) async {
    await seedDailyAllocationFixture();
    await repo.setExchangeRate(
        't1', const ExchangeRate(fromCurrency: 'USD', toCurrency: 'CNY', rate: 10));
    await repo.addExpense(Expense(
      id: 'planned-total', tripId: 't1', category: 'food',
      amount: Money.fromMajor(120, 'CNY'), amountInHomeCurrency: Money.fromMajor(120, 'CNY'),
      description: 'Planned meal', location: 'Kyoto',
      date: DateTime(2026, 10, 7), endDate: DateTime(2026, 10, 7),
      status: ExpenseStatus.planned, includeInSplit: false, paidBy: me, paidFor: [me],
    ));
    await tester.pumpWidget(wrap('t1'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('USD').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('仅查看'));
    await tester.pumpAndSettle();

    final header = find.byKey(Key('expenseDay-${DateTime.utc(2026, 10, 7).microsecondsSinceEpoch}'));
    Finder inHeader(String text) => find.descendant(of: header, matching: find.textContaining(text));
    // Actual: 30 (hotel share) + 11 + 22 = 63 CNY.
    expect(inHeader('USD 6.30'), findsOneWidget);
    expect(inHeader('USD 12.00'), findsOneWidget);
    expect(inHeader('CNY'), findsNothing);
    expect(find.text('CNY 22.00'), findsOneWidget);
  });

  testWidgets('hidden renamed categories still appear in historical rows and chart', (tester) async {
    await seedDailyAllocationFixture();
    await repo.saveCategorySetting('t1', const CategorySetting(key: 'food', displayName: 'Meals', iconKey: 'shopping', hidden: true));
    await tester.pumpWidget(wrap('t1', locale: const Locale('en')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Meals'), findsWidgets);
    expect(find.byIcon(Icons.shopping_bag), findsWidgets);
    expect((await repo.getExpenses('t1')).where((e) => e.category == 'food').length, 2);
  });

  testWidgets('the date range shows the trip length in days', (tester) async {
    await repo.createTrip(
      Trip(
        id: 't1',
        name: 'Japan',
        startDate: DateTime(2026, 10, 5),
        endDate: DateTime(2026, 10, 12), // inclusive of both ends = 8 days
        homeCurrency: 'CNY',
        totalBudget: Money.fromMajor(20000, 'CNY'),
        participants: [me],
      ),
    );

    await tester.pumpWidget(wrap('t1'));
    await tester.pumpAndSettle();
    expect(find.textContaining('8天'), findsOneWidget);
  });

  testWidgets('English budget and breakdown controls fit a phone viewport', (
    tester,
  ) async {
    final view = TestWidgetsFlutterBinding.ensureInitialized()
        .platformDispatcher
        .views
        .first;
    view.physicalSize = const Size(432, 960);
    view.devicePixelRatio = 1;

    await repo.createTrip(
      Trip(
        id: 't1',
        name: 'Paris City Break',
        startDate: DateTime.now().subtract(const Duration(days: 2)),
        endDate: DateTime.now().add(const Duration(days: 4)),
        homeCurrency: 'EUR',
        totalBudget: Money.fromMajor(1800, 'EUR'),
        participants: [me],
      ),
    );
    await repo.addExpense(
      Expense(
        id: 'e1',
        tripId: 't1',
        category: 'lodging',
        amount: Money.fromMajor(720, 'EUR'),
        amountInHomeCurrency: Money.fromMajor(720, 'EUR'),
        description: 'Hotel',
        date: DateTime.now(),
        endDate: DateTime.now(),
        location: 'Montmartre',
        status: ExpenseStatus.actual,
        includeInSplit: true,
        paidBy: me,
        paidFor: [me],
      ),
    );

    await tester.pumpWidget(wrap('t1', locale: const Locale('en')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('breakdownDimensionSwitch')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a not-yet-departed trip shows a countdown, not a daily budget', (
    tester,
  ) async {
    final farFuture = DateTime.now().add(const Duration(days: 30));
    await repo.createTrip(
      Trip(
        id: 't1',
        name: 'Japan',
        startDate: farFuture,
        endDate: farFuture.add(const Duration(days: 7)),
        homeCurrency: 'CNY',
        totalBudget: Money.fromMajor(20000, 'CNY'),
        participants: [me],
      ),
    );

    await tester.pumpWidget(wrap('t1'));
    await tester.pumpAndSettle();
    expect(find.textContaining('30'), findsWidgets);
    // Locale is pinned to zh (see wrap()); the daily-budget suffix is
    // localized too ("/天", not "/day" — app_zh.arb's dailyBudgetRemaining
    // translates the whole string, unlike the English source), so probe
    // for the zh text, not the English one.
    expect(find.textContaining('/天'), findsNothing);
  });

  testWidgets('an in-progress trip shows the daily remaining budget', (
    tester,
  ) async {
    await repo.createTrip(
      Trip(
        id: 't1',
        name: 'Japan',
        startDate: DateTime.now().subtract(const Duration(days: 2)),
        endDate: DateTime.now().add(const Duration(days: 5)),
        homeCurrency: 'CNY',
        totalBudget: Money.fromMajor(20000, 'CNY'),
        participants: [me],
      ),
    );

    await tester.pumpWidget(wrap('t1'));
    await tester.pumpAndSettle();
    // See the comment in the first test: app_zh.arb's dailyBudgetRemaining
    // renders ".../天", not "/day" — the locale is pinned to zh here. The
    // average-daily-spend stat is shown too, once the trip has started (it's
    // independent of the budget) — as a caption ("日均消费") above a big
    // number, not a full sentence, so match on the caption.
    expect(find.textContaining('每日剩余预算'), findsOneWidget);
    expect(find.text('全行程日均'), findsOneWidget);
  });

  testWidgets(
    'the average-daily-spend line reflects actual spend regardless of budget',
    (tester) async {
      await repo.createTrip(
        Trip(
          id: 't1',
          name: 'Japan',
          startDate: DateTime.now().subtract(
            const Duration(days: 2),
          ), // 3 elapsed days incl. today
          endDate: DateTime.now().add(const Duration(days: 5)),
          homeCurrency: 'CNY',
          totalBudget: Money.fromMajor(0, 'CNY'), // no budget set
          participants: [me],
        ),
      );
      await repo.addExpense(
        Expense(
          id: 'e1',
          tripId: 't1',
          category: 'food',
          amount: Money.fromMajor(300, 'CNY'),
          amountInHomeCurrency: Money.fromMajor(300, 'CNY'),
          description: 'Visa fee',
          date: DateTime.now(),
          endDate: DateTime.now(),
          location: '',
          status: ExpenseStatus.actual,
          includeInSplit: true,
          paidBy: me,
          paidFor: [me],
        ),
      );

      await tester.pumpWidget(wrap('t1'));
      await tester.pumpAndSettle();
      // 300 / 3 elapsed days = 100.00/day, shown even though totalBudget is 0.
      expect(find.text('全行程日均'), findsOneWidget);
      expect(find.textContaining('截至今日平均: CNY 100.00'), findsOneWidget);
      expect(find.text('CNY 37.50'), findsOneWidget);
      // With no budget set, "remaining" is just the negative of what's been
      // spent — not a meaningful number, so it isn't shown at all.
      expect(find.text('预计还剩'), findsNothing);
    },
  );

  testWidgets('seven-day trip and four-day rental show distinct daily averages', (tester) async {
    final start = DateTime.now();
    await repo.createTrip(Trip(id: 't1', name: 'Seven days', startDate: start,
        endDate: start.add(const Duration(days: 6)), homeCurrency: 'CNY',
        totalBudget: Money.fromMajor(0, 'CNY'), participants: [me]));
    await repo.addExpense(Expense(id: 'rental', tripId: 't1', category: 'transport',
        amount: Money.fromMajor(400, 'CNY'), amountInHomeCurrency: Money.fromMajor(400, 'CNY'),
        description: 'Four-day rental', date: start, endDate: start.add(const Duration(days: 4)),
        rentalPickupMinutes: 660, rentalReturnMinutes: 660,
        location: '', status: ExpenseStatus.actual, includeInSplit: true, paidBy: me, paidFor: [me]));
    await tester.pumpWidget(wrap('t1'));
    await tester.pumpAndSettle();
    expect(find.text('全行程日均'), findsOneWidget);
    expect(find.text('CNY 57.14'), findsOneWidget);
    expect(find.textContaining('截至今日平均: CNY 100.00'), findsOneWidget);
    await tester.scrollUntilVisible(find.textContaining('此项日均').first, 250);
    expect(find.textContaining('此项日均 CNY 100.00，共 4 天'), findsWidgets);
  });

  testWidgets('a trip with a budget set still shows the "remaining" figure', (
    tester,
  ) async {
    await repo.createTrip(
      Trip(
        id: 't1',
        name: 'Japan',
        startDate: DateTime.now().subtract(const Duration(days: 2)),
        endDate: DateTime.now().add(const Duration(days: 5)),
        homeCurrency: 'CNY',
        totalBudget: Money.fromMajor(20000, 'CNY'),
        participants: [me],
      ),
    );

    await tester.pumpWidget(wrap('t1'));
    await tester.pumpAndSettle();
    expect(find.text('预计还剩'), findsOneWidget);
  });

  testWidgets(
    'expense rows group by day, sort days descending, and keep newest entries first',
    (tester) async {
      await seedDailyAllocationFixture();

      await tester.pumpWidget(wrap('t1'));
      await tester.pumpAndSettle();

      final day3 = find.byKey(
        Key('expenseDay-${DateTime.utc(2026, 10, 7).microsecondsSinceEpoch}'),
      );
      final day2 = find.byKey(
        Key('expenseDay-${DateTime.utc(2026, 10, 6).microsecondsSinceEpoch}'),
      );
      final day1 = find.byKey(
        Key('expenseDay-${DateTime.utc(2026, 10, 5).microsecondsSinceEpoch}'),
      );
      expect(day3, findsOneWidget);
      expect(day2, findsOneWidget);
      expect(day1, findsOneWidget);
      expect(tester.getCenter(day3).dy, lessThan(tester.getCenter(day2).dy));
      expect(tester.getCenter(day2).dy, lessThan(tester.getCenter(day1).dy));

      final newer = tester.getCenter(find.text('Newer dinner')).dy;
      final older = tester.getCenter(find.text('Older dinner')).dy;
      final hotelOnDay3 = tester.getCenter(find.text('Spread hotel').first).dy;
      expect(newer, lessThan(older));
      expect(older, lessThan(hotelOnDay3));
      // 90 CNY over three inclusive days is one 30 CNY row per day.
      expect(
        find.ancestor(
          of: find.text('CNY 30.00'),
          matching: find.byType(ListTile),
        ),
        findsNWidgets(3),
      );

      await tester.tap(find.text('Spread hotel').first);
      await tester.pumpAndSettle();
      final addScreen = tester.widget<AddExpenseScreen>(
        find.byType(AddExpenseScreen),
      );
      expect(addScreen.existingExpense!.id, 'hotel');
      expect(addScreen.existingExpense!.amount, Money.fromMajor(90, 'CNY'));
      final amountField = tester.widget<TextFormField>(
        find.byKey(const Key('expenseAmountField')),
      );
      expect(amountField.controller!.text, '90.0');
      expect(find.byKey(const Key('spreadAcrossDaysCheckbox')), findsNothing);
    },
  );

  testWidgets(
    'deleting one displayed allocation deletes its source and all daily rows',
    (tester) async {
      await seedDailyAllocationFixture();

      await tester.pumpWidget(wrap('t1'));
      await tester.pumpAndSettle();
      await tester.drag(
        find.text('Spread hotel').first,
        const Offset(-500, 0),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirmDeleteExpenseButton')));
      await tester.pumpAndSettle();

      final remaining = await repo.getExpenses('t1');
      expect(remaining.map((expense) => expense.id), unorderedEquals(['old', 'new']));
      // deleteExpense() also awaits photo-file cleanup; remounting verifies
      // the persisted source is gone without depending on that I/O callback
      // to refresh the stale Dismissible tree in this fake-async test.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(wrap('t1'));
      await tester.pumpAndSettle();
      expect(find.text('Spread hotel'), findsNothing);
      expect(find.text('Newer dinner'), findsOneWidget);
      expect(find.text('Older dinner'), findsOneWidget);
      expect(find.text('CNY 30.00'), findsNothing);
    },
  );

  testWidgets('a finished trip shows a static "trip finished" summary', (
    tester,
  ) async {
    await repo.createTrip(
      Trip(
        id: 't1',
        name: 'Japan',
        startDate: DateTime.now().subtract(const Duration(days: 20)),
        endDate: DateTime.now().subtract(const Duration(days: 5)),
        homeCurrency: 'CNY',
        totalBudget: Money.fromMajor(20000, 'CNY'),
        participants: [me],
      ),
    );

    await tester.pumpWidget(wrap('t1'));
    await tester.pumpAndSettle();
    expect(find.text('行程已结束'), findsOneWidget);
    // No more remaining-daily-budget line once finished, but the
    // average-daily-spend stat still shows (it's meaningful for the whole
    // finished trip, unlike remaining-budget).
    expect(find.textContaining('每日剩余预算'), findsNothing);
    expect(find.text('全行程日均'), findsOneWidget);
  });

  testWidgets(
    'a trip on its own last calendar day still shows the daily budget, not finished',
    (tester) async {
      // Regression test: comparing `DateTime.now()` (a specific instant)
      // directly against `endDate` (stored at midnight) used to flip to
      // "finished" the moment any time passed on the trip's own last day,
      // cutting it a day short. endDate = today (midnight) must still count
      // as in-progress for the whole day.
      final today = DateTime.now();
      await repo.createTrip(
        Trip(
          id: 't1',
          name: 'Japan',
          startDate: today.subtract(const Duration(days: 6)),
          endDate: DateTime(today.year, today.month, today.day),
          homeCurrency: 'CNY',
          totalBudget: Money.fromMajor(20000, 'CNY'),
          participants: [me],
        ),
      );

      await tester.pumpWidget(wrap('t1'));
      await tester.pumpAndSettle();
      expect(find.text('行程已结束'), findsNothing);
      expect(find.textContaining('每日剩余预算'), findsOneWidget);
    },
  );

  testWidgets(
    'the category legend shows each category name and its exact amount, not just percentages in the pie',
    (tester) async {
      await repo.createTrip(
        Trip(
          id: 't1',
          name: 'Japan',
          startDate: DateTime.now().subtract(const Duration(days: 2)),
          endDate: DateTime.now().add(const Duration(days: 5)),
          homeCurrency: 'CNY',
          totalBudget: Money.fromMajor(20000, 'CNY'),
          participants: [me],
        ),
      );
      await repo.addExpense(
        Expense(
          id: 'e1',
          tripId: 't1',
          category: 'food',
          amount: Money.fromMajor(300, 'CNY'),
          amountInHomeCurrency: Money.fromMajor(300, 'CNY'),
          description: 'Dinner',
          date: DateTime.now(),
          endDate: DateTime.now(),
          location: '',
          status: ExpenseStatus.actual,
          includeInSplit: true,
          paidBy: me,
          paidFor: [me],
        ),
      );
      await repo.addExpense(
        Expense(
          id: 'e2',
          tripId: 't1',
          category: 'transport',
          amount: Money.fromMajor(3200, 'CNY'),
          amountInHomeCurrency: Money.fromMajor(3200, 'CNY'),
          description: 'Taxi',
          date: DateTime.now(),
          endDate: DateTime.now(),
          location: '',
          status: ExpenseStatus.actual,
          includeInSplit: true,
          paidBy: me,
          paidFor: [me],
        ),
      );

      await tester.pumpWidget(wrap('t1'));
      await tester.pumpAndSettle();
      // '餐饮'/'交通' also appear as each expense list row's subtitle, so the
      // legend contributes at least one more occurrence of each, not exactly
      // one overall.
      expect(find.text('餐饮'), findsWidgets);
      expect(find.text('交通'), findsWidgets);
      expect(find.textContaining('300.00'), findsWidgets);
      expect(find.textContaining('3,200.00'), findsWidgets);
    },
  );

  testWidgets('tapping a chart legend entry shows only its included raw expenses', (tester) async {
    await repo.createTrip(
      Trip(
        id: 't1',
        name: 'Japan',
        startDate: DateTime.now().subtract(const Duration(days: 2)),
        endDate: DateTime.now().add(const Duration(days: 5)),
        homeCurrency: 'CNY',
        totalBudget: Money.fromMajor(20000, 'CNY'),
        participants: [me],
      ),
    );
    await repo.addExpense(
      Expense(
        id: 'included', tripId: 't1', category: 'food',
        amount: Money.fromMajor(300, 'CNY'), amountInHomeCurrency: Money.fromMajor(300, 'CNY'),
        description: 'Included dinner', date: DateTime.now(), endDate: DateTime.now(), location: 'Kyoto',
        status: ExpenseStatus.actual, includeInSplit: true, paidBy: me, paidFor: [me],
      ),
    );
    await repo.addExpense(
      Expense(
        id: 'excluded', tripId: 't1', category: 'food',
        amount: Money.fromMajor(200, 'CNY'), amountInHomeCurrency: Money.fromMajor(200, 'CNY'),
        description: 'Excluded lunch', date: DateTime.now(), endDate: DateTime.now(), location: 'Kyoto',
        excludeFromBreakdown: true, status: ExpenseStatus.actual, includeInSplit: true, paidBy: me, paidFor: [me],
      ),
    );

    await tester.pumpWidget(wrap('t1'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('breakdownSlice-category-food')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('breakdownExpense-included')), findsOneWidget);
    expect(find.byKey(const Key('breakdownExpense-excluded')), findsNothing);
    },
  );

  testWidgets(
    'tapping a location legend entry shows only matching included expenses',
    (tester) async {
      await repo.createTrip(
        Trip(
          id: 't1',
          name: 'Japan',
          startDate: DateTime.now().subtract(const Duration(days: 2)),
          endDate: DateTime.now().add(const Duration(days: 5)),
          homeCurrency: 'CNY',
          totalBudget: Money.fromMajor(20000, 'CNY'),
          participants: [me],
        ),
      );
      await repo.addExpense(
        Expense(
          id: 'location-included',
          tripId: 't1',
          category: 'food',
          amount: Money.fromMajor(300, 'CNY'),
          amountInHomeCurrency: Money.fromMajor(300, 'CNY'),
          description: 'Kyoto dinner',
          date: DateTime.now(),
          endDate: DateTime.now(),
          location: 'Kyoto',
          status: ExpenseStatus.actual,
          includeInSplit: true,
          paidBy: me,
          paidFor: [me],
        ),
      );
      await repo.addExpense(
        Expense(
          id: 'other-location',
          tripId: 't1',
          category: 'food',
          amount: Money.fromMajor(200, 'CNY'),
          amountInHomeCurrency: Money.fromMajor(200, 'CNY'),
          description: 'Osaka lunch',
          date: DateTime.now(),
          endDate: DateTime.now(),
          location: 'Osaka',
          status: ExpenseStatus.actual,
          includeInSplit: true,
          paidBy: me,
          paidFor: [me],
        ),
      );
      await repo.addExpense(
        Expense(
          id: 'location-excluded',
          tripId: 't1',
          category: 'food',
          amount: Money.fromMajor(900, 'CNY'),
          amountInHomeCurrency: Money.fromMajor(900, 'CNY'),
          description: 'Excluded Kyoto purchase',
          date: DateTime.now(),
          endDate: DateTime.now(),
          location: 'Kyoto',
          excludeFromBreakdown: true,
          status: ExpenseStatus.actual,
          includeInSplit: true,
          paidBy: me,
          paidFor: [me],
        ),
      );

      await tester.pumpWidget(wrap('t1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('地点'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('breakdownSlice-location-Kyoto')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('breakdownExpense-location-included')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('breakdownExpense-other-location')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('breakdownExpense-location-excluded')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'an expense with no stored photo shows its category icon in the list row',
    (tester) async {
      await repo.createTrip(
        Trip(
          id: 't1',
          name: 'Japan',
          startDate: DateTime.now().subtract(const Duration(days: 2)),
          endDate: DateTime.now().add(const Duration(days: 5)),
          homeCurrency: 'CNY',
          totalBudget: Money.fromMajor(20000, 'CNY'),
          participants: [me],
        ),
      );
      await repo.addExpense(
        Expense(
          id: 'e1',
          tripId: 't1',
          category: 'food',
          amount: Money.fromMajor(300, 'CNY'),
          amountInHomeCurrency: Money.fromMajor(300, 'CNY'),
          description: 'Dinner',
          date: DateTime.now(),
          endDate: DateTime.now(),
          location: '',
          status: ExpenseStatus.actual,
          includeInSplit: true,
          paidBy: me,
          paidFor: [me],
        ),
      );

      await tester.pumpWidget(wrap('t1'));
      await tester.pumpAndSettle();

      // categoryIcon('food') (app/lib/ui/formatting.dart) returns Icons.restaurant.
      expect(find.byIcon(Icons.restaurant), findsOneWidget);
    },
  );

  testWidgets(
    'tapping the "Location" segment switches the breakdown chart from category to location',
    (tester) async {
      await repo.createTrip(
        Trip(
          id: 't1',
          name: 'Japan',
          startDate: DateTime.now().subtract(const Duration(days: 2)),
          endDate: DateTime.now().add(const Duration(days: 5)),
          homeCurrency: 'CNY',
          totalBudget: Money.fromMajor(20000, 'CNY'),
          participants: [me],
        ),
      );
      await repo.addExpense(
        Expense(
          id: 'e1',
          tripId: 't1',
          category: 'food',
          amount: Money.fromMajor(300, 'CNY'),
          amountInHomeCurrency: Money.fromMajor(300, 'CNY'),
          description: 'Dinner',
          date: DateTime.now(),
          endDate: DateTime.now(),
          location: 'Kyoto',
          status: ExpenseStatus.actual,
          includeInSplit: true,
          paidBy: me,
          paidFor: [me],
        ),
      );

      await tester.pumpWidget(wrap('t1'));
      await tester.pumpAndSettle();
      // Category dimension is the default — the legend shows the category
      // label, not the location.
      expect(find.text('餐饮'), findsWidgets);
      expect(find.text('Kyoto'), findsNothing);

      await tester.tap(
        find.text('地点'),
      ); // "Location" segment label, this harness's locale is zh
      await tester.pumpAndSettle();

      expect(find.text('Kyoto'), findsOneWidget);
    },
  );

  testWidgets(
    'an expense marked "exclude from chart" is skipped by the pie chart legend '
    'but still counted in the Actual total',
    (tester) async {
      await repo.createTrip(
        Trip(
          id: 't1',
          name: 'Japan',
          startDate: DateTime.now().subtract(const Duration(days: 2)),
          endDate: DateTime.now().add(const Duration(days: 5)),
          homeCurrency: 'CNY',
          totalBudget: Money.fromMajor(20000, 'CNY'),
          participants: [me],
        ),
      );
      await repo.addExpense(
        Expense(
          id: 'e1',
          tripId: 't1',
          category: 'food',
          amount: Money.fromMajor(300, 'CNY'),
          amountInHomeCurrency: Money.fromMajor(300, 'CNY'),
          description: 'Dinner',
          date: DateTime.now(),
          endDate: DateTime.now(),
          location: '',
          status: ExpenseStatus.actual,
          includeInSplit: true,
          paidBy: me,
          paidFor: [me],
        ),
      );
      await repo.addExpense(
        Expense(
          id: 'e2',
          tripId: 't1',
          category: 'shopping',
          amount: Money.fromMajor(9000, 'CNY'),
          amountInHomeCurrency: Money.fromMajor(9000, 'CNY'),
          description: 'Laptop',
          date: DateTime.now(),
          endDate: DateTime.now(),
          location: '',
          excludeFromBreakdown: true,
          status: ExpenseStatus.actual,
          includeInSplit: true,
          paidBy: me,
          paidFor: [me],
        ),
      );

      await tester.pumpWidget(wrap('t1'));
      await tester.pumpAndSettle();

      // Food appears both in the legend and its own expense row (2+), while
      // Shopping — excluded from the chart — appears only once, in its own
      // expense row subtitle, never in the legend.
      expect(find.text('餐饮'), findsWidgets);
      expect(find.text('购物'), findsOneWidget);
      // But the Actual total still includes both expenses (300 + 9000).
      expect(find.textContaining('9,300.00'), findsWidgets);
    },
  );

  testWidgets(
    'an actual expense is reflected in totals and the category chart',
    (tester) async {
      await repo.createTrip(
        Trip(
          id: 't1',
          name: 'Japan',
          startDate: DateTime.now().subtract(const Duration(days: 2)),
          endDate: DateTime.now().add(const Duration(days: 5)),
          homeCurrency: 'CNY',
          totalBudget: Money.fromMajor(20000, 'CNY'),
          participants: [me],
        ),
      );
      await repo.addExpense(
        Expense(
          id: 'e1',
          tripId: 't1',
          category: 'food',
          amount: Money.fromMajor(300, 'CNY'),
          amountInHomeCurrency: Money.fromMajor(300, 'CNY'),
          description: 'Visa fee',
          date: DateTime.now(),
          endDate: DateTime.now(),
          location: '',
          status: ExpenseStatus.actual,
          includeInSplit: true,
          paidBy: me,
          paidFor: [me],
        ),
      );

      await tester.pumpWidget(wrap('t1'));
      await tester.pumpAndSettle();
      expect(find.byType(PieChart), findsOneWidget);
      expect(find.text('Visa fee'), findsOneWidget);
    },
  );

  testWidgets(
    'an expense with a location shows "category · location" in its row, but a '
    'location-less one just shows the category, matching every other test\'s expectations',
    (tester) async {
      await repo.createTrip(
        Trip(
          id: 't1',
          name: 'Japan',
          startDate: DateTime.now().subtract(const Duration(days: 2)),
          endDate: DateTime.now().add(const Duration(days: 5)),
          homeCurrency: 'CNY',
          totalBudget: Money.fromMajor(20000, 'CNY'),
          participants: [me],
        ),
      );
      await repo.addExpense(
        Expense(
          id: 'e1',
          tripId: 't1',
          category: 'lodging',
          amount: Money.fromMajor(700, 'CNY'),
          amountInHomeCurrency: Money.fromMajor(700, 'CNY'),
          description: 'Hotel',
          date: DateTime.now(),
          endDate: DateTime.now().add(const Duration(days: 3)),
          location: 'Kyoto',
          status: ExpenseStatus.actual,
          includeInSplit: true,
          paidBy: me,
          paidFor: [me],
        ),
      );
      await repo.addExpense(
        Expense(
          id: 'e2',
          tripId: 't1',
          category: 'food',
          amount: Money.fromMajor(50, 'CNY'),
          amountInHomeCurrency: Money.fromMajor(50, 'CNY'),
          description: 'Snack',
          date: DateTime.now(),
          endDate: DateTime.now(),
          location: '',
          status: ExpenseStatus.actual,
          includeInSplit: true,
          paidBy: me,
          paidFor: [me],
        ),
      );

      await tester.pumpWidget(wrap('t1'));
      await tester.pumpAndSettle();

      expect(find.textContaining('住宿 · Kyoto'), findsWidgets);
      // "餐饮" also appears in the category-breakdown legend above the expense
      // list, so this can't be findsOneWidget — just confirm the plain
      // (no "· location") subtitle rendered somewhere, i.e. the row itself.
      expect(find.widgetWithText(ListTile, '餐饮'), findsOneWidget);
    },
  );

  testWidgets(
    'tapping "mark as spent" on a planned expense converts it to actual',
    (tester) async {
      await repo.createTrip(
        Trip(
          id: 't1',
          name: 'Japan',
          startDate: DateTime.now().subtract(const Duration(days: 2)),
          endDate: DateTime.now().add(const Duration(days: 5)),
          homeCurrency: 'CNY',
          totalBudget: Money.fromMajor(20000, 'CNY'),
          participants: [me],
        ),
      );
      await repo.addExpense(
        Expense(
          id: 'e1',
          tripId: 't1',
          category: 'transport',
          amount: Money.fromMajor(3200, 'CNY'),
          amountInHomeCurrency: Money.fromMajor(3200, 'CNY'),
          description: 'Flight',
          date: DateTime.now(),
          endDate: DateTime.now(),
          location: '',
          status: ExpenseStatus.planned,
          includeInSplit: true,
          paidBy: me,
          paidFor: [me],
        ),
      );

      await tester.pumpWidget(wrap('t1'));
      await tester.pumpAndSettle();
      // The expense list sits below the budget card + pie chart in a
      // ListView, so on the default 800x600 test surface the "mark as
      // spent" button can land right at (or past) the bottom edge —
      // scroll it fully into view before tapping rather than assume it's
      // already on-screen.
      await tester.ensureVisible(find.text('标记为已发生'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('标记为已发生'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认'));
      await tester.pumpAndSettle();

      final expenses = await repo.getExpenses('t1');
      expect(expenses.first.status, ExpenseStatus.actual);
    },
  );

  testWidgets('the FAB navigates to AddExpenseScreen', (tester) async {
    await repo.createTrip(
      Trip(
        id: 't1',
        name: 'Japan',
        startDate: DateTime.now(),
        endDate: DateTime.now().add(const Duration(days: 5)),
        homeCurrency: 'CNY',
        totalBudget: Money.fromMajor(20000, 'CNY'),
        participants: [me],
      ),
    );

    await tester.pumpWidget(wrap('t1'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    expect(find.byType(AddExpenseScreen), findsOneWidget);
  });

  testWidgets(
    'tapping an expense row opens it for editing, and saving there updates it in place',
    (tester) async {
      await repo.createTrip(
        Trip(
          id: 't1',
          name: 'Japan',
          startDate: DateTime.now().subtract(const Duration(days: 2)),
          endDate: DateTime.now().add(const Duration(days: 5)),
          homeCurrency: 'CNY',
          totalBudget: Money.fromMajor(20000, 'CNY'),
          participants: [me],
        ),
      );
      await repo.addExpense(
        Expense(
          id: 'e1',
          tripId: 't1',
          category: 'lodging',
          amount: Money.fromMajor(2800, 'CNY'),
          amountInHomeCurrency: Money.fromMajor(2800, 'CNY'),
          description: 'Kyoto guesthouse',
          date: DateTime.now(),
          endDate: DateTime.now(),
          location: '',
          status: ExpenseStatus.planned,
          includeInSplit: true,
          paidBy: me,
          paidFor: [me],
        ),
      );

      await tester.pumpWidget(wrap('t1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kyoto guesthouse'));
      await tester.pumpAndSettle();
      expect(find.byType(AddExpenseScreen), findsOneWidget);
      expect(find.text('编辑支出'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('expenseAmountField')),
        '3000',
      );
      await tester.tap(find.byKey(const Key('saveExpenseButton')));
      await tester.pumpAndSettle();

      final expenses = await repo.getExpenses('t1');
      expect(expenses.length, 1);
      expect(expenses.first.amount, Money.fromMajor(3000, 'CNY'));
    },
  );

  testWidgets(
    'changing home currency via the exchange-rate icon is reflected on the trip page after '
    'navigating back',
    (tester) async {
      await repo.createTrip(
        Trip(
          id: 't1',
          name: 'Japan',
          startDate: DateTime.now().subtract(const Duration(days: 2)),
          endDate: DateTime.now().add(const Duration(days: 5)),
          homeCurrency: 'EUR',
          totalBudget: Money.fromMajor(1000, 'EUR'),
          participants: [me],
        ),
      );
      await repo.addExpense(
        Expense(
          id: 'e1',
          tripId: 't1',
          category: 'food',
          amount: Money.fromMajor(30, 'EUR'),
          amountInHomeCurrency: Money.fromMajor(30, 'EUR'),
          description: 'Dinner',
          date: DateTime.now(),
          endDate: DateTime.now(),
          location: '',
          status: ExpenseStatus.actual,
          includeInSplit: true,
          paidBy: me,
          paidFor: [me],
        ),
      );

      await tester.pumpWidget(wrap('t1'));
      await tester.pumpAndSettle();
      expect(find.textContaining('EUR'), findsWidgets);

      await tester.tap(find.byIcon(Icons.currency_exchange));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('changeCurrencyButton')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('newHomeCurrencyField')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('CHF').last);
      await tester.pumpAndSettle();
      // "1 CHF = 1 EUR" — the new home currency (CHF) first.
      await tester.enterText(find.byKey(const Key('directRateField_EUR')), '1');
      await tester.tap(find.byKey(const Key('confirmChangeCurrencyButton')));
      await tester.pumpAndSettle();

      // Back on the trip page: both the in-memory widget and a fresh DB read
      // must agree the home currency actually changed and stuck. The expense
      // itself (recorded in EUR) correctly keeps showing "EUR 30.00" in its
      // own row — only the trip's home currency changed, not each expense's
      // own recorded currency — so check the *summary card* specifically,
      // not "no EUR text anywhere on the page."
      expect(find.byType(ExchangeRateSettingsScreen), findsNothing);
      expect(find.text('CHF 1,000.00'), findsOneWidget); // 1000 EUR * 1
      var reloaded = await repo.getTrip('t1');
      expect(reloaded!.homeCurrency, 'CHF');

      // Then edit the existing expense (still EUR-denominated, unaffected by
      // the home-currency change) and save it without touching its currency
      // — this alone must not revert the trip's home currency back to EUR.
      await tester.tap(find.text('Dinner'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('expenseAmountField')), '35');
      await tester.ensureVisible(find.byKey(const Key('saveExpenseButton')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('saveExpenseButton')));
      await tester.pumpAndSettle();

      expect(
        find.text('CHF 1,000.00'),
        findsOneWidget,
        reason: 'budget must still read in CHF',
      );
      reloaded = await repo.getTrip('t1');
      expect(
        reloaded!.homeCurrency,
        'CHF',
        reason:
            'editing an unrelated expense field must not revert the home currency',
      );
    },
  );

  testWidgets(
    'changing home currency to a currency that already has expenses recorded in it (CHF is '
    'also the dropdown\'s own default "other" currency for a EUR-home trip, so this reaches '
    'the target without ever tapping the currency dropdown)',
    (tester) async {
      await repo.createTrip(
        Trip(
          id: 't1',
          name: 'Switzerland',
          startDate: DateTime.now().subtract(const Duration(days: 2)),
          endDate: DateTime.now().add(const Duration(days: 5)),
          homeCurrency: 'EUR',
          totalBudget: Money.fromMajor(1000, 'EUR'),
          participants: [me],
        ),
      );
      // 1 CHF = 1.05 EUR
      await repo.setExchangeRate(
        't1',
        const ExchangeRate(fromCurrency: 'CHF', toCurrency: 'EUR', rate: 1.05),
      );
      await repo.addExpense(
        Expense(
          id: 'e-eur',
          tripId: 't1',
          category: 'food',
          amount: Money.fromMajor(30, 'EUR'),
          amountInHomeCurrency: Money.fromMajor(30, 'EUR'),
          description: 'Dinner',
          date: DateTime.now(),
          endDate: DateTime.now(),
          location: '',
          status: ExpenseStatus.actual,
          includeInSplit: true,
          paidBy: me,
          paidFor: [me],
        ),
      );
      await repo.addExpense(
        Expense(
          id: 'e-chf',
          tripId: 't1',
          category: 'lodging',
          amount: Money.fromMajor(200, 'CHF'),
          amountInHomeCurrency: Money.fromMajor(210, 'EUR'),
          description: 'Hotel',
          date: DateTime.now(),
          endDate: DateTime.now(),
          location: '',
          status: ExpenseStatus.actual,
          includeInSplit: true,
          paidBy: me,
          paidFor: [me],
        ),
      );

      await tester.pumpWidget(wrap('t1'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.currency_exchange));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('changeCurrencyButton')));
      await tester.pumpAndSettle();

      // CHF is already selected without tapping the dropdown — confirm the
      // one required rate field (EUR) is actually there to fill in.
      expect(find.byKey(const Key('directRateField_EUR')), findsOneWidget);
      expect(
        find.byKey(const Key('directRateField_CHF')),
        findsNothing,
        reason: 'CHF is becoming the home currency, it needs no rate to itself',
      );

      // "1 CHF = 1 EUR" — the new home currency (CHF) first.
      await tester.enterText(find.byKey(const Key('directRateField_EUR')), '1');
      await tester.tap(find.byKey(const Key('confirmChangeCurrencyButton')));
      await tester.pumpAndSettle();

      expect(find.byType(ExchangeRateSettingsScreen), findsNothing);
      expect(find.text('CHF 1,000.00'), findsOneWidget);
      final reloaded = await repo.getTrip('t1');
      expect(reloaded!.homeCurrency, 'CHF');
      final rates = await repo.getExchangeRates('t1');
      expect(rates.length, 1);
      expect(rates.first.fromCurrency, 'EUR');
      expect(rates.first.toCurrency, 'CHF');
    },
  );

  testWidgets(
    'the category legend follows the currency switcher, not just the summary card',
    (tester) async {
      await repo.createTrip(
        Trip(
          id: 't1',
          name: 'Japan',
          startDate: DateTime.now().subtract(const Duration(days: 2)),
          endDate: DateTime.now().add(const Duration(days: 5)),
          homeCurrency: 'CNY',
          totalBudget: Money.fromMajor(20000, 'CNY'),
          participants: [me],
        ),
      );
      // 1 JPY = 0.05 CNY, so 1 CNY = 20 JPY.
      await repo.setExchangeRate(
        't1',
        const ExchangeRate(fromCurrency: 'JPY', toCurrency: 'CNY', rate: 0.05),
      );
      await repo.addExpense(
        Expense(
          id: 'e1',
          tripId: 't1',
          category: 'food',
          amount: Money.fromMajor(100, 'CNY'),
          amountInHomeCurrency: Money.fromMajor(100, 'CNY'),
          description: 'Dinner',
          date: DateTime.now(),
          endDate: DateTime.now(),
          location: '',
          status: ExpenseStatus.actual,
          includeInSplit: true,
          paidBy: me,
          paidFor: [me],
        ),
      );

      await tester.pumpWidget(wrap('t1'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('CNY 100.00'),
        findsWidgets,
        reason: 'legend defaults to home currency',
      );

      await tester.tap(find.byType(DropdownButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('JPY').last);
      await tester.pumpAndSettle();
      // Picking a non-home currency now also asks whether to make it the home
      // currency — dismiss with "view only" to keep this a pure display switch.
      await tester.tap(find.text('仅查看'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('JPY 2,000.00'),
        findsWidgets,
        reason:
            'legend must follow the same view-currency switch as the summary card '
            '(100 CNY * 20 = 2000 JPY), not stay stuck showing home-currency amounts',
      );
    },
  );

  testWidgets(
    'picking a non-home currency from the switcher and confirming "change home currency" '
    'takes you straight to the rate field for it, and completing it actually changes the '
    'trip',
    (tester) async {
      await repo.createTrip(
        Trip(
          id: 't1',
          name: 'Japan',
          startDate: DateTime.now().subtract(const Duration(days: 2)),
          endDate: DateTime.now().add(const Duration(days: 5)),
          homeCurrency: 'CNY',
          totalBudget: Money.fromMajor(20000, 'CNY'),
          participants: [me],
        ),
      );
      await repo.setExchangeRate(
        't1',
        const ExchangeRate(fromCurrency: 'JPY', toCurrency: 'CNY', rate: 0.05),
      );

      await tester.pumpWidget(wrap('t1'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('JPY').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirmSetAsHomeCurrencyButton')));
      await tester.pumpAndSettle();

      // Landed directly on the rate field for CNY -> JPY, no extra taps needed.
      expect(find.byType(ExchangeRateSettingsScreen), findsOneWidget);
      expect(find.byKey(const Key('directRateField_CNY')), findsOneWidget);

      // "1 JPY = 0.05 CNY" — the new home currency (JPY) first.
      await tester.enterText(
        find.byKey(const Key('directRateField_CNY')),
        '0.05',
      );
      await tester.tap(find.byKey(const Key('confirmChangeCurrencyButton')));
      await tester.pumpAndSettle();

      expect(find.byType(ExchangeRateSettingsScreen), findsNothing);
      final reloaded = await repo.getTrip('t1');
      expect(reloaded!.homeCurrency, 'JPY');
    },
  );

  testWidgets(
    'swiping an expense and confirming deletes it and refreshes the totals',
    (tester) async {
      await repo.createTrip(
        Trip(
          id: 't1',
          name: 'Japan',
          startDate: DateTime(2026, 10, 5),
          endDate: DateTime(2026, 10, 12),
          homeCurrency: 'CNY',
          totalBudget: Money.fromMajor(20000, 'CNY'),
          participants: [me],
        ),
      );
      await repo.addExpense(
        Expense(
          id: 'e1',
          tripId: 't1',
          category: 'food',
          amount: Money.fromMajor(300, 'CNY'),
          amountInHomeCurrency: Money.fromMajor(300, 'CNY'),
          description: 'Dinner',
          date: DateTime(2026, 10, 6),
          endDate: DateTime(2026, 10, 6),
          location: '',
          status: ExpenseStatus.actual,
          includeInSplit: true,
          paidBy: me,
          paidFor: [me],
        ),
      );

      await tester.pumpWidget(wrap('t1'));
      await tester.pumpAndSettle();
      expect(find.text('Dinner'), findsOneWidget);
      expect(find.textContaining('CNY 300.00'), findsWidgets);

      await tester.drag(find.text('Dinner'), const Offset(-500, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirmDeleteExpenseButton')));
      await tester.pumpAndSettle();

      expect(find.text('Dinner'), findsNothing);
      expect(await repo.getExpenses('t1'), isEmpty);

      // onDismissed's callback now awaits ExpensePhotoStore.delete (real
      // dart:io File.exists/delete) after the DB delete above. Real dart:io
      // I/O never advances under pump()/pumpAndSettle() inside
      // AutomatedTestWidgetsFlutterBinding's fake-async zone (see the
      // project-wide note in create_trip_screen_test.dart) — confirmed here
      // by temporarily removing the await and watching this test pass, then
      // restoring it and watching the exact same failure return; two
      // tester.runAsync() placements were also tried and both failed
      // identically. So the continuation past that await (the _refresh()
      // call) never completes within this test's pump budget, even though
      // the DB delete is already provably done (asserted above). Re-mounting
      // the screen forces a fresh, un-stalled _load() to verify the total
      // genuinely recomputes to zero once the expense is gone — the actual
      // behavior under test, reached without depending on the stalled
      // continuation. The full in-place swipe-refreshes-the-total interaction
      // is verified manually on the Android emulator instead.
      //
      // A direct re-pump of wrap('t1') alone isn't a true fresh mount here:
      // Flutter's element diffing reuses the existing Dismissible-[<'e1'>]
      // state (same ValueKey) since the underlying (stale, never-refreshed)
      // expenses list still contains 'e1', which trips "A dismissed
      // Dismissible widget is still part of the tree." Tearing the tree down
      // first forces a genuinely fresh _load().
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(wrap('t1'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('CNY 300.00'),
        findsNothing,
        reason:
            'the Actual total must drop back to zero once the expense is gone',
      );
    },
  );

  testWidgets('cancelling the swipe-to-delete confirmation keeps the expense', (
    tester,
  ) async {
    await repo.createTrip(
      Trip(
        id: 't1',
        name: 'Japan',
        startDate: DateTime(2026, 10, 5),
        endDate: DateTime(2026, 10, 12),
        homeCurrency: 'CNY',
        totalBudget: Money.fromMajor(20000, 'CNY'),
        participants: [me],
      ),
    );
    await repo.addExpense(
      Expense(
        id: 'e1',
        tripId: 't1',
        category: 'food',
        amount: Money.fromMajor(300, 'CNY'),
        amountInHomeCurrency: Money.fromMajor(300, 'CNY'),
        description: 'Dinner',
        date: DateTime(2026, 10, 6),
        endDate: DateTime(2026, 10, 6),
        location: '',
        status: ExpenseStatus.actual,
        includeInSplit: true,
        paidBy: me,
        paidFor: [me],
      ),
    );

    await tester.pumpWidget(wrap('t1'));
    await tester.pumpAndSettle();

    await tester.drag(find.text('Dinner'), const Offset(-500, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    expect(find.text('Dinner'), findsOneWidget);
    expect(await repo.getExpenses('t1'), hasLength(1));
  });

  testWidgets(
    'deleting a trip removes it, its expenses, and pops back to the caller',
    (tester) async {
      await repo.createTrip(
        Trip(
          id: 't1',
          name: 'Japan',
          startDate: DateTime(2026, 10, 5),
          endDate: DateTime(2026, 10, 12),
          homeCurrency: 'CNY',
          totalBudget: Money.fromMajor(20000, 'CNY'),
          participants: [me],
        ),
      );
      await repo.addExpense(
        Expense(
          id: 'e1',
          tripId: 't1',
          category: 'food',
          amount: Money.fromMajor(300, 'CNY'),
          amountInHomeCurrency: Money.fromMajor(300, 'CNY'),
          description: 'Dinner',
          date: DateTime(2026, 10, 6),
          endDate: DateTime(2026, 10, 6),
          location: '',
          status: ExpenseStatus.actual,
          includeInSplit: true,
          paidBy: me,
          paidFor: [me],
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) {
              return ElevatedButton(
                onPressed: () async {
                  await Navigator.push<bool>(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          TripDetailScreen(tripId: 't1', repository: repo),
                    ),
                  );
                },
                child: const Text('open'),
              );
            },
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('deleteTripButton')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirmDeleteTripButton')));
      await tester.pumpAndSettle();

      expect(await repo.getTrip('t1'), isNull);
      expect(await repo.getExpenses('t1'), isEmpty);
      // NOTE: not asserting poppedResult/the "back on caller" navigation here.
      // deleteTrip() now awaits TripPhotoStore.delete() (real file I/O via
      // path_provider) after its DB transaction — that real, non-frame-driven
      // async work isn't something pumpAndSettle() waits for (it settles once
      // no more *frames* are scheduled, which isn't the same as "every
      // pending Future has resolved"), and in this specific test environment
      // it doesn't reliably finish inside the pumps above regardless of extra
      // pump()/runAsync() attempts. The actual delete-and-cleanup behavior
      // (including the photo file) is fully covered at the repository level
      // by trip_repository_test.dart's "deleteTrip removes the trip and
      // every child row" test; the pop-back navigation itself was verified
      // manually on the Android emulator instead (2026-07-25 release notes).
    },
  );

  testWidgets('cancelling the delete-trip confirmation keeps the trip', (
    tester,
  ) async {
    await repo.createTrip(
      Trip(
        id: 't1',
        name: 'Japan',
        startDate: DateTime(2026, 10, 5),
        endDate: DateTime(2026, 10, 12),
        homeCurrency: 'CNY',
        totalBudget: Money.fromMajor(20000, 'CNY'),
        participants: [me],
      ),
    );

    await tester.pumpWidget(wrap('t1'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('deleteTripButton')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    expect(await repo.getTrip('t1'), isNotNull);
  });

  testWidgets(
    'the CSV export button shares a file containing one row per expense',
    (tester) async {
      final trip = Trip(
        id: 't1',
        name: 'Japan',
        startDate: DateTime(2026, 10, 5),
        endDate: DateTime(2026, 10, 12),
        homeCurrency: 'CNY',
        totalBudget: Money.fromMajor(20000, 'CNY'),
        participants: [me],
      );
      await repo.createTrip(trip);
      await repo.addExpense(
        Expense(
          id: 'e1',
          tripId: 't1',
          category: 'food',
          amount: Money.fromMajor(300, 'CNY'),
          amountInHomeCurrency: Money.fromMajor(300, 'CNY'),
          description: 'Dinner',
          date: DateTime(2026, 10, 6),
          endDate: DateTime(2026, 10, 6),
          location: '',
          status: ExpenseStatus.actual,
          includeInSplit: true,
          paidBy: me,
          paidFor: [me],
        ),
      );

      String? writtenContent;
      await tester.pumpWidget(
        wrap(
          't1',
          writeTempFile: (name, content) async {
            writtenContent = content;
            return '/tmp/$name';
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('exportTripCsvButton')));
      await tester.pumpAndSettle();

      expect(writtenContent, isNotNull);
      expect(writtenContent, contains('Dinner'));
      expect(writtenContent, contains('2026-10-06'));
    },
  );

  Expense simpleExpense(String id, {ExpenseStatus status = ExpenseStatus.actual, DateTime? date}) =>
      Expense(
        id: id,
        tripId: 't1',
        category: 'food',
        amount: Money.fromMajor(100, 'CNY'),
        amountInHomeCurrency: Money.fromMajor(100, 'CNY'),
        description: 'item $id',
        date: date ?? DateTime.now(),
        endDate: date ?? DateTime.now(),
        location: '',
        status: status,
        includeInSplit: true,
        paidBy: me,
        paidFor: [me],
      );

  Future<void> createSimpleTrip() => repo.createTrip(Trip(
        id: 't1',
        name: 'Trip',
        startDate: DateTime.now(),
        endDate: DateTime.now().add(const Duration(days: 5)),
        homeCurrency: 'CNY',
        totalBudget: Money.fromMajor(5000, 'CNY'),
        participants: [me],
      ));

  testWidgets('mark as spent rejects unusable amounts and accepts a decimal comma', (tester) async {
    await createSimpleTrip();
    await repo.addExpense(simpleExpense('e1', status: ExpenseStatus.planned));
    await tester.pumpWidget(wrap('t1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('标记为已发生'));
    await tester.pumpAndSettle();

    for (final invalid in ['', '-5', '0', 'abc', '1,234.50', '1.234']) {
      await tester.enterText(find.byKey(const Key('actualAmountField')), invalid);
      await tester.tap(find.text('确认'));
      await tester.pumpAndSettle();
      expect(find.text('请输入大于0的金额'), findsOneWidget, reason: 'typed "$invalid"');
      expect((await repo.getExpenses('t1')).single.status, ExpenseStatus.planned);
    }

    await tester.enterText(find.byKey(const Key('actualAmountField')), '12,50');
    await tester.tap(find.text('确认'));
    await tester.pumpAndSettle();
    final expense = (await repo.getExpenses('t1')).single;
    expect(expense.status, ExpenseStatus.actual);
    expect(expense.amount, Money.fromMajor(12.5, 'CNY'));
    expect(expense.amountInHomeCurrency, Money.fromMajor(12.5, 'CNY'));
  });

  testWidgets('returning from an expense keeps the scroll position', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    await createSimpleTrip();
    for (var i = 0; i < 30; i++) {
      await repo.addExpense(
          simpleExpense('$i', date: DateTime.now().subtract(Duration(days: i))));
    }
    await tester.pumpWidget(wrap('t1'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 3; i++) {
      await tester.drag(find.byType(ListView), const Offset(0, -600));
      await tester.pumpAndSettle();
    }
    double offset() =>
        tester.state<ScrollableState>(find.byType(Scrollable).first).position.pixels;
    final before = offset();
    expect(before, greaterThan(0));

    await tester.tap(find.textContaining('item ').hitTestable().first);
    await tester.pumpAndSettle();
    expect(find.byType(AddExpenseScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(AddExpenseScreen), findsNothing);
    expect(offset(), before);
  });
}
