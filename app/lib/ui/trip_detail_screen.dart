// app/lib/ui/trip_detail_screen.dart
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:travelspendplus/l10n/app_localizations.dart';

import '../domain/backup.dart';
import '../domain/budget_calculator.dart';
import '../domain/category_breakdown.dart';
import '../domain/civil_date.dart';
import '../domain/currency_converter.dart';
import '../domain/exchange_rate.dart';
import '../domain/expense.dart';
import '../domain/expense_category.dart';
import '../domain/money.dart';
import '../domain/trip.dart';
import '../persistence/trip_repository.dart';
import '../services/expense_photo_store.dart';
import '../services/trip_photo_store.dart';
import 'add_expense_screen.dart';
import 'category_settings_screen.dart';
import 'create_trip_screen.dart';
import 'exchange_rate_settings_screen.dart';
import 'file_io.dart' as file_io;
import 'formatting.dart';
import 'theme.dart';

// A small round avatar showing the trip's stored photo, if any — renders
// nothing (zero-size) for a trip with no photo, matching
// trip_list_screen.dart's equivalent thumbnail widget.
class _TripPhotoAvatar extends StatelessWidget {
  final String tripId;
  const _TripPhotoAvatar({required this.tripId});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: TripPhotoStore.hasPhoto(tripId),
      builder: (context, snapshot) {
        if (snapshot.data != true) return const SizedBox.shrink();
        return FutureBuilder<File>(
          future: TripPhotoStore.photoFile(tripId),
          builder: (context, fileSnapshot) {
            if (!fileSnapshot.hasData) return const SizedBox.shrink();
            return CircleAvatar(
              radius: 32,
              backgroundImage: FileImage(fileSnapshot.data!),
            );
          },
        );
      },
    );
  }
}

// A small round avatar for one expense list row: shows the expense's
// stored photo if it has one, the category icon otherwise. Mirrors
// _TripPhotoAvatar's hasPhoto-then-photoFile FutureBuilder shape, just
// falling back to the category icon instead of a zero-size box.
class _ExpenseLeadingAvatar extends StatelessWidget {
  final Expense expense;
  final List<CategorySetting> categories;
  const _ExpenseLeadingAvatar({required this.expense, this.categories = const []});

  Widget _categoryIconAvatar() => CircleAvatar(
    backgroundColor: AppColors.mutedText.withValues(alpha: 0.15),
    child: Icon(categoryIcon(expense.category, settings: categories), color: AppColors.mutedText),
  );

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: ExpensePhotoStore.hasPhoto(expense.id),
      builder: (context, snapshot) {
        if (snapshot.data != true) return _categoryIconAvatar();
        return FutureBuilder<File>(
          future: ExpensePhotoStore.photoFile(expense.id),
          builder: (context, fileSnapshot) {
            if (!fileSnapshot.hasData) return _categoryIconAvatar();
            return CircleAvatar(backgroundImage: FileImage(fileSnapshot.data!));
          },
        );
      },
    );
  }
}

/// Asks for the amount actually spent; pops with it, or null when cancelled.
/// Owns its controller so it's disposed with the dialog's own Element, after
/// the closing transition (see _AddCategoryDialog in add_expense_screen.dart).
class _MarkAsSpentDialog extends StatefulWidget {
  final Money estimate;
  const _MarkAsSpentDialog({required this.estimate});

  @override
  State<_MarkAsSpentDialog> createState() => _MarkAsSpentDialogState();
}

class _MarkAsSpentDialogState extends State<_MarkAsSpentDialog> {
  late final _controller = TextEditingController(text: widget.estimate.major.toString());
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _confirm() {
    final amount = parseAmountInput(context, _controller.text);
    if (amount == null || amount <= 0) {
      setState(() => _error = AppLocalizations.of(context)!.errorPositiveAmount);
      return;
    }
    Navigator.pop(context, Money.fromMajor(amount, widget.estimate.currencyCode));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l10n.markAsSpent),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(l10n.markAsSpentPrompt),
          TextField(
            key: const Key('actualAmountField'),
            controller: _controller,
            decoration: InputDecoration(errorText: _error),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
        TextButton(onPressed: _confirm, child: Text(l10n.confirm)),
      ],
    );
  }
}

