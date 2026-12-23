import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:travelspendplus/domain/backup.dart';
import 'package:travelspendplus/domain/civil_date.dart';
import 'package:travelspendplus/domain/money.dart';
import 'package:travelspendplus/domain/participant.dart';
import 'package:travelspendplus/domain/trip.dart';
import 'package:travelspendplus/domain/expense.dart';
import 'package:travelspendplus/domain/exchange_rate.dart';
import 'package:travelspendplus/domain/expense_category.dart';
import 'package:travelspendplus/persistence/database.dart' hide Trip, Participant, Expense;
import 'package:travelspendplus/persistence/trip_repository.dart';
import 'package:travelspendplus/services/expense_photo_store.dart';
import 'package:travelspendplus/services/trip_photo_store.dart';

import '../test_helpers/fake_path_provider.dart';

void main() {
  late AppDatabase db;
  late TripRepository repo;
  late Directory photoTempDir;

  setUp(() async {
    db = AppDatabase.memory();
    repo = TripRepository(db);
    photoTempDir = await Directory.systemTemp.createTemp('trip_repository_test');
    FakePathProviderPlatform.install(photoTempDir.path);
    TripPhotoStore.resetForTesting();
    ExpensePhotoStore.resetForTesting();
  });

  tearDown(() async {
    await db.close();
    if (await photoTempDir.exists()) await photoTempDir.delete(recursive: true);
  });

  Future<String> makeSourceJpeg() async {
    final image = img.Image(width: 100, height: 100);
    img.fill(image, color: img.ColorRgb8(10, 20, 30));
    final file = File('${photoTempDir.path}/source.jpg');
    await file.writeAsBytes(img.encodeJpg(image));
    return file.path;
  }

  final alice = Participant(id: 'p1', name: 'Alice');
  final bob = Participant(id: 'p2', name: 'Bob');

  Trip makeTrip() => Trip(
        id: 't1',
        name: 'Japan',
        startDate: DateTime(2026, 1, 1),
        endDate: DateTime(2026, 1, 10),
        homeCurrency: 'EUR',
        totalBudget: Money.fromMajor(1000.00, 'EUR'),
        participants: [alice, bob],
      );

  test('createTrip then getTrip round-trips all fields including participants', () async {
    final trip = makeTrip();
    await repo.createTrip(trip);

    final loaded = await repo.getTrip('t1');
    expect(loaded, isNotNull);
    expect(loaded!.name, 'Japan');
    expect(loaded.homeCurrency, 'EUR');
    expect(loaded.totalBudget, Money.fromMajor(1000.00, 'EUR'));
    // Dates round-trip as UTC-midnight civil dates (see civil_date.dart) —
    // DateTime's == also checks isUtc, so the expected values must be UTC
    // too, not just numerically matching year/month/day.
    expect(loaded.startDate, DateTime.utc(2026, 1, 1));
    expect(loaded.endDate, DateTime.utc(2026, 1, 10));
    expect(loaded.participants.map((p) => p.name).toSet(), {'Alice', 'Bob'});
  });

  test('getTrip returns null for an unknown id', () async {
    final loaded = await repo.getTrip('nonexistent');
    expect(loaded, isNull);
  });

  test('addExpense then getExpenses round-trips a multi-payer expense', () async {
    await repo.createTrip(makeTrip());
    final expense = Expense(
      id: 'e1',
      tripId: 't1',
      category: 'Food',
      amount: Money.fromMajor(30.00, 'EUR'),
      amountInHomeCurrency: Money.fromMajor(30.00, 'EUR'),
      description: 'Dinner',
      date: DateTime(2026, 1, 2),
      endDate: DateTime(2026, 1, 2),
      location: '',
      status: ExpenseStatus.actual,
      includeInSplit: true,
      paidBy: alice,
      paidFor: [alice, bob],
    );
    await repo.addExpense(expense);

    final loaded = await repo.getExpenses('t1');
    expect(loaded.length, 1);
    expect(loaded.first.category, 'Food');
    expect(loaded.first.amount, Money.fromMajor(30.00, 'EUR'));
    expect(loaded.first.paidBy, alice);
    expect(loaded.first.paidFor.map((p) => p.id).toSet(), {'p1', 'p2'});
    expect(loaded.first.status, ExpenseStatus.actual);
  },
  );

  test('addExpense and updateExpense preserve and can clear rental times', () async {
    await repo.createTrip(makeTrip());
    final rental = Expense(
      id: 'e-rental',
      tripId: 't1',
      category: 'transport',
      amount: Money.fromMajor(90, 'EUR'),
      amountInHomeCurrency: Money.fromMajor(90, 'EUR'),
      description: 'Car rental',
      date: DateTime.utc(2026, 1, 2),
      endDate: DateTime.utc(2026, 1, 3),
      rentalPickupMinutes: 11 * 60,
      rentalReturnMinutes: 11 * 60,
      location: '',
      status: ExpenseStatus.actual,
      includeInSplit: true,
      paidBy: alice,
      paidFor: [alice, bob],
    );
    await repo.addExpense(rental);

    var loaded = (await repo.getExpenses('t1')).single;
    expect(loaded.rentalPickupMinutes, 11 * 60);
    expect(loaded.rentalReturnMinutes, 11 * 60);
    expect(loaded.isCarRental, isTrue);
    expect(loaded.coveredDays, 1);

    await repo.updateExpense(
      loaded.copyWith(endDate: loaded.date, clearRentalTimes: true),
    );
    loaded = (await repo.getExpenses('t1')).single;
    expect(loaded.rentalPickupMinutes, isNull);
    expect(loaded.rentalReturnMinutes, isNull);
    expect(loaded.isCarRental, isFalse);
  });

  test(
    'getExpenses returns same-day entries by newest creation timestamp and preserves it on edit',
    () async {
      await repo.createTrip(makeTrip());
      final older = Expense(
        id: 'e-older',
        tripId: 't1',
        category: 'food',
        amount: Money.fromMajor(30, 'EUR'),
        amountInHomeCurrency: Money.fromMajor(30, 'EUR'),
        description: 'Older dinner',
        date: DateTime.utc(2026, 1, 2),
        endDate: DateTime.utc(2026, 1, 2),
        location: '',
        createdAt: DateTime.utc(2026, 1, 1, 10, 0, 0, 1),
        status: ExpenseStatus.actual,
        includeInSplit: true,
        paidBy: alice,
        paidFor: [alice],
      );
      final newer = older.copyWith(
        id: 'e-newer',
        description: 'Newer lunch',
        createdAt: DateTime.utc(2026, 1, 1, 10, 0, 0, 2),
      );
      await repo.addExpense(older);
      await repo.addExpense(newer);

      var loaded = await repo.getExpenses('t1');
      expect(loaded.map((expense) => expense.id), ['e-newer', 'e-older']);
      expect(loaded.first.createdAt, newer.createdAt);
      expect(loaded.first.spreadAcrossDays, isFalse);

      await repo.updateExpense(
        loaded.first.copyWith(description: 'Edited lunch'),
      );
      loaded = await repo.getExpenses('t1');
      expect(loaded.first.createdAt, newer.createdAt);
  });

  test('addExpense then getExpenses round-trips a multi-day expense with a location', () async {
    await repo.createTrip(makeTrip());
    await repo.addExpense(Expense(
      id: 'e1',
      tripId: 't1',
      category: 'Lodging',
      amount: Money.fromMajor(700.00, 'EUR'),
      amountInHomeCurrency: Money.fromMajor(700.00, 'EUR'),
      description: 'Hotel',
      date: DateTime(2026, 1, 2),
      endDate: DateTime(2026, 1, 9),
      location: 'Paris',
      status: ExpenseStatus.actual,
      includeInSplit: true,
      paidBy: alice,
      paidFor: [alice],
    ));

    final loaded = (await repo.getExpenses('t1')).single;
    expect(loaded.date, civilDate(DateTime(2026, 1, 2)));
    expect(loaded.endDate, civilDate(DateTime(2026, 1, 9)));
    expect(loaded.location, 'Paris');
  });

  test('a legacy row with no stored endDate/location (predating those columns) reads back '
      'with endDate defaulting to date and location defaulting to empty', () async {
    await repo.createTrip(makeTrip());
    // Insert directly via the Companion without endDate/location — both are
    // optional columns, simulating a row written before this app added them.
    await db.into(db.expenses).insert(ExpensesCompanion.insert(
          id: 'e-legacy',
          tripId: 't1',
          category: 'Food',
          amountMinorUnits: 1000,
          amountCurrency: 'EUR',
          amountInHomeCurrencyMinorUnits: 1000,
          description: 'legacy row',
          date: DateTime(2026, 1, 2),
          status: 'actual',
          includeInSplit: true,
          paidById: 'p1',
          paidForIds: 'p1',
        ));

    final loaded = (await repo.getExpenses('t1')).single;
    expect(loaded.endDate, loaded.date);
    expect(loaded.location, '');
    expect(loaded.excludeFromBreakdown, isFalse);
  });

  test('addExpense then getExpenses round-trips excludeFromBreakdown', () async {
    await repo.createTrip(makeTrip());
    await repo.addExpense(Expense(
      id: 'e1',
      tripId: 't1',
      category: 'Shopping',
      amount: Money.fromMajor(900.00, 'EUR'),
      amountInHomeCurrency: Money.fromMajor(900.00, 'EUR'),
      description: 'Laptop',
      date: DateTime(2026, 1, 2),
      endDate: DateTime(2026, 1, 2),
      location: '',
      excludeFromBreakdown: true,
      status: ExpenseStatus.actual,
      includeInSplit: true,
      paidBy: alice,
      paidFor: [alice],
    ));

    final loaded = (await repo.getExpenses('t1')).single;
    expect(loaded.excludeFromBreakdown, isTrue);
  });

  test('a stored row with an empty paidForIds (e.g. legacy data predating '
      "Expense's empty-paidFor rejection) fails loudly with a clear "
      "ArgumentError, not a confusing null-check crash on participant id ''", () async {
    await repo.createTrip(makeTrip());
    // Insert directly via the Companion, bypassing Expense's constructor
    // (which now rejects an empty paidFor) — simulates data written before
    // that validation existed. ''.split(',') would otherwise return ['']
    // and crash looking up a participant with id '' rather than either
    // recovering as [] or failing with a clear message.
    await db.into(db.expenses).insert(ExpensesCompanion.insert(
          id: 'e-legacy',
          tripId: 't1',
          category: 'Food',
          amountMinorUnits: 1000,
          amountCurrency: 'EUR',
          amountInHomeCurrencyMinorUnits: 1000,
          description: 'legacy row',
          date: DateTime(2026, 1, 2),
          status: 'actual',
          includeInSplit: true,
          paidById: 'p1',
          paidForIds: '',
        ));

    await expectLater(repo.getExpenses('t1'), throwsA(isA<ArgumentError>()));
  });

  test('updateExpense overwrites an existing expense', () async {
    await repo.createTrip(makeTrip());
    final expense = Expense(
      id: 'e1',
      tripId: 't1',
      category: 'Food',
      amount: Money.fromMajor(30.00, 'EUR'),
      amountInHomeCurrency: Money.fromMajor(30.00, 'EUR'),
      description: 'Dinner',
      date: DateTime(2026, 1, 2),
      endDate: DateTime(2026, 1, 2),
      location: '',
      status: ExpenseStatus.planned,
      includeInSplit: false,
      paidBy: alice,
      paidFor: [alice, bob],
    );
    await repo.addExpense(expense);

    final actualized = expense.convertToActual(
      actualAmount: Money.fromMajor(35.00, 'EUR'),
      actualAmountInHomeCurrency: Money.fromMajor(35.00, 'EUR'),
    );
    await repo.updateExpense(actualized);

    final loaded = await repo.getExpenses('t1');
    expect(loaded.length, 1);
    expect(loaded.first.status, ExpenseStatus.actual);
    expect(loaded.first.amount, Money.fromMajor(35.00, 'EUR'));
  });

  test('getAllTrips returns an empty list when there are no trips', () async {
    expect(await repo.getAllTrips(), isEmpty);
  });

  test('getAllTrips returns every trip with its participants', () async {
    await repo.createTrip(makeTrip());
    final secondTrip = Trip(
      id: 't2',
      name: 'Italy',
      startDate: DateTime(2026, 3, 1),
      endDate: DateTime(2026, 3, 5),
      homeCurrency: 'EUR',
      totalBudget: Money.fromMajor(500, 'EUR'),
      // A distinct participant id, not `alice` — Participants.id is a
      // globally unique primary key (each trip mints its own participant
      // ids in the real app), so reusing `alice`'s id ('p1') across two
      // independently created trips would violate that uniqueness and
      // fail in createTrip's setup, before getAllTrips is ever exercised.
      participants: [Participant(id: 'p3', name: 'Carol')],
    );
    await repo.createTrip(secondTrip);

    final trips = await repo.getAllTrips();
    expect(trips.length, 2);
    expect(trips.map((t) => t.name).toSet(), {'Japan', 'Italy'});
  });

  test('updateTrip changes name, dates, and budget but not participants', () async {
    final trip = makeTrip();
    await repo.createTrip(trip);
    final updated = Trip(
      id: trip.id,
      name: 'Japan (renamed)',
      startDate: DateTime(2026, 10, 6),
      endDate: DateTime(2026, 10, 13),
      homeCurrency: trip.homeCurrency,
      totalBudget: Money.fromMajor(3000, trip.homeCurrency),
      participants: trip.participants,
    );
    await repo.updateTrip(updated);

    final reloaded = await repo.getTrip(trip.id);
    expect(reloaded!.name, 'Japan (renamed)');
    expect(reloaded.startDate, DateTime.utc(2026, 10, 6));
    expect(reloaded.totalBudget, Money.fromMajor(3000, trip.homeCurrency));
  });

  test('setExchangeRate then getExchangeRates round-trips, and re-setting the same currency replaces it',
      () async {
    await repo.createTrip(makeTrip());
    await repo.setExchangeRate(
        't1', const ExchangeRate(fromCurrency: 'JPY', toCurrency: 'EUR', rate: 0.0062));
    var rates = await repo.getExchangeRates('t1');
    expect(rates.length, 1);
    expect(rates.first.rate, 0.0062);

    await repo.setExchangeRate(
        't1', const ExchangeRate(fromCurrency: 'JPY', toCurrency: 'EUR', rate: 0.0065));
    rates = await repo.getExchangeRates('t1');
    expect(rates.length, 1, reason: 'setting the same currency again should replace, not duplicate');
    expect(rates.first.rate, 0.0065);
  });

  test('changeHomeCurrency rescales the budget, every expense, and an unrelated rate', () async {
    await repo.createTrip(makeTrip()); // EUR home currency, 1000 EUR budget
    // USD is unrelated to the currency change below (EUR -> JPY) — its rate
    // must be rescaled (still meaningful: "1 USD = ? JPY" after the change),
    // not deleted. The self-referential case (a rate entry for the currency
    // you're changing *to*) is covered by the next test.
    await repo.setExchangeRate(
        't1', const ExchangeRate(fromCurrency: 'USD', toCurrency: 'EUR', rate: 0.92));
    await repo.addExpense(Expense(
      id: 'e1',
      tripId: 't1',
      category: 'food',
      amount: Money.fromMajor(30, 'EUR'),
      amountInHomeCurrency: Money.fromMajor(30, 'EUR'),
      description: 'Dinner',
      date: DateTime(2026, 10, 6),
      endDate: DateTime(2026, 10, 6),
      location: '',
      status: ExpenseStatus.actual,
      includeInSplit: true,
      paidBy: alice,
      paidFor: [alice],
    ));

    // 1 EUR = 155 JPY, and a direct 1 USD = 143.6 JPY (happens to equal the
    // old USD->EUR rate times the EUR->JPY rate here, but is supplied
    // directly rather than derived by chaining through EUR).
    await repo.changeHomeCurrency(
      tripId: 't1',
      newCurrency: 'JPY',
      directRatesToNewCurrency: {'EUR': 155, 'USD': 0.92 * 155},
    );

    final trip = await repo.getTrip('t1');
    expect(trip!.homeCurrency, 'JPY');
    expect(trip.totalBudget.major, closeTo(1000 * 155, 0.01));

    final expenses = await repo.getExpenses('t1');
    expect(expenses.first.amountInHomeCurrency.currencyCode, 'JPY');
    expect(expenses.first.amountInHomeCurrency.major, closeTo(30 * 155, 0.01));

    final rates = await repo.getExchangeRates('t1');
    // 2 rows now: the rescaled unrelated USD rate, plus a fresh EUR->JPY
    // reverse rate preserving the old home currency (see the dedicated
    // reverse-rate test below).
    expect(rates.length, 2);
    final usd = rates.firstWhere((r) => r.fromCurrency == 'USD');
    expect(usd.toCurrency, 'JPY');
    expect(usd.rate, closeTo(0.92 * 155, 0.0001));
    final eur = rates.firstWhere((r) => r.fromCurrency == 'EUR');
    expect(eur.toCurrency, 'JPY');
    expect(eur.rate, 155);
  });

  test('changeHomeCurrency deletes (not rescales) a rate entry for the currency being switched to, '
      'but keeps a reverse rate for the old home currency', () async {
    await repo.createTrip(makeTrip()); // EUR home currency
    // A pre-existing "1 JPY = 0.0062 EUR" rate becomes meaningless the
    // moment JPY itself becomes the home currency — rescaling it would
    // produce a self-referential "1 JPY = X JPY" row that can never be
    // cleaned up later (this app has no delete-a-single-rate flow).
    await repo.setExchangeRate(
        't1', const ExchangeRate(fromCurrency: 'JPY', toCurrency: 'EUR', rate: 0.0062));

    await repo.changeHomeCurrency(
      tripId: 't1',
      newCurrency: 'JPY',
      directRatesToNewCurrency: {'EUR': 155},
    );

    final rates = await repo.getExchangeRates('t1');
    // The stale JPY row is gone, but a fresh "1 EUR = 155 JPY" row must
    // exist — otherwise the old home currency (EUR) becomes unusable for
    // any future expense or view-currency switch without manually
    // re-entering a rate the app already knows.
    expect(rates.length, 1);
    expect(rates.first.fromCurrency, 'EUR');
    expect(rates.first.toCurrency, 'JPY');
    expect(rates.first.rate, 155);
  });

  test(
      'changeHomeCurrency to a currency that already has both a rate row AND a real expense in '
      'it: that expense converts 1:1, the old home currency gets a fresh reverse rate, and '
      'everything actually persists on reload', () async {
    await repo.createTrip(makeTrip()); // EUR home currency, 1000 EUR budget
    // 1 CHF = 1.05 EUR
    await repo.setExchangeRate(
        't1', const ExchangeRate(fromCurrency: 'CHF', toCurrency: 'EUR', rate: 1.05));
    await repo.addExpense(Expense(
      id: 'e-eur',
      tripId: 't1',
      category: 'food',
      amount: Money.fromMajor(30, 'EUR'),
      amountInHomeCurrency: Money.fromMajor(30, 'EUR'),
      description: 'Dinner',
      date: DateTime(2026, 10, 6),
      endDate: DateTime(2026, 10, 6),
      location: '',
      status: ExpenseStatus.actual,
      includeInSplit: true,
      paidBy: alice,
      paidFor: [alice],
    ));
    await repo.addExpense(Expense(
      id: 'e-chf',
      tripId: 't1',
      category: 'lodging',
      amount: Money.fromMajor(200, 'CHF'),
      amountInHomeCurrency: Money.fromMajor(210, 'EUR'), // 200 * 1.05
      description: 'Hotel',
      date: DateTime(2026, 10, 7),
      endDate: DateTime(2026, 10, 7),
      location: '',
      status: ExpenseStatus.actual,
      includeInSplit: true,
      paidBy: alice,
      paidFor: [alice],
    ));

    // Changing TO the currency that's already in use as a foreign currency
    // (not a brand-new third currency) — only EUR needs a direct rate,
    // since CHF becoming the home currency needs no rate to itself.
    await repo.changeHomeCurrency(
      tripId: 't1',
      newCurrency: 'CHF',
      directRatesToNewCurrency: {'EUR': 0.95}, // 1 EUR = 0.95 CHF
    );

    // Re-fetch everything from scratch via brand-new repository reads,
    // exactly like navigating back to the trip page does — not reusing any
    // in-memory value from before the call.
    final trip = await repo.getTrip('t1');
    expect(trip!.homeCurrency, 'CHF');
    expect(trip.totalBudget.currencyCode, 'CHF');
    expect(trip.totalBudget.major, closeTo(1000 * 0.95, 0.01));

    final expenses = await repo.getExpenses('t1');
    final eurExpense = expenses.firstWhere((e) => e.id == 'e-eur');
    final chfExpense = expenses.firstWhere((e) => e.id == 'e-chf');
    expect(eurExpense.amountInHomeCurrency.currencyCode, 'CHF');
    expect(eurExpense.amountInHomeCurrency.major, closeTo(30 * 0.95, 0.01));
    // The CHF expense needs no conversion at all — same currency as the
    // new home currency.
    expect(chfExpense.amountInHomeCurrency.currencyCode, 'CHF');
    expect(chfExpense.amountInHomeCurrency.major, closeTo(200, 0.01));

    final rates = await repo.getExchangeRates('t1');
    // The stale CHF->EUR row must be gone (self-referential now), replaced
    // by exactly one fresh EUR->CHF row.
    expect(rates.length, 1);
    expect(rates.first.fromCurrency, 'EUR');
    expect(rates.first.toCurrency, 'CHF');
    expect(rates.first.rate, closeTo(0.95, 0.0001));
  });

  test('changeHomeCurrency rejects a "change" to the currency the trip already uses', () async {
    await repo.createTrip(makeTrip()); // EUR home currency
    await repo.addExpense(Expense(
      id: 'e1',
      tripId: 't1',
      category: 'food',
      amount: Money.fromMajor(30, 'EUR'),
      amountInHomeCurrency: Money.fromMajor(30, 'EUR'),
      description: 'Dinner',
      date: DateTime(2026, 10, 6),
      endDate: DateTime(2026, 10, 6),
      location: '',
      status: ExpenseStatus.actual,
      includeInSplit: true,
      paidBy: alice,
      paidFor: [alice],
    ));

    await expectLater(
      repo.changeHomeCurrency(
        tripId: 't1',
        newCurrency: 'EUR',
        directRatesToNewCurrency: {'EUR': 2.0},
      ),
      throwsArgumentError,
    );

    // Nothing should have been touched — not the budget, not the expense.
    final trip = await repo.getTrip('t1');
    expect(trip!.totalBudget, Money.fromMajor(1000, 'EUR'));
    final expenses = await repo.getExpenses('t1');
    expect(expenses.first.amountInHomeCurrency, Money.fromMajor(30, 'EUR'));
  });

  test(
      'changeHomeCurrency converts each currency using its own direct rate, not by chaining '
      'through the old home currency', () async {
    await repo.createTrip(makeTrip()); // EUR home, 1000 EUR budget
    // A JPY expense whose entry-time rate (1 JPY = 0.0065 EUR) implies a
    // transitive JPY->CHF rate of 0.0065 * 155 = 1.0075 if chained through
    // EUR — but the caller supplies a different, real-market direct JPY->CHF
    // rate of 1.02 below, and that direct rate must be what's actually used.
    await repo.setExchangeRate(
        't1', const ExchangeRate(fromCurrency: 'JPY', toCurrency: 'EUR', rate: 0.0065));
    await repo.addExpense(Expense(
      id: 'e-eur',
      tripId: 't1',
      category: 'food',
      amount: Money.fromMajor(30, 'EUR'),
      amountInHomeCurrency: Money.fromMajor(30, 'EUR'),
      description: 'Dinner',
      date: DateTime(2026, 1, 3),
      endDate: DateTime(2026, 1, 3),
      location: '',
      status: ExpenseStatus.actual,
      includeInSplit: true,
      paidBy: alice,
      paidFor: [alice],
    ));
    await repo.addExpense(Expense(
      id: 'e-jpy',
      tripId: 't1',
      category: 'shopping',
      amount: Money.fromMajor(1000, 'JPY'),
      amountInHomeCurrency: Money.fromMajor(6.5, 'EUR'), // 1000 JPY * 0.0065
      description: 'Souvenirs',
      date: DateTime(2026, 1, 4),
      endDate: DateTime(2026, 1, 4),
      location: '',
      status: ExpenseStatus.actual,
      includeInSplit: true,
      paidBy: alice,
      paidFor: [alice],
    ));

    await repo.changeHomeCurrency(
      tripId: 't1',
      newCurrency: 'CHF',
      directRatesToNewCurrency: {'EUR': 155, 'JPY': 1.02},
    );

    final expenses = await repo.getExpenses('t1');
    final eurExpense = expenses.firstWhere((e) => e.id == 'e-eur');
    final jpyExpense = expenses.firstWhere((e) => e.id == 'e-jpy');
    expect(eurExpense.amountInHomeCurrency.currencyCode, 'CHF');
    expect(eurExpense.amountInHomeCurrency.major, closeTo(30 * 155, 0.01));
    // Must use the direct 1000 * 1.02 rate, NOT the chained 1000 * 0.0065 * 155.
    expect(jpyExpense.amountInHomeCurrency.major, closeTo(1000 * 1.02, 0.01));

    final rates = await repo.getExchangeRates('t1');
    final jpyRate = rates.firstWhere((r) => r.fromCurrency == 'JPY');
    expect(jpyRate.toCurrency, 'CHF');
    expect(jpyRate.rate, 1.02);
  });

  test('changeHomeCurrency rejects a missing direct rate for a currency actually in use',
      () async {
    await repo.createTrip(makeTrip()); // EUR home
    await repo.setExchangeRate(
        't1', const ExchangeRate(fromCurrency: 'JPY', toCurrency: 'EUR', rate: 0.0065));

    await expectLater(
      // Only supplies EUR's rate, omitting the required JPY->CHF rate.
      repo.changeHomeCurrency(
        tripId: 't1',
        newCurrency: 'CHF',
        directRatesToNewCurrency: {'EUR': 155},
      ),
      throwsArgumentError,
    );

    final trip = await repo.getTrip('t1');
    expect(trip!.homeCurrency, 'EUR', reason: 'the transaction must not partially apply');
  });

  test('deleteTrip removes the trip and every child row (participants, expenses, rates, '
      'custom categories), leaving other trips untouched', () async {
    final trip = makeTrip();
    await repo.createTrip(trip);
    await repo.addExpense(Expense(
      id: 'e1',
      tripId: 't1',
      category: 'food',
      amount: Money.fromMajor(30, 'EUR'),
      amountInHomeCurrency: Money.fromMajor(30, 'EUR'),
      description: 'Dinner',
      date: DateTime(2026, 1, 3),
      endDate: DateTime(2026, 1, 3),
      location: '',
      status: ExpenseStatus.actual,
      includeInSplit: true,
      paidBy: alice,
      paidFor: [alice],
    ));
    await repo.setExchangeRate(
        't1', const ExchangeRate(fromCurrency: 'JPY', toCurrency: 'EUR', rate: 0.006));
    await repo.addCustomCategory('t1', 'Souvenirs');

    final otherTrip = Trip(
      id: 't2',
      name: 'Korea',
      startDate: DateTime(2026, 2, 1),
      endDate: DateTime(2026, 2, 5),
      homeCurrency: 'KRW',
      totalBudget: Money.fromMajor(500000, 'KRW'),
      participants: [Participant(id: 'p3', name: 'Carol')],
    );
    await repo.createTrip(otherTrip);
    await TripPhotoStore.saveFromPath('t1', await makeSourceJpeg());

    await repo.deleteTrip('t1');

    expect(await repo.getTrip('t1'), isNull);
    expect(await repo.getExpenses('t1'), isEmpty);
    expect(await repo.getExchangeRates('t1'), isEmpty);
    expect(await repo.getCustomCategories('t1'), isEmpty);
    expect(await repo.getAllTrips(), hasLength(1));
    expect(await TripPhotoStore.hasPhoto('t1'), isFalse,
        reason: 'the trip\'s photo file must be deleted along with its DB rows');
    final remaining = await repo.getTrip('t2');
    expect(remaining, isNotNull);
    expect(remaining!.name, 'Korea');
  });

  test('deleteExpense removes the expense\'s stored photo', () async {
    await repo.createTrip(makeTrip());
    await repo.addExpense(Expense(
      id: 'e1',
      tripId: 't1',
      category: 'food',
      amount: Money.fromMajor(30, 'EUR'),
      amountInHomeCurrency: Money.fromMajor(30, 'EUR'),
      description: 'Dinner',
      date: DateTime(2026, 1, 3),
      endDate: DateTime(2026, 1, 3),
      location: '',
      status: ExpenseStatus.actual,
      includeInSplit: true,
      paidBy: alice,
      paidFor: [alice],
    ));
    await ExpensePhotoStore.saveFromPath('e1', await makeSourceJpeg());
    expect(await ExpensePhotoStore.hasPhoto('e1'), isTrue);

    await repo.deleteExpense('e1');

    expect(await ExpensePhotoStore.hasPhoto('e1'), isFalse);
  });

  test('deleteTrip removes every one of its expenses\' stored photos, not just the trip\'s own',
      () async {
    await repo.createTrip(makeTrip());
    await repo.addExpense(Expense(
      id: 'e1',
      tripId: 't1',
      category: 'food',
      amount: Money.fromMajor(30, 'EUR'),
      amountInHomeCurrency: Money.fromMajor(30, 'EUR'),
      description: 'Dinner',
      date: DateTime(2026, 1, 3),
      endDate: DateTime(2026, 1, 3),
      location: '',
      status: ExpenseStatus.actual,
      includeInSplit: true,
      paidBy: alice,
      paidFor: [alice],
    ));
    await repo.addExpense(Expense(
      id: 'e2',
      tripId: 't1',
      category: 'transport',
      amount: Money.fromMajor(10, 'EUR'),
      amountInHomeCurrency: Money.fromMajor(10, 'EUR'),
      description: 'Bus',
      date: DateTime(2026, 1, 4),
      endDate: DateTime(2026, 1, 4),
      location: '',
      status: ExpenseStatus.actual,
      includeInSplit: true,
      paidBy: alice,
      paidFor: [alice],
    ));
    await ExpensePhotoStore.saveFromPath('e1', await makeSourceJpeg());
    await ExpensePhotoStore.saveFromPath('e2', await makeSourceJpeg());

    await repo.deleteTrip('t1');

    expect(await ExpensePhotoStore.hasPhoto('e1'), isFalse);
    expect(await ExpensePhotoStore.hasPhoto('e2'), isFalse);
  });

  test('addCustomCategory then getCustomCategories round-trips, and adding the same name again '
      'does not duplicate it', () async {
    await repo.createTrip(makeTrip());
    await repo.addCustomCategory('t1', 'Souvenirs');
    var categories = await repo.getCustomCategories('t1');
    expect(categories, ['Souvenirs']);

    await repo.addCustomCategory('t1', 'Souvenirs');
    categories = await repo.getCustomCategories('t1');
    expect(categories, ['Souvenirs'], reason: 'adding the same name twice must not duplicate it');
  });

  test('getCustomCategories only returns categories for the given trip', () async {
    await repo.createTrip(makeTrip());
    await repo.createTrip(Trip(
      id: 't2',
      name: 'Korea',
      startDate: DateTime(2026, 2, 1),
      endDate: DateTime(2026, 2, 5),
      homeCurrency: 'KRW',
      totalBudget: Money.fromMajor(500000, 'KRW'),
      participants: [Participant(id: 'p3', name: 'Carol')],
    ));
    await repo.addCustomCategory('t1', 'Souvenirs');
    await repo.addCustomCategory('t2', 'Visa fee');

    expect(await repo.getCustomCategories('t1'), ['Souvenirs']);
    expect(await repo.getCustomCategories('t2'), ['Visa fee']);
  });

  test('category settings can hide and restore a custom category without changing expenses',
      () async {
    final trip = makeTrip();
    await repo.createTrip(trip);
    await repo.addCustomCategory(trip.id, 'Souvenirs');
    await repo.addExpense(Expense(
      id: 'e-category',
      tripId: trip.id,
      category: 'Souvenirs',
      amount: Money.fromMajor(42, 'EUR'),
      amountInHomeCurrency: Money.fromMajor(42, 'EUR'),
      description: 'Gift',
      date: DateTime.utc(2026, 1, 3),
      endDate: DateTime.utc(2026, 1, 3),
      location: '',
      status: ExpenseStatus.actual,
      includeInSplit: true,
      paidBy: alice,
      paidFor: [alice],
    ));

    await repo.saveCategorySetting(
      trip.id,
      const CategorySetting(
        key: 'Souvenirs', displayName: ' Gifts ', iconKey: 'gifts', hidden: true),
    );
    expect(await repo.getCategorySettings(trip.id), const [
      CategorySetting(key: 'Souvenirs', displayName: 'Gifts', iconKey: 'gifts', hidden: true),
    ]);
    expect(await repo.getAvailableCategoryKeys(trip.id), isNot(contains('Souvenirs')));
    final hiddenExpense = (await repo.getExpenses(trip.id)).single;
    expect(hiddenExpense.category, 'Souvenirs');
    expect(hiddenExpense.amount, Money.fromMajor(42, 'EUR'));

    await repo.saveCategorySetting(trip.id, const CategorySetting(key: 'Souvenirs'));
    expect(await repo.getAvailableCategoryKeys(trip.id), contains('Souvenirs'));
    final restoredExpense = (await repo.getExpenses(trip.id)).single;
    expect(restoredExpense.category, 'Souvenirs');
    expect(restoredExpense.amount, Money.fromMajor(42, 'EUR'));

    await expectLater(
      repo.saveCategorySetting(
        trip.id,
        const CategorySetting(key: 'Souvenirs', displayName: '   '),
      ),
      throwsArgumentError,
    );
  });

  test('category settings are isolated per trip and built-in settings are not custom categories',
      () async {
    await repo.createTrip(makeTrip());
    await repo.createTrip(Trip(
      id: 't2',
      name: 'Korea',
      startDate: DateTime.utc(2026, 2, 1),
      endDate: DateTime.utc(2026, 2, 5),
      homeCurrency: 'KRW',
      totalBudget: Money.fromMajor(500000, 'KRW'),
      participants: const [Participant(id: 'p3', name: 'Carol')],
    ));

    await repo.saveCategorySetting(
      't1', const CategorySetting(key: 'food', displayName: 'Meals', iconKey: 'groceries'),
    );
    await repo.saveCategorySetting('t2', const CategorySetting(key: 'food', hidden: true));

    expect(await repo.getCategorySettings('t1'), const [
      CategorySetting(key: 'food', displayName: 'Meals', iconKey: 'groceries'),
    ]);
    expect(await repo.getCategorySettings('t2'), const [CategorySetting(key: 'food', hidden: true)]);
    expect(await repo.getCustomCategories('t1'), isEmpty);
    expect(await repo.getCustomCategories('t2'), isEmpty);
    expect(await repo.getAvailableCategoryKeys('t1'), contains('food'));
    expect(await repo.getAvailableCategoryKeys('t2'), isNot(contains('food')));
  });

  test('deleteCustomCategory deletes an unused custom category and rejects built-ins', () async {
    await repo.createTrip(makeTrip());
    await repo.addCustomCategory('t1', 'Duplicate drinks');

    await repo.deleteCustomCategory('t1', 'Duplicate drinks');

    expect(await repo.getCustomCategories('t1'), isEmpty);
    await expectLater(repo.deleteCustomCategory('t1', 'drinks'), throwsArgumentError);
  });

  test('deleteCustomCategory requires a replacement when the category has expenses', () async {
    await repo.createTrip(makeTrip());
    await repo.addCustomCategory('t1', 'Duplicate drinks');
    await repo.addExpense(Expense(
      id: 'e-delete-requires-target',
      tripId: 't1',
      category: 'Duplicate drinks',
      amount: Money.fromMajor(12.34, 'EUR'),
      amountInHomeCurrency: Money.fromMajor(12.34, 'EUR'),
      description: 'Cocktail',
      date: DateTime.utc(2026, 1, 3),
      endDate: DateTime.utc(2026, 1, 3),
      location: 'Bar',
      status: ExpenseStatus.actual,
      includeInSplit: true,
      paidBy: alice,
      paidFor: [alice],
    ));

    await expectLater(
      repo.deleteCustomCategory('t1', 'Duplicate drinks'),
      throwsArgumentError,
    );

    expect((await repo.getExpenses('t1')).single.category, 'Duplicate drinks');
    expect(await repo.getCustomCategories('t1'), ['Duplicate drinks']);
  });

  test('deleteCustomCategory moves only matching trip expenses and preserves their other fields',
      () async {
    await repo.createTrip(makeTrip());
    await repo.createTrip(Trip(
      id: 't2',
      name: 'Korea',
      startDate: DateTime.utc(2026, 2, 1),
      endDate: DateTime.utc(2026, 2, 5),
      homeCurrency: 'KRW',
      totalBudget: Money.fromMajor(500000, 'KRW'),
      participants: [const Participant(id: 'p3', name: 'Carol')],
    ));
    await repo.addCustomCategory('t1', 'Duplicate drinks');
    await repo.addCustomCategory('t2', 'Duplicate drinks');
    final source = Expense(
      id: 'e-delete-merge',
      tripId: 't1',
      category: 'Duplicate drinks',
      amount: Money.fromMajor(12.34, 'EUR'),
      amountInHomeCurrency: Money.fromMajor(12.34, 'EUR'),
      description: 'Cocktail',
      date: DateTime.utc(2026, 1, 3),
      endDate: DateTime.utc(2026, 1, 6),
      location: 'Athens',
      excludeFromBreakdown: true,
      createdAt: DateTime.utc(2026, 1, 2, 3, 4, 5, 6),
      status: ExpenseStatus.actual,
      includeInSplit: true,
      paidBy: alice,
      paidFor: [alice, bob],
    );
    await repo.addExpense(source);
    await repo.addExpense(Expense(
      id: 'e-other-trip',
      tripId: 't2',
      category: 'Duplicate drinks',
      amount: Money.fromMajor(1200, 'KRW'),
      amountInHomeCurrency: Money.fromMajor(1200, 'KRW'),
      description: 'Other trip',
      date: DateTime.utc(2026, 2, 3),
      endDate: DateTime.utc(2026, 2, 3),
      location: '',
      status: ExpenseStatus.actual,
      includeInSplit: true,
      paidBy: const Participant(id: 'p3', name: 'Carol'),
      paidFor: const [Participant(id: 'p3', name: 'Carol')],
    ));
    await ExpensePhotoStore.saveFromPath(source.id, await makeSourceJpeg());

    await repo.deleteCustomCategory('t1', 'Duplicate drinks', replacementKey: 'drinks');

    final moved = (await repo.getExpenses('t1')).single;
    expect(moved.category, 'drinks');
    expect(moved.id, source.id);
    expect(moved.amount, source.amount);
    expect(moved.amountInHomeCurrency, source.amountInHomeCurrency);
    expect(moved.description, source.description);
    expect(moved.date, source.date);
    expect(moved.endDate, source.endDate);
    expect(moved.location, source.location);
    expect(moved.excludeFromBreakdown, source.excludeFromBreakdown);
    expect(moved.createdAt, source.createdAt);
    expect(moved.status, source.status);
    expect(moved.includeInSplit, source.includeInSplit);
    expect(moved.paidBy, source.paidBy);
    expect(moved.paidFor, source.paidFor);
    expect(await ExpensePhotoStore.hasPhoto(source.id), isTrue);
    expect(await repo.getCustomCategories('t1'), isEmpty);
    expect((await repo.getExpenses('t2')).single.category, 'Duplicate drinks');
    expect(await repo.getCustomCategories('t2'), ['Duplicate drinks']);
  });

  test('deleteCustomCategory rolls back when its replacement is not available', () async {
    await repo.createTrip(makeTrip());
    await repo.addCustomCategory('t1', 'Duplicate drinks');
    await repo.addCustomCategory('t1', 'Hidden target');
    await repo.saveCategorySetting('t1', const CategorySetting(key: 'Hidden target', hidden: true));
    await repo.addExpense(Expense(
      id: 'e-delete-rollback',
      tripId: 't1',
      category: 'Duplicate drinks',
      amount: Money.fromMajor(12.34, 'EUR'),
      amountInHomeCurrency: Money.fromMajor(12.34, 'EUR'),
      description: 'Cocktail',
      date: DateTime.utc(2026, 1, 3),
      endDate: DateTime.utc(2026, 1, 3),
      location: 'Bar',
      status: ExpenseStatus.actual,
      includeInSplit: true,
      paidBy: alice,
      paidFor: [alice],
    ));

    await expectLater(
      repo.deleteCustomCategory('t1', 'Duplicate drinks', replacementKey: 'Hidden target'),
      throwsArgumentError,
    );

    expect((await repo.getExpenses('t1')).single.category, 'Duplicate drinks');
    expect(await repo.getCustomCategories('t1'), contains('Duplicate drinks'));
  });

  test('deleteCustomCategory does not restore the deleted key through backup import', () async {
    final trip = makeTrip();
    await repo.createTrip(trip);
    await repo.addCustomCategory(trip.id, 'Duplicate drinks');
    await repo.addExpense(Expense(
      id: 'e-delete-backup',
      tripId: trip.id,
      category: 'Duplicate drinks',
      amount: Money.fromMajor(12.34, 'EUR'),
      amountInHomeCurrency: Money.fromMajor(12.34, 'EUR'),
      description: 'Cocktail',
      date: DateTime.utc(2026, 1, 3),
      endDate: DateTime.utc(2026, 1, 3),
      location: 'Bar',
      status: ExpenseStatus.actual,
      includeInSplit: true,
      paidBy: alice,
      paidFor: [alice],
    ));
    await repo.deleteCustomCategory(trip.id, 'Duplicate drinks', replacementKey: 'drinks');
    final backup = await repo.exportAllTripsToJson();

    final freshDb = AppDatabase.memory();
    addTearDown(freshDb.close);
    final restoredRepo = TripRepository(freshDb);
    await restoredRepo.importAllTripsFromJson(backup);

    expect(await restoredRepo.getCustomCategories(trip.id), isEmpty);
    expect((await restoredRepo.getExpenses(trip.id)).single.category, 'drinks');
  });

  test('rental complete backup survives import and malformed times write nothing', () async {
    await repo.createTrip(makeTrip());
    await repo.addExpense(Expense(
      id: 'backup-rental', tripId: 't1', category: 'transport',
      amount: Money.fromMajor(400, 'EUR'),
      amountInHomeCurrency: Money.fromMajor(400, 'EUR'),
      description: 'Car rental', date: DateTime.utc(2026, 1, 1),
      endDate: DateTime.utc(2026, 1, 5), location: '',
      rentalPickupMinutes: 660, rentalReturnMinutes: 660,
      status: ExpenseStatus.actual, includeInSplit: true,
      paidBy: alice, paidFor: [alice, bob],
    ));
    final backup = await repo.exportAllTripsToJson();
    final freshDb = AppDatabase.memory();
    addTearDown(freshDb.close);
    final restored = TripRepository(freshDb);
    await restored.importAllTripsFromJson(backup);
    final expense = (await restored.getExpenses('t1')).single;
    expect(expense.coveredDays, 4);
    expect(expense.rentalPickupMinutes, 660);
    expect(expense.rentalReturnMinutes, 660);
    expect(expense.amount.minorUnits, 40000);
    final row = ((backup['trips'] as List).single['expenses'] as List).single;
    row.remove('rentalReturnMinutes');
    final emptyDb = AppDatabase.memory();
    addTearDown(emptyDb.close);
    final emptyRepo = TripRepository(emptyDb);
    await expectLater(emptyRepo.importAllTripsFromJson(backup), throwsArgumentError);
    expect(await emptyRepo.getAllTrips(), isEmpty);
  });

  group('export/import', () {
    test('invalid category settings are rejected before creating imported trips', () async {
      final backup = backupToJson([TripBundle(trip: makeTrip(), expenses: const [], exchangeRates: const [])]);
      final tripJson = (backup['trips'] as List).single as Map<String, dynamic>;
      tripJson['categorySettings'] = [{'key': 'food', 'displayName': '   '}];
      await expectLater(repo.importAllTripsFromJson(backup), throwsFormatException);
      expect(await repo.getAllTrips(), isEmpty);
    });

    test('v6 complete backup restores every legacy field and photo without mixing records', () async {
      final trip = makeTrip();
      await repo.createTrip(trip);
      await repo.setExchangeRate(trip.id,
          const ExchangeRate(fromCurrency: 'JPY', toCurrency: 'EUR', rate: 0.006));
      await repo.addCustomCategory(trip.id, '纪念品');
      for (var i = 0; i < 3; i++) {
        await repo.addExpense(Expense(
          id: 'legacy-$i',
          tripId: trip.id,
          category: i == 1 ? '纪念品' : 'accommodation',
          amount: Money(minorUnits: 10001 + i, currencyCode: 'JPY'),
          amountInHomeCurrency: Money(minorUnits: 61 + i, currencyCode: 'EUR'),
          description: '旧旅行记录 $i',
          date: DateTime.utc(2026, 1, 2 + i),
          endDate: DateTime.utc(2026, 1, 5 + i),
          location: i == 0 ? '东京' : '京都',
          excludeFromBreakdown: i == 1,
          status: i == 0 ? ExpenseStatus.actual : ExpenseStatus.planned,
          includeInSplit: i != 1,
          paidBy: i == 1 ? bob : alice,
          paidFor: i == 1 ? [bob] : [alice, bob],
        ));
      }
      final sourceJpeg = await makeSourceJpeg();
      await TripPhotoStore.saveFromPath(trip.id, sourceJpeg);
      await ExpensePhotoStore.saveFromPath('legacy-0', sourceJpeg);
      final secondPhoto = img.Image(width: 20, height: 20);
      img.fill(secondPhoto, color: img.ColorRgb8(180, 50, 80));
      await ExpensePhotoStore.writeBase64(
          'legacy-2', base64Encode(img.encodeJpg(secondPhoto)));

      // v1.0.2 exports exactly these fields, without the two v7 additions.
      final legacy = await repo.exportAllTripsToJson();
      legacy['schemaVersion'] = 6;
      final original = (legacy['trips'] as List).single as Map<String, dynamic>;
      for (final raw in original['expenses'] as List) {
        final row = raw as Map<String, dynamic>;
        row.remove('spreadAcrossDays');
        row.remove('createdAt');
      }
      // Remove source files so the restored photos cannot accidentally be
      // read from the original app's storage in this isolated test.
      await TripPhotoStore.delete(trip.id);
      await ExpensePhotoStore.delete('legacy-0');
      await ExpensePhotoStore.delete('legacy-2');
      final freshDb = AppDatabase.memory();
      addTearDown(freshDb.close);
      final restoredRepo = TripRepository(freshDb);
      final decoded = jsonDecode(jsonEncode(legacy)) as Map<String, dynamic>;
      expect(await restoredRepo.importAllTripsFromJson(decoded), 1);
      final restored = await restoredRepo.exportAllTripsToJson();
      final roundTrip = (restored['trips'] as List).single as Map<String, dynamic>;
      for (final raw in roundTrip['expenses'] as List) {
        final row = raw as Map<String, dynamic>;
        expect(row.remove('spreadAcrossDays'), true);
        row.remove('createdAt');
      }
      expect(roundTrip, original);
      expect(await restoredRepo.getAllTrips(), hasLength(1));
      final restoredExpenses = await restoredRepo.getExpenses(trip.id);
      expect(restoredExpenses, hasLength(3));
      for (final expense in restoredExpenses) {
        final shares = dailyExpenseAllocations(expense);
        expect(shares, hasLength(4));
        expect(shares.fold<int>(0, (sum, share) => sum + share.amount.minorUnits),
            expense.amount.minorUnits);
        expect(shares.fold<int>(0, (sum, share) => sum + share.amountInHomeCurrency.minorUnits),
            expense.amountInHomeCurrency.minorUnits);
      }
    });

    test('exportAllTripsToJson then importAllTripsFromJson (into a fresh db) round-trips '
        'a trip with an expense, a rate, and a custom category', () async {
      final trip = makeTrip();
      await repo.createTrip(trip);
      await repo.setExchangeRate(
          trip.id, const ExchangeRate(fromCurrency: 'JPY', toCurrency: 'EUR', rate: 0.006));
      await repo.addCustomCategory(trip.id, 'Souvenirs');
      await repo.addExpense(Expense(
        id: 'e1',
        tripId: trip.id,
        category: 'Souvenirs',
        amount: Money.fromMajor(1000, 'JPY'),
        amountInHomeCurrency: Money.fromMajor(6, 'EUR'),
        description: 'Ramen',
        date: DateTime(2026, 1, 2),
        endDate: DateTime(2026, 1, 2),
        location: '',
        status: ExpenseStatus.actual,
        includeInSplit: true,
        paidBy: alice,
        paidFor: [alice],
      ));

      final json = await repo.exportAllTripsToJson();

      final freshDb = AppDatabase.memory();
      final freshRepo = TripRepository(freshDb);
      final importedCount = await freshRepo.importAllTripsFromJson(json);
      expect(importedCount, 1);

      final restoredTrip = await freshRepo.getTrip(trip.id);
      expect(restoredTrip, isNotNull);
      expect(restoredTrip!.name, trip.name);
      final restoredExpenses = await freshRepo.getExpenses(trip.id);
      expect(restoredExpenses, hasLength(1));
      expect(restoredExpenses.single.description, 'Ramen');
      expect(restoredExpenses.single.category, 'Souvenirs');
      final restoredRates = await freshRepo.getExchangeRates(trip.id);
      expect(restoredRates, hasLength(1));
      expect(restoredRates.single.fromCurrency, 'JPY');
      final restoredCategories = await freshRepo.getCustomCategories(trip.id);
      expect(restoredCategories, ['Souvenirs']);

      await freshDb.close();
    });

    test('export/import preserves built-in and hidden custom category settings', () async {
      final trip = makeTrip();
      await repo.createTrip(trip);
      await repo.addCustomCategory(trip.id, 'Souvenirs');
      await repo.saveCategorySetting(
        trip.id,
        const CategorySetting(key: 'food', displayName: 'Meals', iconKey: 'groceries'),
      );
      await repo.saveCategorySetting(
        trip.id,
        const CategorySetting(key: 'Souvenirs', iconKey: 'gifts', hidden: true),
      );

      final backup = await repo.exportAllTripsToJson();
      final freshDb = AppDatabase.memory();
      addTearDown(freshDb.close);
      final restoredRepo = TripRepository(freshDb);
      await restoredRepo.importAllTripsFromJson(backup);

      expect(await restoredRepo.getCategorySettings(trip.id), const [
        CategorySetting(key: 'Souvenirs', iconKey: 'gifts', hidden: true),
        CategorySetting(key: 'food', displayName: 'Meals', iconKey: 'groceries'),
      ]);
      expect(await restoredRepo.getCustomCategories(trip.id), ['Souvenirs']);
    });

    test('importing a v7 backup without category settings leaves them empty', () async {
      final v7Backup = backupToJson([TripBundle(
        trip: makeTrip(),
        expenses: const [],
        exchangeRates: const [],
        customCategories: const ['Souvenirs'],
      )]);
      v7Backup['schemaVersion'] = 7;
      final tripJson = (v7Backup['trips'] as List).single as Map<String, dynamic>;
      tripJson.remove('categorySettings');

      await repo.importAllTripsFromJson(v7Backup);
      expect(await repo.getCategorySettings('t1'), isEmpty);
      expect(await repo.getCustomCategories('t1'), ['Souvenirs']);
    });

    test('exportAllTripsToJson then importAllTripsFromJson round-trips a trip\'s photo', () async {
      final trip = makeTrip();
      await repo.createTrip(trip);
      await TripPhotoStore.saveFromPath(trip.id, await makeSourceJpeg());
      final originalBytes = await (await TripPhotoStore.photoFile(trip.id)).readAsBytes();

      final json = await repo.exportAllTripsToJson();

      final freshDb = AppDatabase.memory();
      final freshRepo = TripRepository(freshDb);
      await freshRepo.importAllTripsFromJson(json);

      expect(await TripPhotoStore.hasPhoto(trip.id), isTrue);
      final restoredBytes = await (await TripPhotoStore.photoFile(trip.id)).readAsBytes();
      expect(restoredBytes, originalBytes);

      await freshDb.close();
    });

    test('exportAllTripsToJson then importAllTripsFromJson round-trips an expense\'s photo',
        () async {
      final trip = makeTrip();
      await repo.createTrip(trip);
      await repo.addExpense(Expense(
        id: 'e1',
        tripId: trip.id,
        category: 'food',
        amount: Money.fromMajor(30, 'EUR'),
        amountInHomeCurrency: Money.fromMajor(30, 'EUR'),
        description: 'Dinner',
        date: DateTime(2026, 1, 3),
        endDate: DateTime(2026, 1, 3),
        location: '',
        status: ExpenseStatus.actual,
        includeInSplit: true,
        paidBy: alice,
        paidFor: [alice],
      ));
      await ExpensePhotoStore.saveFromPath('e1', await makeSourceJpeg());
      final originalBytes = await (await ExpensePhotoStore.photoFile('e1')).readAsBytes();

      final json = await repo.exportAllTripsToJson();

      final freshDb = AppDatabase.memory();
      final freshRepo = TripRepository(freshDb);
      await freshRepo.importAllTripsFromJson(json);

      expect(await ExpensePhotoStore.hasPhoto('e1'), isTrue);
      final restoredBytes = await (await ExpensePhotoStore.photoFile('e1')).readAsBytes();
      expect(restoredBytes, originalBytes);

      await freshDb.close();
    });

    test('exportAllTripsToJson omits the photo key for a trip with no stored photo', () async {
      await repo.createTrip(makeTrip());
      final json = await repo.exportAllTripsToJson();
      final tripJson = (json['trips'] as List).single as Map<String, dynamic>;
      expect(tripJson.containsKey('photo'), isFalse);
    });

    test('importAllTripsFromJson restores a v1 backup (no customCategories key) with an empty '
        'custom category list, instead of failing', () async {
      final trip = makeTrip();
      final v1Json = {
        'schemaVersion': 1,
        'exportedAt': DateTime.now().toUtc().toIso8601String(),
        'trips': [
          {
            'id': trip.id,
            'name': trip.name,
            'startDate': '2026-01-01',
            'endDate': '2026-01-10',
            'homeCurrency': trip.homeCurrency,
            'totalBudgetMinorUnits': trip.totalBudget.minorUnits,
            'participants': [
              {'id': alice.id, 'name': alice.name},
            ],
            'expenses': <Map<String, dynamic>>[],
            'exchangeRates': <Map<String, dynamic>>[],
            // no 'customCategories' key — this is what a real v1 export looked like
          },
        ],
      };

      final importedCount = await repo.importAllTripsFromJson(v1Json);
      expect(importedCount, 1);
      expect(await repo.getCustomCategories(trip.id), isEmpty);
    });

    test('exportAllTripsToJson with zero trips produces an empty trips list', () async {
      final json = await repo.exportAllTripsToJson();
      expect(json['trips'], isEmpty);
    });

    test('importAllTripsFromJson rejects a backup with a newer schemaVersion', () async {
      final json = {
        'schemaVersion': kBackupSchemaVersion + 1,
        'exportedAt': DateTime.now().toUtc().toIso8601String(),
        'trips': <Map<String, dynamic>>[],
      };
      expect(
        () => repo.importAllTripsFromJson(json),
        throwsA(isA<UnsupportedBackupVersionException>()),
      );
    });
  });

  test('a failed import leaves no rows or photos behind, so it can be retried', () async {
    final dir = await Directory.systemTemp.createTemp('failed_import_test');
    addTearDown(() => dir.delete(recursive: true));
    FakePathProviderPlatform.install(dir.path);
    TripPhotoStore.resetForTesting();
    ExpensePhotoStore.resetForTesting();
    Map<String, dynamic> backup({required String secondPhoto}) => backupToJson([
          for (final (id, photo) in [('a', 'AAAA'), ('b', secondPhoto)])
            TripBundle(
              trip: Trip(
                id: id,
                name: id,
                startDate: DateTime.utc(2026, 1, 1),
                endDate: DateTime.utc(2026, 1, 2),
                homeCurrency: 'EUR',
                totalBudget: const Money(minorUnits: 0, currencyCode: 'EUR'),
                participants: [Participant(id: 'p-$id', name: 'Me')],
              ),
              expenses: const [],
              exchangeRates: const [],
              photoBase64: photo,
            ),
        ]);
    final target = AppDatabase.memory();
    addTearDown(target.close);
    final targetRepo = TripRepository(target);

    await expectLater(
        targetRepo.importAllTripsFromJson(backup(secondPhoto: '%broken%')), throwsFormatException);
    expect(await targetRepo.getAllTrips(), isEmpty);
    expect(await TripPhotoStore.hasPhoto('a'), isFalse);

    expect(await targetRepo.importAllTripsFromJson(backup(secondPhoto: 'AAAA')), 2);
    expect(await TripPhotoStore.hasPhoto('b'), isTrue);
  });
}
