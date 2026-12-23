import 'civil_date.dart';
import 'money.dart';
import 'trip.dart';
import 'expense.dart';

class BudgetSummary {
  final Money totalBudget;
  final Money plannedTotal;
  final Money actualTotal;
  final Money remaining;

  const BudgetSummary({
    required this.totalBudget,
    required this.plannedTotal,
    required this.actualTotal,
    required this.remaining,
  });
}

class BudgetCalculator {
  static BudgetSummary summarize({required Trip trip, required List<Expense> expenses}) {
    Money planned = Money(minorUnits: 0, currencyCode: trip.homeCurrency);
    Money actual = Money(minorUnits: 0, currencyCode: trip.homeCurrency);
    for (final e in expenses) {
      if (e.status == ExpenseStatus.planned) {
        planned = planned + e.amountInHomeCurrency;
      } else {
        actual = actual + e.amountInHomeCurrency;
      }
    }
    return BudgetSummary(
      totalBudget: trip.totalBudget,
      plannedTotal: planned,
      actualTotal: actual,
      remaining: trip.totalBudget - planned - actual,
    );
  }

  /// What is left of the total budget right now, divided by the number of
  /// days left including [asOf]'s day (docs/design.md section 1). Everything
  /// recorded counts the moment it's recorded, whatever its date, so the
  /// figure always equals the "remaining" shown in the budget card divided by
  /// the days left. Marking a planned expense as spent for the same amount
  /// therefore leaves it unchanged. Returns null once the trip is over.
  static Money? remainingDailyBudget({
    required Trip trip,
    required List<Expense> expenses,
    required DateTime asOf,
    bool includePlannedInDailyBudget = true,
  }) {
    // Normalized to UTC-midnight civil dates (see civil_date.dart) so this
    // arithmetic is exact across a DST transition and independent of
    // whatever timezone `asOf`/`trip.endDate` happen to carry.
    final daysLeft = civilDate(trip.endDate).difference(civilDate(asOf)).inDays + 1;
    if (daysLeft <= 0) return null;

    final summary = summarize(trip: trip, expenses: expenses);
    final remaining = includePlannedInDailyBudget
        ? summary.remaining
        : summary.remaining + summary.plannedTotal;
    return remaining.dividedBy(daysLeft);
  }

  /// Actual source totals averaged over the full trip, regardless of the
  /// duration of any individual expense. Planned costs are excluded.
  static Money averageDailySpendForTrip({required Trip trip, required List<Expense> expenses}) {
    return summarize(trip: trip, expenses: expenses).actualTotal.dividedBy(trip.totalDays);
  }

  /// Actual allocated spending through [asOf], divided by trip days elapsed
  /// up to and including [asOf]'s day — independent of [Trip.totalBudget],
  /// so it's meaningful even when no budget was set. A spread expense only
  /// contributes its shares through today; future shares are excluded.
  ///
  /// Before the trip has started, no days have "elapsed" within it, but
  /// money can already be actually spent (e.g. a flight booked ahead of
  /// time) — in that case this instead divides by the trip's full planned
  /// length, giving a forward-looking run rate. Returns null only when
  /// there's nothing to show: the trip hasn't started and nothing has been
  /// actually spent yet.
  static Money? averageDailySpendSoFar({
    required Trip trip,
    required List<Expense> expenses,
    required DateTime asOf,
  }) {
    Money spentSoFar = Money(minorUnits: 0, currencyCode: trip.homeCurrency);
    final today = civilDate(asOf);
    for (final e in expenses) {
      if (e.status != ExpenseStatus.actual) continue;
      for (final allocation in dailyExpenseAllocations(e)) {
        if (allocation.date.isAfter(today)) continue;
        spentSoFar = spentSoFar + allocation.amountInHomeCurrency;
      }
    }

    final startOfTrip = civilDate(trip.startDate);
    if (today.isBefore(startOfTrip)) {
      if (spentSoFar.minorUnits == 0) return null;
      return spentSoFar.dividedBy(trip.totalDays);
    }

    final effectiveEnd =
        today.isAfter(civilDate(trip.endDate)) ? civilDate(trip.endDate) : today;
    final elapsedDays = effectiveEnd.difference(startOfTrip).inDays + 1;
    return spentSoFar.dividedBy(elapsedDays);
  }
}
