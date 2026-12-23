import 'dart:io';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:travelspendplus/services/expense_photo_store.dart';
import '../test_helpers/fake_path_provider.dart';
import 'package:travelspendplus/domain/expense_category.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:travelspendplus/l10n/app_localizations.dart';
import 'package:travelspendplus/domain/exchange_rate.dart';
import 'package:travelspendplus/domain/money.dart';
import 'package:travelspendplus/domain/participant.dart';
import 'package:travelspendplus/domain/trip.dart';
import 'package:travelspendplus/domain/expense.dart';
import 'package:travelspendplus/persistence/database.dart' hide Trip, Participant, Expense;
import 'package:travelspendplus/persistence/trip_repository.dart';
import 'package:travelspendplus/services/live_rate_service.dart';
import 'package:travelspendplus/ui/add_expense_screen.dart';

void main() {
  late AppDatabase db;
  late TripRepository repo;
  late Trip trip;

  setUp(() async {
    db = AppDatabase.memory();
    repo = TripRepository(db);
    trip = Trip(
      id: 't1',
      name: 'Japan',
      startDate: DateTime(2026, 10, 5),
      endDate: DateTime(2026, 10, 12),
      homeCurrency: 'CNY',
      totalBudget: Money.fromMajor(20000, 'CNY'),
      participants: [const Participant(id: 'p1', name: 'Me')],
    );
    await repo.createTrip(trip);

    // The form (category, amount, currency, description, location, date,
    // end date, status, save button — plus an exchange-rate field and its
    // market-rate helper when a foreign currency needs one) is taller than
    // the default 800x600 test viewport. Every test in this file eventually
    // taps the save button, so fix the viewport once here instead of
    // scrolling to it individually in each test.
    final view = TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher.views.first;
    view.physicalSize = const Size(1080, 2400);
    view.devicePixelRatio = 1.0;
    addTearDown(view.resetPhysicalSize);
    addTearDown(view.resetDevicePixelRatio);
  });

  tearDown(() async => db.close());

  Widget wrap({
    Expense? existingExpense,
    LiveRateService? liveRateService,
    Future<XFile?> Function()? pickImage,
  }) => MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: AddExpenseScreen(
          trip: trip,
          repository: repo,
          existingExpense: existingExpense,
          liveRateService: liveRateService,
          pickImage: pickImage ?? () async => null,
        ),
      );

  testWidgets('new expenses omit hidden categories and use custom labels and icons', (tester) async {
    await repo.saveCategorySetting('t1', const CategorySetting(key: 'food', hidden: true));
    await repo.saveCategorySetting('t1', const CategorySetting(key: 'drinks', displayName: 'Coffee', iconKey: 'shopping'));
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('expenseCategoryField')));
    await tester.pumpAndSettle();
    expect(find.text('餐饮'), findsNothing);
    expect(find.text('Coffee'), findsOneWidget);
    await tester.tap(find.text('Coffee'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('expenseAmountField')), '25');
    await tester.tap(find.byKey(const Key('saveExpenseButton')));
    await tester.pumpAndSettle();
    expect((await repo.getExpenses('t1')).single.category, 'drinks');
  });

  testWidgets('long category names fit the dropdown on a small phone', (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    await repo.saveCategorySetting('t1', const CategorySetting(
      key: 'food', displayName: 'A very long category name for meals and snacks during the trip',
    ));
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('expenseCategoryField')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('filling a valid home-currency expense saves it as actual by default',
      (tester) async {
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('expenseCategoryField')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('餐饮').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('expenseAmountField')), '300');
    await tester.enterText(find.byKey(const Key('expenseDescriptionField')), 'Visa fee');
    await tester.tap(find.byKey(const Key('saveExpenseButton')));
    await tester.pumpAndSettle();

    final expenses = await repo.getExpenses('t1');
    expect(expenses.length, 1);
    expect(expenses.first.category, 'food');
    expect(expenses.first.amount, Money.fromMajor(300, 'CNY'));
    expect(expenses.first.status, ExpenseStatus.actual);
    expect(expenses.first.paidBy.id, 'p1');
    expect(expenses.first.paidFor.map((p) => p.id).toList(), ['p1']);
    expect(expenses.first.location, '', reason: 'left untouched, location defaults to empty');
    expect(expenses.first.endDate, expenses.first.date,
        reason: 'left untouched, endDate defaults to the same single day as date');
  });

  testWidgets('the expense form labels both ends of a date range clearly',
      (tester) async {
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();

    expect(find.text('开始日期'), findsOneWidget);
    expect(find.text('结束日期'), findsOneWidget);
  });

  testWidgets('the expense form keeps its save action above system insets', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 600);
    tester.view.padding = const FakeViewPadding(bottom: 48);
    addTearDown(tester.view.resetPadding);
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();

    final save = find.byKey(const Key('saveExpenseButton'));
    await tester.scrollUntilVisible(
      save, 200,
      scrollable: find.descendant(
        of: find.byType(ListView), matching: find.byType(Scrollable),
      ).first,
    );
    await tester.pumpAndSettle();
    expect(tester.getBottomRight(save).dy, lessThanOrEqualTo(552));
  });

  testWidgets('filling in a location persists it on the expense', (tester) async {
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('expenseCategoryField')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('住宿').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('expenseAmountField')), '700');
    await tester.enterText(find.byKey(const Key('expenseLocationField')), 'Paris');
    await tester.tap(find.byKey(const Key('saveExpenseButton')));
    await tester.pumpAndSettle();

    final expenses = await repo.getExpenses('t1');
    expect(expenses.single.location, 'Paris');
  });

  testWidgets('excludeFromBreakdown defaults to false, and checking the box persists true',
      (tester) async {
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('expenseCategoryField')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('购物').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('expenseAmountField')), '900');
    await tester.tap(find.byKey(const Key('excludeFromBreakdownCheckbox')));
    await tester.tap(find.byKey(const Key('saveExpenseButton')));
    await tester.pumpAndSettle();

    final expenses = await repo.getExpenses('t1');
    expect(expenses.single.excludeFromBreakdown, isTrue);
    },
  );

  testWidgets('date range allocates automatically without a spread checkbox', (
    tester,
  ) async {
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('expenseCategoryField')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('住宿').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('expenseAmountField')), '900');
    expect(find.byKey(const Key('spreadAcrossDaysCheckbox')), findsNothing);
    await tester.tap(find.byKey(const Key('saveExpenseButton')));
    await tester.pumpAndSettle();

    expect((await repo.getExpenses('t1')).single.spreadAcrossDays, isFalse);
  });

  testWidgets('choosing Planned status saves a planned expense', (tester) async {
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('expenseCategoryField')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('交通').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('expenseAmountField')), '3200');
    await tester.tap(find.text('计划中'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('saveExpenseButton')));
    await tester.pumpAndSettle();

    final expenses = await repo.getExpenses('t1');
    expect(expenses.first.status, ExpenseStatus.planned);
    expect(expenses.first.includeInSplit, isTrue);
  });

  testWidgets('an unknown foreign currency prompts for its exchange rate and saves it for reuse',
      (tester) async {
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('expenseCategoryField')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('住宿').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('expenseAmountField')), '10000');
    await tester.tap(find.byKey(const Key('expenseCurrencyField')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('JPY').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('expenseExchangeRateField')), findsOneWidget);
    // Field prompts "1 CNY = ? JPY" — 20 is the same effective rate as the
    // old "1 JPY = 0.05 CNY" direction (10000 JPY / 20 = 500 CNY).
    await tester.enterText(find.byKey(const Key('expenseExchangeRateField')), '20');
    // With every field visible (category, amount, currency, exchange rate,
    // market-rate helper, description, date, status), the form is now tall
    // enough that the save button sits beyond the ListView sliver's layout
    // cache extent — it has no geometry yet, so a plain ensureVisible can't
    // locate it to scroll to it. scrollUntilVisible instead drags the list
    // in increments, re-checking after each one, which works even when the
    // target isn't laid out at all until scrolled near.
    await tester.scrollUntilVisible(
      find.byKey(const Key('saveExpenseButton')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('saveExpenseButton')));
    await tester.pumpAndSettle();

    final expenses = await repo.getExpenses('t1');
    expect(expenses.first.amount, Money.fromMajor(10000, 'JPY'));
    expect(expenses.first.amountInHomeCurrency.major, closeTo(500, 0.01));
    final rates = await repo.getExchangeRates('t1');
    expect(rates.length, 1);
    expect(rates.first.fromCurrency, 'JPY');
  });

  testWidgets('checking and accepting the market rate fills in the exchange rate field',
      (tester) async {
    final liveRateService = LiveRateService(
      client: MockClient((request) async =>
          http.Response('{"amount":1,"base":"CNY","date":"2026-07-25","rates":{"JPY":20.3}}', 200)),
    );
    await tester.pumpWidget(wrap(liveRateService: liveRateService));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('expenseCategoryField')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('住宿').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('expenseAmountField')), '10000');
    await tester.tap(find.byKey(const Key('expenseCurrencyField')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('JPY').last);
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('checkMarketRateButton')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('checkMarketRateButton')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('expenseExchangeRateField')), findsOneWidget);
    expect(
        tester.widget<TextFormField>(find.byKey(const Key('expenseExchangeRateField'))).controller?.text,
        isEmpty,
        reason: 'checking the market rate must not auto-fill before it is accepted');

    await tester.tap(find.byKey(const Key('acceptMarketRateButton')));
    await tester.pumpAndSettle();
    expect(
        tester.widget<TextFormField>(find.byKey(const Key('expenseExchangeRateField'))).controller?.text,
        '20.3');
  });

  testWidgets('adding a new category via "+ Add category" selects and persists it',
      (tester) async {
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('expenseCategoryField')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('添加分类').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('newCategoryNameField')), 'Souvenirs');
    await tester.tap(find.byKey(const Key('confirmAddCategoryButton')));
    await tester.pumpAndSettle();

    expect(find.text('Souvenirs'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('expenseAmountField')), '50');
    await tester.tap(find.byKey(const Key('saveExpenseButton')));
    await tester.pumpAndSettle();

    final expenses = await repo.getExpenses('t1');
    expect(expenses.single.category, 'Souvenirs');
    expect(await repo.getCustomCategories('t1'), ['Souvenirs']);
  });

  testWidgets('a previously-added custom category is offered again on a fresh screen',
      (tester) async {
    await repo.addCustomCategory('t1', 'Souvenirs');

    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('expenseCategoryField')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Souvenirs').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('expenseAmountField')), '20');
    await tester.tap(find.byKey(const Key('saveExpenseButton')));
    await tester.pumpAndSettle();

    final expenses = await repo.getExpenses('t1');
    expect(expenses.single.category, 'Souvenirs');
    expect(await repo.getCustomCategories('t1'), ['Souvenirs'],
        reason: 'picking an existing custom category must not add a duplicate row');
  });

  testWidgets('adding a category name that collides with a built-in key shows an error',
      (tester) async {
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('expenseCategoryField')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('添加分类').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('newCategoryNameField')), 'food');
    await tester.tap(find.byKey(const Key('confirmAddCategoryButton')));
    await tester.pumpAndSettle();

    expect(find.text('这个分类已经存在了'), findsOneWidget);
    expect(await repo.getCustomCategories('t1'), isEmpty);
  });

  testWidgets('an empty category name shows an error instead of adding a blank category',
      (tester) async {
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('expenseCategoryField')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('添加分类').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirmAddCategoryButton')));
    await tester.pumpAndSettle();

    expect(find.text('请输入分类名称'), findsOneWidget);
    expect(await repo.getCustomCategories('t1'), isEmpty);
  });

  testWidgets(
      'cancelling the add-category dialog keeps the previously selected category, not the "add" placeholder',
      (tester) async {
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('expenseCategoryField')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('餐饮').last);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('expenseCategoryField')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('添加分类').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    expect(find.text('餐饮'), findsOneWidget);
    expect(await repo.getCustomCategories('t1'), isEmpty);
  });

  testWidgets('empty category shows a validation error and does not save', (tester) async {
    await tester.pumpWidget(wrap());
    await tester.enterText(find.byKey(const Key('expenseAmountField')), '30');
    await tester.tap(find.byKey(const Key('saveExpenseButton')));
    await tester.pumpAndSettle();

    expect(find.text('请选择类别'), findsOneWidget);
    expect(await repo.getExpenses('t1'), isEmpty);
  });

  testWidgets('an amount that rounds to 0 minor units (e.g. 0.001) fails validation instead of '
      'silently saving as a 0-value expense', (tester) async {
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('expenseCategoryField')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('餐饮').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('expenseAmountField')), '0.001');
    await tester.tap(find.byKey(const Key('saveExpenseButton')));
    await tester.pumpAndSettle();

    expect(find.text('请输入大于0的金额'), findsOneWidget);
    expect(await repo.getExpenses('t1'), isEmpty);
  });

  testWidgets('edit mode pre-fills every field from the existing expense', (tester) async {
    final me = trip.participants.first;
    final existing = Expense(
      id: 'e1',
      tripId: 't1',
      category: 'lodging',
      amount: Money.fromMajor(2800, 'CNY'),
      amountInHomeCurrency: Money.fromMajor(2800, 'CNY'),
      description: 'Kyoto guesthouse',
      date: DateTime(2026, 10, 6),
      endDate: DateTime(2026, 10, 9),
      location: 'Kyoto',
      excludeFromBreakdown: true,
      status: ExpenseStatus.planned,
      includeInSplit: true,
      paidBy: me,
      paidFor: [me],
    );
    await repo.addExpense(existing);

    await tester.pumpWidget(wrap(existingExpense: existing));
    await tester.pumpAndSettle();

    expect(find.text('编辑支出'), findsOneWidget); // AppBar title, not "记一笔"
    expect(find.text('住宿'), findsOneWidget); // pre-selected category label
    expect(find.text('2800.0'), findsOneWidget); // amount field
    expect(find.text('Kyoto guesthouse'), findsOneWidget);
    expect(find.text('Kyoto'), findsOneWidget); // pre-filled location field
    final checkbox =
        tester.widget<CheckboxListTile>(find.byKey(const Key('excludeFromBreakdownCheckbox')));
    expect(checkbox.value, isTrue);
    expect(find.text('保存修改'), findsOneWidget); // save button says "save changes", not "记一笔的保存"
  });

  testWidgets('edit mode saves via updateExpense, keeping the same id and not creating a second row',
      (tester) async {
    final me = trip.participants.first;
    final existing = Expense(
      id: 'e1',
      tripId: 't1',
      category: 'lodging',
      amount: Money.fromMajor(2800, 'CNY'),
      amountInHomeCurrency: Money.fromMajor(2800, 'CNY'),
      description: 'Kyoto guesthouse',
      date: DateTime(2026, 10, 6),
      endDate: DateTime(2026, 10, 6),
      createdAt: DateTime.utc(2026, 1, 2, 3, 4, 5, 678, 9),
      location: '',
      status: ExpenseStatus.planned,
      includeInSplit: true,
      paidBy: me,
      paidFor: [me],
    );
    await repo.addExpense(existing);

    await tester.pumpWidget(wrap(existingExpense: existing));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('expenseAmountField')), '3100');
    await tester.enterText(
        find.byKey(const Key('expenseDescriptionField')), 'Kyoto guesthouse (extra night)');
    await tester.tap(find.byKey(const Key('saveExpenseButton')));
    await tester.pumpAndSettle();

    final expenses = await repo.getExpenses('t1');
    expect(expenses.length, 1, reason: 'editing must update the row, not add a second one');
    expect(expenses.first.id, 'e1');
    expect(expenses.first.amount, Money.fromMajor(3100, 'CNY'));
    expect(expenses.first.description, 'Kyoto guesthouse (extra night)');
      expect(
        expenses.first.createdAt,
        DateTime.utc(2026, 1, 2, 3, 4, 5, 678, 9),
        reason: 'editing must retain the original creation time for list sorting',
      );
    expect(expenses.first.category, 'lodging', reason: 'untouched fields must be preserved');
    expect(expenses.first.status, ExpenseStatus.planned, reason: 'untouched fields must be preserved');
  });

  testWidgets(
      'editing an unrelated field on a foreign-currency expense preserves the exchange rate locked in at recording time',
      (tester) async {
    final me = trip.participants.first;
    // Recorded at 1 JPY = 0.05 CNY: 10000 JPY -> 500 CNY.
    await repo.setExchangeRate('t1', const ExchangeRate(fromCurrency: 'JPY', toCurrency: 'CNY', rate: 0.05));
    final existing = Expense(
      id: 'e1',
      tripId: 't1',
      category: 'transport',
      amount: Money.fromMajor(10000, 'JPY'),
      amountInHomeCurrency: Money.fromMajor(500, 'CNY'),
      description: 'Flight',
      date: DateTime(2026, 10, 6),
      endDate: DateTime(2026, 10, 6),
      location: '',
      status: ExpenseStatus.actual,
      includeInSplit: true,
      paidBy: me,
      paidFor: [me],
    );
    await repo.addExpense(existing);

    // The trip's JPY rate changes later (e.g. a different expense recorded
    // afterwards at a new rate) — this must NOT retroactively change what
    // the 10000 JPY flight above is worth in CNY.
    await repo.setExchangeRate('t1', const ExchangeRate(fromCurrency: 'JPY', toCurrency: 'CNY', rate: 0.04));

    await tester.pumpWidget(wrap(existingExpense: existing));
    await tester.pumpAndSettle();
    // Only touch an unrelated field — amount and currency stay as they were.
    await tester.enterText(find.byKey(const Key('expenseDescriptionField')), 'Flight (updated note)');
    await tester.tap(find.byKey(const Key('saveExpenseButton')));
    await tester.pumpAndSettle();

    final expenses = await repo.getExpenses('t1');
    expect(expenses.first.amount, Money.fromMajor(10000, 'JPY'));
    expect(expenses.first.amountInHomeCurrency.major, closeTo(500, 0.01),
        reason: 'must stay locked to the 0.05 rate in effect when this expense was recorded, '
            'not silently jump to 400 (10000 * the now-current 0.04 rate)');
  });

  testWidgets('editing the amount of a foreign-currency expense rescales proportionally from its own locked rate',
      (tester) async {
    final me = trip.participants.first;
    await repo.setExchangeRate('t1', const ExchangeRate(fromCurrency: 'JPY', toCurrency: 'CNY', rate: 0.05));
    final existing = Expense(
      id: 'e1',
      tripId: 't1',
      category: 'transport',
      amount: Money.fromMajor(10000, 'JPY'),
      amountInHomeCurrency: Money.fromMajor(500, 'CNY'),
      description: 'Flight',
      date: DateTime(2026, 10, 6),
      endDate: DateTime(2026, 10, 6),
      location: '',
      status: ExpenseStatus.actual,
      includeInSplit: true,
      paidBy: me,
      paidFor: [me],
    );
    await repo.addExpense(existing);
    // Rate table moves on; the edit below must still use the *original*
    // 500/10000 = 0.05 ratio implied by this expense's own recorded values.
    await repo.setExchangeRate('t1', const ExchangeRate(fromCurrency: 'JPY', toCurrency: 'CNY', rate: 0.04));

    await tester.pumpWidget(wrap(existingExpense: existing));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('expenseAmountField')), '20000'); // double the JPY amount
    await tester.tap(find.byKey(const Key('saveExpenseButton')));
    await tester.pumpAndSettle();

    final expenses = await repo.getExpenses('t1');
    expect(expenses.first.amount, Money.fromMajor(20000, 'JPY'));
    expect(expenses.first.amountInHomeCurrency.major, closeTo(1000, 0.01),
        reason: 'doubling the JPY amount should double the CNY total using the rate this '
            'expense was originally recorded at (500*2=1000), not the current 0.04 rate (which '
            'would give 800)');
  });

  testWidgets('with no stored photo, the picker shows the add-photo icon, not a remove button',
      (tester) async {
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.add_a_photo_outlined), findsOneWidget);
    expect(find.byKey(const Key('removeExpensePhotoButton')), findsNothing);
  });

  testWidgets('editing a car rental keeps its pickup and return times', (tester) async {
    final me = trip.participants.first;
    final existing = Expense(
      id: 'rental-1',
      tripId: 't1',
      category: 'transport',
      amount: Money.fromMajor(240, 'CNY'),
      amountInHomeCurrency: Money.fromMajor(240, 'CNY'),
      description: 'Car rental',
      date: DateTime(2026, 10, 6),
      endDate: DateTime(2026, 10, 7),
      location: '',
      rentalPickupMinutes: 11 * 60,
      rentalReturnMinutes: 11 * 60,
      status: ExpenseStatus.actual,
      includeInSplit: true,
      paidBy: me,
      paidFor: [me],
    );
    await repo.addExpense(existing);

    await tester.pumpWidget(wrap(existingExpense: existing));
    await tester.pumpAndSettle();

    final carRental = tester.widget<SwitchListTile>(find.byKey(const Key('carRentalSwitch')));
    expect(carRental.value, isTrue);
    expect(find.byKey(const Key('rentalPickupTimeField')), findsOneWidget);
    expect(find.byKey(const Key('rentalReturnTimeField')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('expenseDescriptionField')), 'Car rental (updated)');
    await tester.tap(find.byKey(const Key('saveExpenseButton')));
    await tester.pumpAndSettle();

    final saved = (await repo.getExpenses('t1')).single;
    expect(saved.rentalPickupMinutes, 11 * 60);
    expect(saved.rentalReturnMinutes, 11 * 60);
  });

  testWidgets('a car rental cannot be saved when its return is not after pickup', (tester) async {
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('expenseCategoryField')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('交通').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('expenseAmountField')), '240');
    await tester.tap(find.byKey(const Key('carRentalSwitch')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('saveExpenseButton')));
    await tester.pumpAndSettle();

    expect(await repo.getExpenses('t1'), isEmpty);
  });

  testWidgets('disabling car rental clears its pickup and return times on save', (tester) async {
    final me = trip.participants.first;
    final existing = Expense(
      id: 'rental-1',
      tripId: 't1',
      category: 'transport',
      amount: Money.fromMajor(240, 'CNY'),
      amountInHomeCurrency: Money.fromMajor(240, 'CNY'),
      description: 'Car rental',
      date: DateTime(2026, 10, 6),
      endDate: DateTime(2026, 10, 7),
      location: '',
      rentalPickupMinutes: 11 * 60,
      rentalReturnMinutes: 11 * 60,
      status: ExpenseStatus.actual,
      includeInSplit: true,
      paidBy: me,
      paidFor: [me],
    );
    await repo.addExpense(existing);

    await tester.pumpWidget(wrap(existingExpense: existing));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('carRentalSwitch')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('saveExpenseButton')));
    await tester.pumpAndSettle();

    final saved = (await repo.getExpenses('t1')).single;
    expect(saved.rentalPickupMinutes, isNull);
    expect(saved.rentalReturnMinutes, isNull);
  });
  testWidgets('legacy October 1 to 5 rental becomes four days when enabled', (tester) async {
    final me = trip.participants.first;
    final existing = Expense(
      id: 'legacy-rental', tripId: 't1', category: 'transport',
      amount: Money.fromMajor(400, 'CNY'),
      amountInHomeCurrency: Money.fromMajor(400, 'CNY'),
      description: 'Car rental', date: DateTime.utc(2026, 10, 1),
      endDate: DateTime.utc(2026, 10, 5), location: '',
      status: ExpenseStatus.actual, includeInSplit: true,
      paidBy: me, paidFor: [me],
    );
    await repo.addExpense(existing);
    await tester.pumpWidget(wrap(existingExpense: existing));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('carRentalSwitch')));
    await tester.pumpAndSettle();
    expect(find.text('租车：4 天'), findsOneWidget);
    await tester.tap(find.byKey(const Key('saveExpenseButton')));
    await tester.pumpAndSettle();
    final saved = (await repo.getExpenses('t1')).single;
    expect(saved.coveredDays, 4);
    expect(saved.amount, existing.amount);
    expect(saved.date, existing.date);
    expect(saved.endDate, existing.endDate);
  });

  Future<void> chooseFrom(WidgetTester tester, String fieldKey, String option) async {
    await tester.tap(find.byKey(Key(fieldKey)));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(option).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(option).last);
    await tester.pumpAndSettle();
  }

  Expense foreignExpense({required double amount, required double home}) => Expense(
        id: 'f1',
        tripId: 't1',
        category: 'food',
        amount: Money.fromMajor(amount, 'THB'),
        amountInHomeCurrency: Money.fromMajor(home, 'CNY'),
        description: '',
        date: DateTime(2026, 10, 6),
        endDate: DateTime(2026, 10, 6),
        location: '',
        status: ExpenseStatus.actual,
        includeInSplit: true,
        paidBy: trip.participants.first,
        paidFor: trip.participants,
      );

  testWidgets('switching currency discards the rate typed for the previous one', (tester) async {
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();
    await chooseFrom(tester, 'expenseCategoryField', '餐饮');
    await tester.enterText(find.byKey(const Key('expenseAmountField')), '1000');
    await chooseFrom(tester, 'expenseCurrencyField', 'JPY');
    await tester.enterText(find.byKey(const Key('expenseExchangeRateField')), '20');
    await chooseFrom(tester, 'expenseCurrencyField', 'THB');
    await tester.tap(find.byKey(const Key('saveExpenseButton')));
    await tester.pumpAndSettle();

    expect(find.text('请输入大于0的汇率'), findsOneWidget);
    expect(await repo.getExpenses('t1'), isEmpty);
    expect(await repo.getExchangeRates('t1'), isEmpty);
  });

  testWidgets('shows the converted amount and rate before saving', (tester) async {
    await repo.setExchangeRate(
        't1', const ExchangeRate(fromCurrency: 'JPY', toCurrency: 'CNY', rate: 0.05));
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();
    await chooseFrom(tester, 'expenseCurrencyField', 'JPY');
    await tester.enterText(find.byKey(const Key('expenseAmountField')), '10000');
    await tester.pump();

    expect(find.text('≈ CNY 500.00 (1 CNY = 20 JPY)'), findsOneWidget);
    expect(find.byKey(const Key('useTripRateButton')), findsNothing);
  });

  testWidgets('an expense recorded with a wrong rate keeps it unless the user recalculates',
      (tester) async {
    final existing = foreignExpense(amount: 1000, home: 50); // recorded at 1 CNY = 20 THB
    await repo.addExpense(existing);
    await repo.setExchangeRate(
        't1', const ExchangeRate(fromCurrency: 'THB', toCurrency: 'CNY', rate: 0.2));

    await tester.pumpWidget(wrap(existingExpense: existing));
    await tester.pumpAndSettle();
    expect(find.text('≈ CNY 50.00 (1 CNY = 20 THB)'), findsOneWidget);

    await tester.tap(find.byKey(const Key('useTripRateButton')));
    await tester.pumpAndSettle();
    expect(find.text('≈ CNY 200.00 (1 CNY = 5 THB)'), findsOneWidget);
    await tester.tap(find.byKey(const Key('saveExpenseButton')));
    await tester.pumpAndSettle();
    expect((await repo.getExpenses('t1')).single.amountInHomeCurrency, Money.fromMajor(200, 'CNY'));
  });

  testWidgets('editing an expense stored as zero counts toward the total again', (tester) async {
    final existing = foreignExpense(amount: 0, home: 0)
        .copyWith(amount: const Money(minorUnits: 0, currencyCode: 'CNY'));
    await repo.addExpense(existing);
    await tester.pumpWidget(wrap(existingExpense: existing));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('expenseAmountField')), '50');
    await tester.tap(find.byKey(const Key('saveExpenseButton')));
    await tester.pumpAndSettle();
    expect((await repo.getExpenses('t1')).single.amountInHomeCurrency, Money.fromMajor(50, 'CNY'));
  });

  testWidgets('a decimal comma is accepted as an amount', (tester) async {
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();
    await chooseFrom(tester, 'expenseCategoryField', '餐饮');
    await tester.enterText(find.byKey(const Key('expenseAmountField')), '12,50');
    await tester.tap(find.byKey(const Key('saveExpenseButton')));
    await tester.pumpAndSettle();
    expect((await repo.getExpenses('t1')).single.amount, Money.fromMajor(12.5, 'CNY'));
  });

  testWidgets('a photo that cannot be stored records nothing, and retrying saves only once',
      (tester) async {
    late Directory dir;
    late String path;
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('add_expense_photo_test');
      path = '${dir.path}/photo.jpg';
      await File(path).writeAsString('not an image');
    });
    addTearDown(() => dir.deleteSync(recursive: true));
    FakePathProviderPlatform.install(dir.path);
    ExpensePhotoStore.resetForTesting();

    await tester.pumpWidget(wrap(pickImage: () async => XFile(path)));
    await tester.pumpAndSettle();
    await chooseFrom(tester, 'expenseCategoryField', '餐饮');
    await tester.enterText(find.byKey(const Key('expenseAmountField')), '30');
    await tester.tap(find.byKey(const Key('expensePhotoPicker')));
    await tester.pump();
    tester.takeException(); // the preview can't decode the fake image either

    Future<void> tapSave({int times = 1}) => tester.runAsync(() async {
          for (var i = 0; i < times; i++) {
            await tester.tap(find.byKey(const Key('saveExpenseButton')), warnIfMissed: false);
          }
          await Future<void>.delayed(const Duration(milliseconds: 500));
          await tester.pump();
        });

    await tapSave();
    tester.takeException();
    expect(find.text('无法保存这张照片，请换一张或移除照片。'), findsOneWidget);
    expect(await repo.getExpenses('t1'), isEmpty);

    await tester.runAsync(
        () => File(path).writeAsBytes(img.encodeJpg(img.Image(width: 40, height: 20))));
    await tapSave(times: 2);
    final expense = (await repo.getExpenses('t1')).single;
    await tester.runAsync(() async => expect(await ExpensePhotoStore.hasPhoto(expense.id), isTrue));
    await tester.pumpAndSettle();
  });

  testWidgets('a zero amount is rejected even when its field is scrolled out of the form',
      (tester) async {
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();
    await chooseFrom(tester, 'expenseCategoryField', '餐饮');
    await tester.enterText(find.byKey(const Key('expenseAmountField')), '0');
    await chooseFrom(tester, 'expenseCurrencyField', 'JPY');
    tester.view.physicalSize = const Size(360, 400); // e.g. with the keyboard open
    await tester.pumpAndSettle();
    for (var i = 0; i < 6; i++) {
      await tester.drag(find.byType(ListView), const Offset(0, -400));
      await tester.pumpAndSettle();
    }
    expect(find.byKey(const Key('expenseAmountField'), skipOffstage: false), findsNothing,
        reason: 'precondition: the lazy list has dropped the amount field');

    await tester.tap(find.byKey(const Key('saveExpenseButton')));
    await tester.pumpAndSettle();
    expect(find.text('请输入大于0的金额'), findsOneWidget);
    expect(await repo.getExpenses('t1'), isEmpty);
  });
}