class TripDetailScreen extends StatefulWidget {
  final String tripId;
  final TripRepository repository;
  final Future<String> Function(String filename, String content) writeTempFile;
  final Future<void> Function(String path, {String? subject}) shareFile;

  const TripDetailScreen({
    super.key,
    required this.tripId,
    required this.repository,
    this.writeTempFile = file_io.writeTempFile,
    this.shareFile = file_io.shareFile,
  });

  @override
  State<TripDetailScreen> createState() => _TripDetailScreenState();
}

class _TripDetailData {
  final Trip trip;
  final List<Expense> expenses;
  final List<ExchangeRate> rates;
  _TripDetailData(this.trip, this.expenses, this.rates);
}

class _ExpenseDayGroup {
  final DateTime date;
  final List<DailyExpenseAllocation> allocations;

  const _ExpenseDayGroup({required this.date, required this.allocations});

  Money totalFor(ExpenseStatus status) {
    return allocations.where((item) => item.expense.status == status).fold(
      Money(minorUnits: 0, currencyCode: allocations.first.amountInHomeCurrency.currencyCode),
      (total, item) => total + item.amountInHomeCurrency,
    );
  }
}

List<_ExpenseDayGroup> _groupDailyAllocations(List<Expense> expenses) {
  final indexedAllocations =
      <({DailyExpenseAllocation allocation, int index})>[];
  for (var expenseIndex = 0; expenseIndex < expenses.length; expenseIndex++) {
    for (final allocation in dailyExpenseAllocations(expenses[expenseIndex])) {
      indexedAllocations.add((allocation: allocation, index: expenseIndex));
    }
  }
  indexedAllocations.sort((a, b) {
    final byDate = b.allocation.date.compareTo(a.allocation.date);
    if (byDate != 0) return byDate;
    final byCreatedAt = b.allocation.expense.createdAt.compareTo(
      a.allocation.expense.createdAt,
    );
    if (byCreatedAt != 0) return byCreatedAt;
    return a.index.compareTo(b.index);
  });

  final groups = <_ExpenseDayGroup>[];
  for (final entry in indexedAllocations) {
    if (groups.isEmpty || groups.last.date != entry.allocation.date) {
      groups.add(
        _ExpenseDayGroup(date: entry.allocation.date, allocations: []),
      );
    }
    groups.last.allocations.add(entry.allocation);
  }
  return groups;
}

class _TripDetailScreenState extends State<TripDetailScreen> {
  late Future<_TripDetailData> _future;
  List<CategorySetting> _categorySettings = [];
  String _categoryLabel(String key) => categoryLabel(context, key, settings: _categorySettings);

