import 'package:flutter_test/flutter_test.dart';
import 'package:travelspendplus/domain/money.dart';
import 'package:travelspendplus/domain/participant.dart';
import 'package:travelspendplus/domain/trip.dart';
import 'package:travelspendplus/domain/expense.dart';
import 'package:travelspendplus/domain/budget_calculator.dart';

void main() {
  final alice = Participant(id: 'p1', name: 'Alice');

  Trip makeTenDayTrip() => Trip(
        id: 't1',
        name: 'Japan',
        startDate: DateTime(2026, 1, 1),
        endDate: DateTime(2026, 1, 10),
        homeCurrency: 'EUR',
        totalBudget: Money.fromMajor(1000.00, 'EUR'),
        participants: [alice],
      );

  Expense actualExpense(double amountEur, DateTime date) => Expense(
        id: 'e-${date.day}',
        tripId: 't1',
        category: 'Food',
        amount: Money.fromMajor(amountEur, 'EUR'),
        amountInHomeCurrency: Money.fromMajor(amountEur, 'EUR'),
        description: 'expense',
        date: date,
        endDate: date,
        location: '',
        status: ExpenseStatus.actual,
        includeInSplit: true,
        paidBy: alice,
        paidFor: [alice],
      );

  test('matches the official TravelSpend worked example exactly: '
      '10-day trip, EUR1000 budget, EUR800 spent in the first 6 days, '
      'EUR200 remaining, 4 days left => EUR50/day '
      '(verified 2026-07-23 against help.travel-spend.com directly, '
      'NOT the swapped-label numbers narrated in docs/design.md prose)', () {
    final trip = makeTenDayTrip();
    final expenses = [actualExpense(800.00, DateTime(2026, 1, 3))]; // spent within the first 6 days
    final daily = BudgetCalculator.remainingDailyBudget(
      trip: trip,
      expenses: expenses,
      asOf: DateTime(2026, 1, 7), // start of day 7: 6 days elapsed, 4 remain (7,8,9,10)
    );
    expect(daily, isNotNull);
    expect(daily!.major, closeTo(50.00, 0.01));
  });

  test('returns null once the trip has fully ended', () {
    final trip = makeTenDayTrip();
    final daily = BudgetCalculator.remainingDailyBudget(
      trip: trip,
      expenses: [],
      asOf: DateTime(2026, 1, 11), // day after the trip ends
    );
    expect(daily, isNull);
  });

  test('planned expenses count toward daily budget by default', () {
    final trip = makeTenDayTrip();
    final planned = Expense(
      id: 'e-planned',
      tripId: 't1',
      category: 'Hotel',
      amount: Money.fromMajor(400.00, 'EUR'),
      amountInHomeCurrency: Money.fromMajor(400.00, 'EUR'),
      description: 'hotel',
      date: DateTime(2026, 1, 9), // a future date within the trip
      endDate: DateTime(2026, 1, 9),
      location: '',
      status: ExpenseStatus.planned,
      includeInSplit: false,
      paidBy: alice,
      paidFor: [alice],
    );
    final expenses = [actualExpense(800.00, DateTime(2026, 1, 3)), planned];
    final daily = BudgetCalculator.remainingDailyBudget(
      trip: trip,
      expenses: expenses,
      asOf: DateTime(2026, 1, 7),
    );
    // remaining = 1000 - 800 - 400 = -200 (over budget once the planned hotel is counted)
    expect(daily!.major, closeTo(-50.00, 0.01)); // -200 / 4 days
  });

  test('includePlannedInDailyBudget=false excludes planned expenses', () {
    final trip = makeTenDayTrip();
    final planned = Expense(
      id: 'e-planned',
      tripId: 't1',
      category: 'Hotel',
      amount: Money.fromMajor(400.00, 'EUR'),
      amountInHomeCurrency: Money.fromMajor(400.00, 'EUR'),
      description: 'hotel',
      date: DateTime(2026, 1, 9),
      endDate: DateTime(2026, 1, 9),
      location: '',
      status: ExpenseStatus.planned,
      includeInSplit: false,
      paidBy: alice,
      paidFor: [alice],
    );
    final expenses = [actualExpense(800.00, DateTime(2026, 1, 3)), planned];
    final daily = BudgetCalculator.remainingDailyBudget(
      trip: trip,
      expenses: expenses,
      asOf: DateTime(2026, 1, 7),
      includePlannedInDailyBudget: false,
    );
    expect(daily!.major, closeTo(50.00, 0.01)); // planned hotel excluded, same as the base example
  });

  test('money spent today reduces the daily budget right away', () {
    final trip = makeTenDayTrip();
    final actualToday = actualExpense(100.00, DateTime(2026, 1, 7, 14, 30));
    final expenses = [actualExpense(800.00, DateTime(2026, 1, 3)), actualToday];
    final daily = BudgetCalculator.remainingDailyBudget(
      trip: trip,
      expenses: expenses,
      asOf: DateTime(2026, 1, 7, 20),
    );
    expect(daily!.major, closeTo(25.00, 0.01)); // (1000 - 800 - 100) / 4 days
  });

  test('marking a planned expense dated today as spent leaves the daily budget unchanged', () {
    final trip = makeTenDayTrip();
    final spent = actualExpense(100.00, DateTime(2026, 1, 7));
    Money? dailyWith(Expense e) => BudgetCalculator.remainingDailyBudget(
        trip: trip, expenses: [e], asOf: DateTime(2026, 1, 7));

    expect(dailyWith(spent.copyWith(status: ExpenseStatus.planned)), dailyWith(spent));
  });

  test('a planned expense marked as actual with a future date still counts '
      'toward usedSoFar — converting planned to actual must not make '
      'future-dated committed spending disappear from the daily budget', () {
    final trip = makeTenDayTrip();
    final actualFuture = actualExpense(400.00, DateTime(2026, 1, 9));
    final expenses = [actualExpense(800.00, DateTime(2026, 1, 3)), actualFuture];
    final daily = BudgetCalculator.remainingDailyBudget(
      trip: trip,
      expenses: expenses,
      asOf: DateTime(2026, 1, 7),
    );
    // remaining = 1000 - 800 - 400 = -200, same total as the "planned counts" test above
    expect(daily!.major, closeTo(-50.00, 0.01));
  });

  test('four-day rental contributes its total over all seven trip days', () {
    final trip = Trip(id: 't1', name: 'Seven days', startDate: DateTime.utc(2026, 1, 1),
        endDate: DateTime.utc(2026, 1, 7), homeCurrency: 'EUR',
        totalBudget: Money.fromMajor(1000, 'EUR'), participants: [alice]);
    final rental = actualExpense(400, DateTime.utc(2026, 1, 2))
        .copyWith(endDate: DateTime.utc(2026, 1, 5));
    expect(dailyExpenseAllocations(rental).map((a) => a.amount.major), [100, 100, 100, 100]);
    expect(BudgetCalculator.averageDailySpendForTrip(trip: trip, expenses: [rental]).major,
        closeTo(400 / 7, 0.01));
    expect(BudgetCalculator.averageDailySpendSoFar(trip: trip, expenses: [rental],
        asOf: DateTime.utc(2026, 1, 7))!.major, closeTo(400 / 7, 0.01));
    expect(BudgetCalculator.averageDailySpendSoFar(trip: trip, expenses: [rental],
        asOf: DateTime.utc(2026, 1, 3))!.major, closeTo(200 / 3, 0.01));
    expect(BudgetCalculator.averageDailySpendForTrip(trip: trip,
        expenses: [rental.copyWith(status: ExpenseStatus.planned)]).minorUnits, 0);
  });

  test('averageDailySpendSoFar divides actual spend by elapsed trip days', () {
    final trip = makeTenDayTrip();
    final expenses = [actualExpense(800.00, DateTime(2026, 1, 3))];
    final avg = BudgetCalculator.averageDailySpendSoFar(
      trip: trip,
      expenses: expenses,
      asOf: DateTime(2026, 1, 7), // day 7: 7 days elapsed (1..7 inclusive)
    );
    expect(avg, isNotNull);
    expect(avg!.major, closeTo(800.00 / 7, 0.01));
  });

  test(
    'averageDailySpendSoFar includes only spread allocations through today',
    () {
      final trip = makeTenDayTrip();
      final hotel = Expense(
        id: 'e-hotel',
        tripId: trip.id,
        category: 'lodging',
        amount: Money.fromMajor(1000, 'EUR'),
        amountInHomeCurrency: Money.fromMajor(1000, 'EUR'),
        description: 'Hotel',
        date: DateTime.utc(2026, 1, 1),
        endDate: DateTime.utc(2026, 1, 10),
        location: '',
        status: ExpenseStatus.actual,
        includeInSplit: true,
        paidBy: alice,
        paidFor: [alice],
      );
      final dayOneExpense = actualExpense(50, DateTime.utc(2026, 1, 1));
      final dayTwoExpense = actualExpense(70, DateTime.utc(2026, 1, 2));

      final firstDay = BudgetCalculator.averageDailySpendSoFar(
        trip: trip,
        expenses: [hotel, dayOneExpense, dayTwoExpense],
        asOf: DateTime.utc(2026, 1, 1),
      );
      final secondDay = BudgetCalculator.averageDailySpendSoFar(
        trip: trip,
        expenses: [hotel, dayOneExpense, dayTwoExpense],
        asOf: DateTime.utc(2026, 1, 2),
      );

      expect(firstDay!.major, 150);
      expect(secondDay!.major, 160);
    },
  );

  test('averageDailySpendSoFar ignores planned expenses', () {
    final trip = makeTenDayTrip();
    final planned = Expense(
      id: 'e-planned',
      tripId: 't1',
      category: 'Hotel',
      amount: Money.fromMajor(400.00, 'EUR'),
      amountInHomeCurrency: Money.fromMajor(400.00, 'EUR'),
      description: 'hotel',
      date: DateTime(2026, 1, 9),
      endDate: DateTime(2026, 1, 9),
      location: '',
      status: ExpenseStatus.planned,
      includeInSplit: false,
      paidBy: alice,
      paidFor: [alice],
    );
    final expenses = [actualExpense(800.00, DateTime(2026, 1, 3)), planned];
    final avg = BudgetCalculator.averageDailySpendSoFar(
      trip: trip,
      expenses: expenses,
      asOf: DateTime(2026, 1, 7),
    );
    expect(avg!.major, closeTo(800.00 / 7, 0.01));
  });

  test('averageDailySpendSoFar returns null before the trip has started with nothing spent yet',
      () {
    final trip = makeTenDayTrip();
    final avg = BudgetCalculator.averageDailySpendSoFar(
      trip: trip,
      expenses: [],
      asOf: DateTime(2025, 12, 31),
    );
    expect(avg, isNull);
  });

  test(
      'averageDailySpendSoFar divides by the full trip length when actual money has already '
      'been spent before the trip starts (e.g. a flight booked ahead of time)', () {
    final trip = makeTenDayTrip(); // Jan 1 - Jan 10, 2026 (10 days)
    final avg = BudgetCalculator.averageDailySpendSoFar(
      trip: trip,
      expenses: [actualExpense(1000.00, DateTime(2025, 12, 20))],
      asOf: DateTime(2025, 12, 31), // before the trip starts
    );
    expect(avg, isNotNull);
    expect(avg!.major, closeTo(1000.00 / 10, 0.01));
  });

  test('averageDailySpendSoFar clamps elapsed days to the trip length once it has ended', () {
    final trip = makeTenDayTrip();
    final expenses = [actualExpense(1000.00, DateTime(2026, 1, 3))];
    final avg = BudgetCalculator.averageDailySpendSoFar(
      trip: trip,
      expenses: expenses,
      asOf: DateTime(2026, 2, 1), // long after the trip ended
    );
    expect(avg!.major, closeTo(1000.00 / 10, 0.01)); // divided by the trip's 10 days, not more
  });

  test('summarize totals planned and actual separately', () {
    final trip = makeTenDayTrip();
    final planned = Expense(
      id: 'e-planned',
      tripId: 't1',
      category: 'Hotel',
      amount: Money.fromMajor(400.00, 'EUR'),
      amountInHomeCurrency: Money.fromMajor(400.00, 'EUR'),
      description: 'hotel',
      date: DateTime(2026, 1, 9),
      endDate: DateTime(2026, 1, 9),
      location: '',
      status: ExpenseStatus.planned,
      includeInSplit: false,
      paidBy: alice,
      paidFor: [alice],
    );
    final summary = BudgetCalculator.summarize(
      trip: trip,
      expenses: [actualExpense(800.00, DateTime(2026, 1, 3)), planned],
    );
    expect(summary.actualTotal.major, closeTo(800.00, 0.01));
    expect(summary.plannedTotal.major, closeTo(400.00, 0.01));
    expect(summary.remaining.major, closeTo(-200.00, 0.01));
  });
}