  String _rentalDateTime(DateTime date, int minutes) {
    final time = TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60);
    return '${formatDate(context, date)} ${time.format(context)}';
  }
  IconData _categoryIcon(String key) => categoryIcon(key, settings: _categorySettings);
  String? _viewCurrency; // null = show in home currency
  BreakdownDimension _breakdownDimension = BreakdownDimension.category;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_TripDetailData> _load() async {
    final trip = await widget.repository.getTrip(widget.tripId);
    final expenses = await widget.repository.getExpenses(widget.tripId);
    final rates = await widget.repository.getExchangeRates(widget.tripId);
    _categorySettings = await widget.repository.getCategorySettings(widget.tripId);
    return _TripDetailData(trip!, expenses, rates);
  }

  // Resets _viewCurrency too, not just _future: if the trip's home currency
  // was changed (via ExchangeRateSettingsScreen) while a non-default
  // _viewCurrency was selected, that currency may no longer have a rate
  // entry relative to the *new* home currency, and CurrencyConverter.convert
  // throws in that case. Matches the design spec's own rule that the
  // currency switch is view-only and resets on navigating away.
  //
  // Loads first and only then swaps the data in, already completed: a pending
  // future would replace the list with a spinner and lose the scroll position.
  Future<void> _refresh() async {
    final data = await _load();
    if (!mounted) return;
    setState(() {
      _future = SynchronousFuture(data);
      _viewCurrency = null;
    });
  }

  Future<void> _markAsSpent(Expense expense) async {
    final newAmount = await showDialog<Money>(
      context: context,
      builder: (context) => _MarkAsSpentDialog(estimate: expense.amount),
    );
    if (newAmount == null) return;
    final ratio = expense.amount.minorUnits == 0
        ? 1.0
        : newAmount.minorUnits / expense.amount.minorUnits;
    final newAmountInHome = Money(
      minorUnits: (expense.amountInHomeCurrency.minorUnits * ratio).round(),
      currencyCode: expense.amountInHomeCurrency.currencyCode,
    );
    await widget.repository.updateExpense(
      expense.convertToActual(
        actualAmount: newAmount,
        actualAmountInHomeCurrency: newAmountInHome,
      ),
    );
    _refresh();
  }

  Future<void> _exportCsv(Trip trip, List<Expense> expenses) async {
    final l10n = AppLocalizations.of(context)!;
    try {
      final csv = expensesToCsv(
        expenses,
        headers: [
          l10n.csvHeaderDate,
          l10n.csvHeaderEndDate,
          l10n.csvHeaderCategory,
          l10n.csvHeaderStatus,
          l10n.csvHeaderDescription,
          l10n.csvHeaderLocation,
          l10n.csvHeaderAmount,
          l10n.csvHeaderCurrency,
          l10n.csvHeaderAmountInHomeCurrency,
        ],
        categoryLabel: (key) => _categoryLabel(key),
        statusLabel: (status) => status == ExpenseStatus.actual
            ? l10n.statusActual
            : l10n.statusPlanned,
      );
      final safeName = trip.name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
      final path = await widget.writeTempFile('${safeName}_expenses.csv', csv);
      await widget.shareFile(path, subject: trip.name);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.errorExportFailed)));
    }
  }

  // The dropdown next to the total-budget figure is primarily a *view*
  // switch (see the class-level comment on _refresh), but picking a
  // currency other than the trip's actual home currency is exactly what a
  // user reaches for when they mean to permanently change it — asking here
  // means they don't have to separately discover the exchange-rate screen's
  // own "change home currency" button first.
  Future<void> _onViewCurrencyChanged(String value, Trip trip) async {
    setState(() => _viewCurrency = value);
    if (value == trip.homeCurrency) return;
    final l10n = AppLocalizations.of(context)!;
    final wantsToChange = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(l10n.setAsHomeCurrencyPrompt(value)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.viewOnly),
          ),
          TextButton(
            key: const Key('confirmSetAsHomeCurrencyButton'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.changeHomeCurrency),
          ),
        ],
      ),
    );
    if (wantsToChange != true || !mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ExchangeRateSettingsScreen(
          trip: trip,
          repository: widget.repository,
          initialNewHomeCurrency: value,
        ),
      ),
    );
    _refresh();
  }

  Future<void> _deleteTrip(Trip trip) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.deleteTrip),
        content: Text(l10n.deleteTripConfirm(trip.name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            key: const Key('confirmDeleteTripButton'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.confirm),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await widget.repository.deleteTrip(trip.id);
    if (mounted) Navigator.pop(context, true);
  }

  void _showBreakdownDetails({
    required BreakdownDimension dimension,
    required String sliceKey,
    required List<Expense> expenses,
    required String title,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final matchingExpenses = expenses
        .where((expense) {
          if (expense.excludeFromBreakdown) return false;
          final expenseKey = dimension == BreakdownDimension.category
              ? expense.category
              : expense.location;
          return expenseKey == sliceKey;
        })
        .toList(growable: false);

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        top: false,
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              title: Text(
                title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            for (final expense in matchingExpenses)
              ListTile(
                key: Key('breakdownExpense-${expense.id}'),
                leading: Icon(_categoryIcon(expense.category)),
                title: Text(
                  expense.description.isEmpty
                      ? _categoryLabel(expense.category)
                      : expense.description,
                ),
                subtitle: Text(
                  [
                    formatDate(context, expense.date),
                    if (expense.location.isNotEmpty) expense.location,
                    if (expense.status == ExpenseStatus.planned)
                      l10n.plannedLabel,
                  ].join(' · '),
                ),
                trailing: Text(formatMoney(expense.amount)),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.expenses),
        actions: [
          FutureBuilder<_TripDetailData>(
            future: _future,
            builder: (context, snapshot) {
              if (!snapshot.hasData) return const SizedBox.shrink();
              final trip = snapshot.data!.trip;
              return Row(
                children: [
                  IconButton(
                    tooltip: l10n.manageCategories,
                    icon: const Icon(Icons.category_outlined),
                    onPressed: () async {
                      await Navigator.push(context, MaterialPageRoute(
                        builder: (_) => CategorySettingsScreen(trip: trip, repository: widget.repository),
                      ));
                      if (mounted) _refresh();
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.edit),
                    onPressed: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => CreateTripScreen(
                            repository: widget.repository,
                            existingTrip: trip,
                          ),
                        ),
                      );
                      _refresh();
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.currency_exchange),
                    onPressed: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ExchangeRateSettingsScreen(
                            trip: trip,
                            repository: widget.repository,
                          ),
                        ),
                      );
                      _refresh();
                    },
                  ),
                  IconButton(
                    key: const Key('exportTripCsvButton'),
                    icon: const Icon(Icons.ios_share),
                    tooltip: l10n.exportTripCsv,
                    onPressed: () => _exportCsv(trip, snapshot.data!.expenses),
                  ),
                  IconButton(
                    key: const Key('deleteTripButton'),
                    icon: const Icon(Icons.delete_outline),
                    tooltip: l10n.deleteTrip,
                    onPressed: () => _deleteTrip(trip),
                  ),
                ],
              );
            },
          ),
        ],
      ),
      body: FutureBuilder<_TripDetailData>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final data = snapshot.data!;
          final trip = data.trip;
          final expenses = data.expenses;
          final summary = BudgetCalculator.summarize(
            trip: trip,
            expenses: expenses,
          );
          final breakdown = CategoryBreakdownCalculator.breakdown(
            expenses: expenses,
            homeCurrency: trip.homeCurrency,
            dimension: _breakdownDimension,
          );
          // category_breakdown.dart has no l10n dependency, so the empty
          // "no location set" bucket key ('') is labeled here instead.
          String sliceLabel(String key) {
            if (_breakdownDimension == BreakdownDimension.location) {
              return key.isEmpty ? l10n.noLocation : key;
            }
            return _categoryLabel(key);
          }

          final displayCurrency = _viewCurrency ?? trip.homeCurrency;

          Money display(Money amount) => displayCurrency == amount.currencyCode
              ? amount
              : CurrencyConverter.convert(
                  amount: amount,
                  toCurrency: displayCurrency,
                  rates: data.rates,
                  homeCurrency: trip.homeCurrency,
                );

          final now = DateTime.now();
          // Both sides of every comparison below are normalized to UTC-
          // midnight civil dates (see civil_date.dart) — comparing `now`
          // directly against `trip.startDate`/`endDate` mixed local instants
          // against UTC-normalized ones and could flip a day early/late
          // depending on the device's current UTC offset.
          final startOfToday = civilDate(now);
          Widget budgetTimingWidget;
          if (startOfToday.isBefore(trip.startDate)) {
            final days = trip.startDate.difference(startOfToday).inDays;
            budgetTimingWidget = Chip(
              label: Text(l10n.daysUntilDeparture(days)),
            );
          } else if (startOfToday.isAfter(trip.endDate)) {
            budgetTimingWidget = Chip(label: Text(l10n.tripFinished));
          } else if (trip.totalBudget.minorUnits == 0) {
            // No budget was set — "remaining daily budget" would just be
            // the negative of what's been spent, not a meaningful number.
            budgetTimingWidget = const SizedBox.shrink();
          } else {
            final daily = BudgetCalculator.remainingDailyBudget(
              trip: trip,
              expenses: expenses,
              asOf: now,
            );
            budgetTimingWidget = daily == null
                ? const SizedBox.shrink()
                : Text(l10n.dailyBudgetRemaining(formatMoney(display(daily))));
          }
          // Independent of totalBudget — meaningful even when no budget was
          // set, unlike remainingDailyBudget above.
          final averageDailySpend = BudgetCalculator.averageDailySpendSoFar(
            trip: trip,
            expenses: expenses,
            asOf: now,
          );
          final fullTripAverage = BudgetCalculator.averageDailySpendForTrip(
            trip: trip, expenses: expenses,
          );
          final expenseDayGroups = _groupDailyAllocations(expenses);

          return ListView(
            // Extra bottom padding so the last expense row can scroll clear
            // of the floating action button instead of sitting under it.
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            children: [
              Row(
                children: [
                  _TripPhotoAvatar(tripId: trip.id),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          trip.name,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        Text(
                          '${formatDate(context, trip.startDate)} - ${formatDate(context, trip.endDate)} '
                          '(${l10n.tripLengthDays(trip.totalDays)})',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // The two numbers a bookkeeping app's user actually wants at a
              // glance — total spent and the daily run rate — get top billing
              // right under the trip name, ahead of the budget card below.
              Row(
                children: [
                  Expanded(
                    child: _bigStat(
                      context,
                      l10n.totalSpentLabel,
                      formatMoney(display(summary.actualTotal)),
                      AppColors.teal,
                    ),
                  ),
                  Expanded(
                      child: _bigStat(
                        context,
                        l10n.fullTripAverageLabel,
                        formatMoney(display(fullTripAverage)),
                        AppColors.coral,
                      ),
                    ),
                ],
              ),
              if (averageDailySpend != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text('${l10n.avgPerDayLabel}: ${formatMoney(display(averageDailySpend))}'),
                ),
              const SizedBox(height: 8),
              budgetTimingWidget,
              const SizedBox(height: 12),
              Builder(
                builder: (context) {
                  final hasBudget = trip.totalBudget.minorUnits != 0;
                  final currencyDropdown = DropdownButton<String>(
                    value: displayCurrency,
                    underline: const SizedBox.shrink(),
                    items:
                        {
                              trip.homeCurrency,
                              ...data.rates.map((r) => r.fromCurrency),
                            }
                            .map(
                              (c) => DropdownMenuItem(value: c, child: Text(c)),
                            )
                            .toList(),
                    onChanged: (value) {
                      if (value != null) _onViewCurrencyChanged(value, trip);
                    },
                  );
                  final legend = Wrap(
                    spacing: 16,
                    runSpacing: 4,
                    children: [
                      _legendItem(
                        context,
                        AppColors.teal,
                        l10n.actualLabel,
                        display(summary.actualTotal),
                      ),
                      _legendItem(
                        context,
                        AppColors.gold,
                        l10n.plannedLabel,
                        display(summary.plannedTotal),
                      ),
                      if (hasBudget)
                        _legendItem(
                          context,
                          AppColors.mutedText,
                          l10n.remainingLabel,
                          display(summary.remaining),
                        ),
                    ],
                  );
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (hasBudget) ...[
                            Text(
                              l10n.totalBudget,
                              style: TextStyle(
                                fontSize: 11,
                                color: AppColors.mutedText,
                              ),
                            ),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(
                                  child: Text(
                                    formatMoney(display(summary.totalBudget)),
                                    style:
                                        Theme.of(context).textTheme.titleLarge,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                currencyDropdown,
                              ],
                            ),
                            const SizedBox(height: 4),
                            legend,
                          ] else
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: legend),
                                const SizedBox(width: 8),
                                currencyDropdown,
                              ],
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 16),
              if (breakdown.isNotEmpty) ...[
                LayoutBuilder(
                  builder: (context, constraints) {
                    final heading = Text(
                      _breakdownDimension == BreakdownDimension.category
                          ? l10n.spendingByCategory
                          : l10n.spendingByLocation,
                      style: Theme.of(context).textTheme.titleMedium,
                    );
                    final dimensionSwitch = SegmentedButton<BreakdownDimension>(
                      key: const Key('breakdownDimensionSwitch'),
                      showSelectedIcon: false,
                      style: const ButtonStyle(
                        visualDensity: VisualDensity.compact,
                      ),
                      segments: [
                        ButtonSegment(
                          value: BreakdownDimension.category,
                          label: Text(l10n.groupByCategory),
                        ),
                        ButtonSegment(
                          value: BreakdownDimension.location,
                          label: Text(l10n.groupByLocation),
                        ),
                      ],
                      selected: {_breakdownDimension},
                      onSelectionChanged: (selection) =>
                          setState(() => _breakdownDimension = selection.first),
                    );

                    if (constraints.maxWidth < 520) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          heading,
                          const SizedBox(height: 8),
                          dimensionSwitch,
                        ],
                      );
                    }

                    return Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [heading, dimensionSwitch],
                    );
                  },
                ),
                const SizedBox(height: 8),
                // Slices carry only the percentage — category name and exact
                // amount live in the legend list beside the chart instead, so
                // small slices never have to cram both a label and a number
                // into a sliver of pie.
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 120,
                      height: 120,
                      child: PieChart(
                        PieChartData(
                          pieTouchData: PieTouchData(
                            touchCallback: (event, response) {
                              if (event is! FlTapUpEvent) return;
                              final index =
                                  response?.touchedSection?.touchedSectionIndex;
                              if (index == null ||
                                  index < 0 ||
                                  index >= breakdown.length) {
                                return;
                              }
                              final slice = breakdown[index];
                              _showBreakdownDetails(
                                dimension: _breakdownDimension,
                                sliceKey: slice.category,
                                expenses: expenses,
                                title: sliceLabel(slice.category),
                              );
                            },
                          ),
                          sections: [
                            for (var i = 0; i < breakdown.length; i++)
                              PieChartSectionData(
                                value: breakdown[i].total.major,
                                title:
                                    '${breakdown[i].percentage.toStringAsFixed(0)}%',
                                radius: 50,
                                titleStyle: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                                // Cycle by the breakdown's own position, not a
                                // lookup into the fixed 6-key list — a custom
                                // category isn't in kExpenseCategoryKeys at all,
                                // and indexOf's -1 for those would have colored
                                // every custom category identically instead of
                                // cycling through the palette.
                                color:
                                    AppColors.categoryChartColors[i %
                                        AppColors.categoryChartColors.length],
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (var i = 0; i < breakdown.length; i++)
                            InkWell(
                              key: Key(
                                'breakdownSlice-${_breakdownDimension.name}-${breakdown[i].category}',
                              ),
                              borderRadius: BorderRadius.circular(8),
                              onTap: () => _showBreakdownDetails(
                                dimension: _breakdownDimension,
                                sliceKey: breakdown[i].category,
                                expenses: expenses,
                                title: sliceLabel(breakdown[i].category),
                              ),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: 48,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 3),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 8,
                                        height: 8,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color:
                                              AppColors.categoryChartColors[i %
                                                  AppColors
                                                      .categoryChartColors
                                                      .length],
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          sliceLabel(breakdown[i].category),
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                      ),
                                      // breakdown[i].total is always in the trip's home
                                      // currency (CategoryBreakdownCalculator sums each
                                      // expense's amountInHomeCurrency) — run it through
                                      // display() so the legend follows the same
                                      // view-currency switcher as the summary card above,
                                      // instead of always showing the home currency
                                      // regardless of what's selected.
                                      Text(
                                        formatMoney(display(breakdown[i].total)),
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
              ] else
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Center(child: Text(l10n.noExpensesYet)),
                ),
              Text(
                l10n.expenses,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              for (final group in expenseDayGroups) ...[
                Padding(
                  key: Key('expenseDay-${group.date.microsecondsSinceEpoch}'),
                  padding: const EdgeInsets.only(top: 12, bottom: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(formatDate(context, group.date),
                            style: Theme.of(context).textTheme.titleSmall),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              l10n.dailyActualTotal(formatMoney(display(
                                  group.totalFor(ExpenseStatus.actual)))),
                              textAlign: TextAlign.right,
                            ),
                            if (group.allocations.any((item) =>
                                item.expense.status == ExpenseStatus.planned))
                              Text(
                                l10n.dailyPlannedTotal(formatMoney(display(
                                    group.totalFor(ExpenseStatus.planned)))),
                                textAlign: TextAlign.right,
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                for (final allocation in group.allocations)
                  Dismissible(
                    key: ValueKey(
                        '${allocation.expense.id}-${allocation.date.millisecondsSinceEpoch}',
                      ),
                    direction: DismissDirection.endToStart,
                    background: Container(
                      color: Theme.of(context).colorScheme.error,
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: const Icon(
                        Icons.delete_outline,
                        color: Colors.white,
                      ),
                    ),
                    confirmDismiss: (_) async {
                      final l10n = AppLocalizations.of(context)!;
                      final confirmed = await showDialog<bool>(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: Text(l10n.deleteExpense),
                          content: Text(l10n.deleteExpenseConfirm),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(context, false),
                              child: Text(l10n.cancel),
                            ),
                            TextButton(
                              key: const Key('confirmDeleteExpenseButton'),
                              onPressed: () => Navigator.pop(context, true),
                              child: Text(l10n.confirm),
                            ),
                          ],
                        ),
                      );
                      return confirmed == true;
                    },
                    onDismissed: (_) async {
                      await widget.repository.deleteExpense(
                          allocation.expense.id);
                      _refresh();
                    },
                    child: ListTile(
                      onTap: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => AddExpenseScreen(
                              trip: trip,
                              repository: widget.repository,
                              existingExpense: allocation.expense,
                            ),
                          ),
                        );
                        _refresh();
                      },
                      leading: _ExpenseLeadingAvatar(expense: allocation.expense, categories: _categorySettings),
                      title: Text(
                          allocation.expense.description.isEmpty
                            ? _categoryLabel(allocation.expense.category)
                            : allocation.expense.description,
                      ),
                      subtitle: Text(
                          [
                            _categoryLabel(allocation.expense.category),
                            if (allocation.expense.location.isNotEmpty)
                              allocation.expense.location,
                            if (allocation.expense.isCarRental)
                              '${_rentalDateTime(allocation.expense.date, allocation.expense.rentalPickupMinutes!)} – ${_rentalDateTime(allocation.expense.endDate, allocation.expense.rentalReturnMinutes!)}'
                            else if (allocation.expense.spreadAcrossDays)
                              '${formatDate(context, allocation.expense.date)} – ${formatDate(context, allocation.expense.endDate)}',
                            if (allocation.expense.isCarRental)
                              l10n.rentalDays(allocation.expense.coveredDays),
                            if (allocation.expense.spreadAcrossDays || allocation.expense.isCarRental)
                              l10n.expenseDailyAverage(
                                formatMoney(allocation.expense.amount.dividedBy(allocation.expense.coveredDays)),
                                allocation.expense.coveredDays,
                              ),
                          ].join(' · '),
                        ),
                      trailing: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(formatMoney(allocation.amount)),
                          if (allocation.expense.status == ExpenseStatus.planned)
                            TextButton(
                              onPressed: () => _markAsSpent(allocation.expense),
                              style: TextButton.styleFrom(
                                padding: EdgeInsets.zero,
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: Text(
                                l10n.markAsSpent,
                                style: const TextStyle(fontSize: 11),
                              ),
                            )
                          else
                            Text(
                              l10n.actualLabel,
                              style: const TextStyle(fontSize: 11),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ],
          );
        },
      ),
      floatingActionButton: FutureBuilder<_TripDetailData>(
        future: _future,
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const SizedBox.shrink();
          return FloatingActionButton(
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => AddExpenseScreen(
                    trip: snapshot.data!.trip,
                    repository: widget.repository,
                  ),
                ),
              );
              _refresh();
            },
            child: const Icon(Icons.add),
          );
        },
      ),
    );
  }

  Widget _bigStat(
    BuildContext context,
    String label,
    String value,
    Color color,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: AppColors.mutedText),
        ),
        Text(
          value,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            color: color,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  Widget _legendItem(
    BuildContext context,
    Color color,
    String label,
    Money amount,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 4),
            Text(label, style: const TextStyle(fontSize: 11)),
          ],
        ),
        Text(
          formatMoney(amount),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ],
    );
  }
}
