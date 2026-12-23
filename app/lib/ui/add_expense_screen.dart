import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';
import 'package:travelspendplus/l10n/app_localizations.dart';

import '../domain/civil_date.dart';
import '../domain/exchange_rate.dart';
import '../domain/expense.dart';
import '../domain/expense_category.dart';
import '../domain/money.dart';
import '../domain/trip.dart';
import '../persistence/trip_repository.dart';
import '../services/expense_photo_store.dart';
import '../services/live_rate_service.dart';
import 'currency_field.dart';
import 'category_settings_screen.dart';
import 'file_io.dart' as file_io;
import 'formatting.dart';
import 'market_rate_helper.dart';

class AddExpenseScreen extends StatefulWidget {
  final Trip trip;
  final TripRepository repository;
  final Expense? existingExpense;
  final LiveRateService? liveRateService;
  final Future<XFile?> Function() pickImage;
  const AddExpenseScreen({
    super.key,
    required this.trip,
    required this.repository,
    this.existingExpense,
    this.liveRateService,
    this.pickImage = file_io.pickGalleryPhoto,
  });

  @override
  State<AddExpenseScreen> createState() => _AddExpenseScreenState();
}

// Never selectable via the DropdownButtonFormField's own item list under
// this value — a real category name can't collide with it (guarded in
// _promptAddCategory, which also rejects it as a typed name).
const _kAddCategorySentinel = '__add_custom_category__';

// A dedicated StatefulWidget so its TextEditingController is owned by the
// dialog's own Element and disposed in its own dispose() — when the
// controller was instead created/disposed by the caller around `await
// showDialog(...)`, disposal ran the instant Navigator.pop resolved the
// future, which is before the dialog's closing (reverse) transition
// finishes actually tearing down the TextField still holding it, throwing
// "A TextEditingController was used after being disposed."
class _AddCategoryDialog extends StatefulWidget {
  final bool Function(String trimmedName) isDuplicate;
  const _AddCategoryDialog({required this.isDuplicate});

  @override
  State<_AddCategoryDialog> createState() => _AddCategoryDialogState();
}

class _AddCategoryDialogState extends State<_AddCategoryDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _confirm() {
    final l10n = AppLocalizations.of(context)!;
    final trimmed = _controller.text.trim();
    if (trimmed.isEmpty) {
      setState(() => _error = l10n.errorEnterCategoryName);
      return;
    }
    if (widget.isDuplicate(trimmed)) {
      setState(() => _error = l10n.errorDuplicateCategory);
      return;
    }
    Navigator.pop(context, trimmed);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l10n.addCategory),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const Key('newCategoryNameField'),
            controller: _controller,
            decoration: InputDecoration(labelText: l10n.categoryName),
            autofocus: true,
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
        TextButton(
          key: const Key('confirmAddCategoryButton'),
          onPressed: _confirm,
          child: Text(l10n.confirm),
        ),
      ],
    );
  }
}

class _AddExpenseScreenState extends State<AddExpenseScreen> {
  final _formKey = GlobalKey<FormState>();
  String? _category;
  late final TextEditingController _amountController;
  late String _currency;
  late final TextEditingController _descriptionController;
  final _exchangeRateController = TextEditingController();
  late final TextEditingController _locationController;
  late DateTime _date;
  late DateTime _endDate;
  late bool _isCarRental;
  late int _rentalPickupMinutes;
  late int _rentalReturnMinutes;
  late bool _excludeFromBreakdown;
  late ExpenseStatus _status;
  List<ExchangeRate> _existingRates = [];
  List<String> _customCategories = [];
  List<String> _availableCategoryKeys = List.of(kExpenseCategoryKeys);
  List<CategorySetting> _categorySettings = [];
  bool _categoriesLoaded = false;
  String? _categoryError;
  late final LiveRateService _liveRateService;
  String? _pickedPhotoPath;
  bool _removeExistingPhoto = false;
  File? _existingPhotoFile;
  // Fixed for the lifetime of the form, so a retried save reuses the same id
  // (and photo path) instead of creating a second expense.
  late final String _expenseId = widget.existingExpense?.id ?? const Uuid().v4();
  bool _saving = false;
  bool _saved = false;
  // Set when the user asks to replace the rate locked in at recording time.
  bool _useTripRate = false;

  bool get _isEditing => widget.existingExpense != null;

  @override
  void initState() {
    super.initState();
    _liveRateService = widget.liveRateService ?? LiveRateService();
    final existing = widget.existingExpense;
    _category = existing?.category;
    _amountController =
        TextEditingController(text: existing != null ? existing.amount.major.toString() : '');
    _currency = existing?.amount.currencyCode ?? widget.trip.homeCurrency;
    _descriptionController = TextEditingController(text: existing?.description ?? '');
    _locationController = TextEditingController(text: existing?.location ?? '');
    _date = civilDate(existing?.date ?? DateTime.now());
    // Defaults to the same single day as _date — most expenses don't span
    // more than one, and the picker only needs to be touched for the ones
    // that do (e.g. a multi-night hotel stay).
    _endDate = civilDate(existing?.endDate ?? _date);
    _isCarRental = existing?.isCarRental ?? false;
    _rentalPickupMinutes = existing?.rentalPickupMinutes ?? 11 * 60;
    _rentalReturnMinutes = existing?.rentalReturnMinutes ?? 11 * 60;
    _excludeFromBreakdown = existing?.excludeFromBreakdown ?? false;
    _status = existing?.status ?? ExpenseStatus.actual;
    _loadRates();
    _loadCategories();
    if (existing != null) _loadExistingPhoto(existing.id);
  }

  Future<void> _loadExistingPhoto(String expenseId) async {
    final has = await ExpensePhotoStore.hasPhoto(expenseId);
    if (!has) return;
    final file = await ExpensePhotoStore.photoFile(expenseId);
    if (mounted) setState(() => _existingPhotoFile = file);
  }

  Future<void> _pickPhoto() async {
    final picked = await widget.pickImage();
    if (picked == null) return;
    setState(() {
      _pickedPhotoPath = picked.path;
      _removeExistingPhoto = false;
    });
  }

  void _clearPhoto() {
    setState(() {
      _pickedPhotoPath = null;
      _removeExistingPhoto = true;
    });
  }

  bool get _showsPhoto =>
      _pickedPhotoPath != null || (_existingPhotoFile != null && !_removeExistingPhoto);

  Widget _buildPhotoPicker() {
    final showsPhoto = _showsPhoto;
    ImageProvider? imageProvider;
    if (_pickedPhotoPath != null) {
      imageProvider = FileImage(File(_pickedPhotoPath!));
    } else if (_existingPhotoFile != null && !_removeExistingPhoto) {
      imageProvider = FileImage(_existingPhotoFile!);
    }
    return Stack(
      clipBehavior: Clip.none,
      children: [
        GestureDetector(
          key: const Key('expensePhotoPicker'),
          onTap: _pickPhoto,
          child: CircleAvatar(
            radius: 44,
            backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
            foregroundImage: imageProvider,
            child: showsPhoto
                ? null
                : Icon(Icons.add_a_photo_outlined,
                    color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
        ),
        if (showsPhoto)
          Positioned(
            right: -4,
            top: -4,
            child: GestureDetector(
              key: const Key('removeExpensePhotoButton'),
              onTap: _clearPhoto,
              child: CircleAvatar(
                radius: 12,
                backgroundColor: Theme.of(context).colorScheme.error,
                child: const Icon(Icons.close, size: 16, color: Colors.white),
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _loadRates() async {
    final rates = await widget.repository.getExchangeRates(widget.trip.id);
    if (mounted) setState(() => _existingRates = rates);
  }

  Future<void> _loadCategories() async {
    final categories = await widget.repository.getCustomCategories(widget.trip.id);
    final settings = await widget.repository.getCategorySettings(widget.trip.id);
    final available = await widget.repository.getAvailableCategoryKeys(widget.trip.id);
    if (!mounted) return;
    setState(() {
      _customCategories = categories;
      _categorySettings = settings;
      _categoriesLoaded = true;
      _availableCategoryKeys = available;
      if (!_isEditing && _category != null && !available.contains(_category)) _category = null;
    });
  }

  // Prompts for a new category name, persists it, and selects it. Declining
  // (dialog cancelled) leaves _category untouched — this dropdown is a
  // plain, fully-reactive DropdownButton (see build()), not a
  // DropdownButtonFormField, so there's no leftover "selected" state to
  // reset: the sentinel item was never treated as a real selection.
  Future<void> _promptAddCategory() async {
    final name = await showDialog<String>(
      context: context,
      builder: (context) => _AddCategoryDialog(
        isDuplicate: (trimmed) =>
            trimmed == _kAddCategorySentinel ||
            kExpenseCategoryKeys.contains(trimmed.toLowerCase()) ||
            [...kExpenseCategoryKeys, ..._customCategories].any((c) =>
                categoryLabel(context, c, settings: _categorySettings).toLowerCase() == trimmed.toLowerCase()),
      ),
    );
    if (name == null) return;
    await widget.repository.addCustomCategory(widget.trip.id, name);
    setState(() {
      _customCategories = [..._customCategories, name];
      _availableCategoryKeys = [..._availableCategoryKeys, name];
      _category = name;
      _categoryError = null;
    });
  }

  @override
  void dispose() {
    _amountController.dispose();
    _descriptionController.dispose();
    _locationController.dispose();
    _exchangeRateController.dispose();
    super.dispose();
  }

  bool get _needsNewExchangeRate {
    if (_currency == widget.trip.homeCurrency) return false;
    return !_existingRates.any((r) => r.fromCurrency == _currency);
  }

  ExchangeRate? get _tripRate =>
      _existingRates.where((r) => r.fromCurrency == _currency).firstOrNull;

  /// The trip's stored rate for the selected currency, or the one being typed
  /// in when the trip has none yet. Null while that field isn't valid.
  ExchangeRate? get _rateForNewAmounts {
    final stored = _tripRate;
    if (stored != null) return stored;
    // The field prompts "1 home = ? foreign" (see exchangeRatePrompt in
    // build) — ExchangeRate.rate's own stored meaning is unchanged
    // ("1 fromCurrency(foreign) = rate toCurrency(home)"), so what the user
    // typed has to be inverted before it's stored.
    final typed = parseDecimalInput(context, _exchangeRateController.text);
    if (typed == null || typed <= 0) return null;
    return ExchangeRate(
      fromCurrency: _currency,
      toCurrency: widget.trip.homeCurrency,
      rate: 1 / typed,
    );
  }

  /// Editing without changing the currency preserves the exchange rate that
  /// was locked in when this expense was first recorded, only rescaling for a
  /// changed amount — never silently re-deriving it from the trip's *current*
  /// rate table (the same rule TripDetailScreen._markAsSpent follows). The
  /// user can opt out via [_useTripRate], which is the only way to repair an
  /// expense recorded with a wrong rate. A zero on either side carries no
  /// usable rate, so that falls back to the trip's rate too.
  bool get _keepsLockedRate {
    final existing = widget.existingExpense;
    return existing != null &&
        !_useTripRate &&
        _currency == existing.amount.currencyCode &&
        existing.amount.minorUnits != 0 &&
        existing.amountInHomeCurrency.minorUnits != 0;
  }

  /// What [amount] will be recorded as in the home currency, or null while no
  /// valid rate is available.
  Money? _toHomeCurrency(Money amount) {
    final homeCurrency = widget.trip.homeCurrency;
    if (amount.currencyCode == homeCurrency) return amount;
    if (_keepsLockedRate) {
      final existing = widget.existingExpense!;
      final ratio = amount.minorUnits / existing.amount.minorUnits;
      return Money(
        minorUnits: (existing.amountInHomeCurrency.minorUnits * ratio).round(),
        currencyCode: homeCurrency,
      );
    }
    return _rateForNewAmounts?.convert(amount);
  }

  // Quoted from whichever side makes the number 1 or more, so a weak home
  // currency doesn't show a rate rounded down to "0".
  String _describeRate(double homePerForeign) {
    final home = widget.trip.homeCurrency;
    return homePerForeign <= 1
        ? '1 $home = ${formatRateForEntry(1 / homePerForeign)} $_currency'
        : '1 $_currency = ${formatRateForEntry(homePerForeign)} $home';
  }

  /// Shows which rate applies and the resulting home-currency amount before
  /// saving, so a wrong rate is visible instead of silently distorting totals.
  Widget _buildConversionPreview(BuildContext context) {
    if (_currency == widget.trip.homeCurrency) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    final tripRate = _tripRate;
    final existing = widget.existingExpense;
    // Compared as recorded amounts, not as rates: the locked rate is only
    // known through amounts already rounded to cents.
    final lockedRateDiffers = _keepsLockedRate &&
        tripRate != null &&
        tripRate.convert(existing!.amount) != existing.amountInHomeCurrency;
    final rate = lockedRateDiffers
        ? existing.amountInHomeCurrency.minorUnits / existing.amount.minorUnits
        : _rateForNewAmounts?.rate;
    final typedAmount = parseAmountInput(context, _amountController.text);
    final converted =
        typedAmount == null ? null : _toHomeCurrency(Money.fromMajor(typedAmount, _currency));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (rate != null && converted != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              '≈ ${formatMoney(converted)} (${_describeRate(rate)})',
              key: const Key('conversionPreview'),
            ),
          ),
        if (lockedRateDiffers)
          TextButton(
            key: const Key('useTripRateButton'),
            onPressed: () => setState(() => _useTripRate = true),
            child: Text(l10n.recalculateAtTripRate(_describeRate(tripRate.rate))),
          ),
      ],
    );
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    setState(() {
      _date = civilDate(picked);
      // Keep endDate a valid single-day span by default when the start
      // date moves past it — Expense rejects endDate before date, and a
      // user picking a new start date isn't necessarily also thinking
      // about the end date they set earlier.
      if (_endDate.isBefore(_date)) _endDate = _date;
    });
  }

  Future<void> _pickEndDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _endDate,
      firstDate: _date,
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _endDate = civilDate(picked));
  }

  int get _rentalDurationMinutes =>
      civilDate(_endDate).difference(civilDate(_date)).inMinutes +
      _rentalReturnMinutes - _rentalPickupMinutes;

  int get _rentalDays => (_rentalDurationMinutes + 1439) ~/ 1440;

  Future<void> _pickRentalTime({required bool pickup}) async {
    final minutes = pickup ? _rentalPickupMinutes : _rentalReturnMinutes;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
    );
    if (picked == null) return;
    setState(() {
      final value = picked.hour * 60 + picked.minute;
      if (pickup) {
        _rentalPickupMinutes = value;
      } else {
        _rentalReturnMinutes = value;
      }
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    final l10n = AppLocalizations.of(context)!;
    if (_isCarRental && _rentalDurationMinutes <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.errorRentalReturnTime)),
      );
      return;
    }
    final formValid = _formKey.currentState!.validate();
    final categoryValid = _categoriesLoaded && _category != null &&
        (_isEditing || _availableCategoryKeys.contains(_category));
    setState(() => _categoryError = categoryValid ? null : l10n.errorSelectCategory);
    if (!formValid || !categoryValid) return;

    final currency = _currency;
    // Checked again here because the form is a lazy list: once it's long enough
    // (rental + foreign currency on a small screen), fields scrolled far out of
    // view are unmounted and Form.validate() no longer sees them.
    final amount =
        Money.fromMajor(parseAmountInput(context, _amountController.text) ?? 0, currency);
    final amountInHomeCurrency = _toHomeCurrency(amount);
    if (amount.minorUnits <= 0 || amountInHomeCurrency == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content:
            Text(amount.minorUnits <= 0 ? l10n.errorPositiveAmount : l10n.errorPositiveRate),
      ));
      return;
    }
    final existing = widget.existingExpense;
    final newRate = _needsNewExchangeRate ? _rateForNewAmounts : null;

    setState(() => _saving = true);
    try {
      // Before the expense itself: if the photo can't be stored, nothing has
      // been recorded yet, so trying again can't create a second expense.
      if (_pickedPhotoPath != null && !await _savePickedPhoto()) return;
      if (newRate != null) await widget.repository.setExchangeRate(widget.trip.id, newRate);
      await _saveExpense(existing, amount, amountInHomeCurrency);
      if (_pickedPhotoPath == null && _removeExistingPhoto) {
        await ExpensePhotoStore.delete(_expenseId);
        imageCache.evict(FileImage(await ExpensePhotoStore.photoFile(_expenseId)));
      }
      _saved = true;
      if (mounted) Navigator.pop(context, true);
    } finally {
      // Stays locked after a successful save, while the page animates away.
      if (mounted && !_saved) setState(() => _saving = false);
    }
  }

  Future<bool> _savePickedPhoto() async {
    final l10n = AppLocalizations.of(context)!;
    try {
      await ExpensePhotoStore.saveFromPath(_expenseId, _pickedPhotoPath!);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l10n.errorPhotoSaveFailed)));
      }
      return false;
    }
    // ExpensePhotoStore always writes to the same <expenseId>.jpg path, so
    // Flutter's global ImageCache (keyed by file path, not content) would
    // otherwise keep serving the previous photo's decoded bytes for this
    // expense's thumbnail/preview after a replace — confirmed on-device:
    // without this, swapping to a different photo silently kept showing
    // the old one.
    imageCache.evict(FileImage(await ExpensePhotoStore.photoFile(_expenseId)));
    return true;
  }

  Future<void> _saveExpense(
    Expense? existing,
    Money amount,
    Money amountInHomeCurrency,
  ) async {
    final participant = widget.trip.participants.first;
    final expense = Expense(
      id: _expenseId,
      tripId: widget.trip.id,
      category: _category!,
      amount: amount,
      amountInHomeCurrency: amountInHomeCurrency,
      description: _descriptionController.text.trim(),
      date: _date,
      endDate: _endDate,
      rentalPickupMinutes: _isCarRental ? _rentalPickupMinutes : null,
      rentalReturnMinutes: _isCarRental ? _rentalReturnMinutes : null,
      location: _locationController.text.trim(),
      excludeFromBreakdown: _excludeFromBreakdown,
      status: _status,
      includeInSplit: true,
      paidBy: existing?.paidBy ?? participant,
      paidFor: existing?.paidFor ?? [participant],
      createdAt: existing?.createdAt,
    );
    if (_isEditing) {
      await widget.repository.updateExpense(expense);
    } else {
      await widget.repository.addExpense(expense);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(_isEditing ? l10n.editExpense : l10n.addExpense)),
      body: SafeArea(
        top: false,
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Center(child: _buildPhotoPicker()),
              const SizedBox(height: 16),
              // A plain (fully-reactive) DropdownButton, not
              // DropdownButtonFormField — the latter's FormFieldState only
              // reads `initialValue` once and never re-syncs to an externally
              // changed value, which broke the moment _category was updated
              // programmatically (after adding a new category, the field kept
              // showing the "+ Add category" placeholder as if still
              // selected). Validation is done by hand in _save() instead of
              // via a Form validator, matching the same manual-error-text
              // pattern ExchangeRateSettingsScreen already uses.
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  icon: const Icon(Icons.category_outlined),
                  label: Text(l10n.manageCategories),
                  onPressed: () async {
                    await Navigator.push(context, MaterialPageRoute(
                      builder: (_) => CategorySettingsScreen(trip: widget.trip, repository: widget.repository),
                    ));
                    await _loadCategories();
                  },
                ),
              ),
              InputDecorator(
                decoration: InputDecoration(labelText: l10n.category, errorText: _categoryError),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    key: const Key('expenseCategoryField'),
                    value: _category,
                    isExpanded: true,
                    items: [
                      for (final key in _availableCategoryKeys)
                        DropdownMenuItem(
                          value: key,
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(categoryIcon(key, settings: _categorySettings), size: 18),
                            const SizedBox(width: 8),
                            Flexible(child: Text(
                              categoryLabel(context, key, settings: _categorySettings),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            )),
                          ]),
                        ),
                      // Defensive: an existing expense's category might not be
                      // in either list above yet (e.g. edit mode, first build,
                      // before _loadCategories's Future resolves) — without
                      // this, `value: _category` pointing at an item that
                      // isn't in `items` throws.
                      if (_category != null &&
                          !_availableCategoryKeys.contains(_category))
                        DropdownMenuItem(value: _category, child: Text(categoryLabel(context, _category!, settings: _categorySettings))),
                      DropdownMenuItem(value: _kAddCategorySentinel, child: Text(l10n.addCategory)),
                    ],
                    onChanged: !_categoriesLoaded ? null : (value) {
                      if (value == _kAddCategorySentinel) {
                        _promptAddCategory();
                        return;
                      }
                      setState(() {
                        _category = value;
                        _categoryError = null;
                      });
                    },
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('expenseAmountField'),
                controller: _amountController,
                decoration: InputDecoration(labelText: l10n.amount),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                validator: (value) {
                  final parsed = parseAmountInput(context, value ?? '');
                  // Validate against the rounded minor-units value Money.fromMajor
                  // will actually store, not the raw double — otherwise a value
                  // like 0.001 passes here (0.001 > 0) but rounds to 0 cents.
                  return (parsed != null && (parsed * 100).round() > 0)
                      ? null
                      : l10n.errorPositiveAmount;
                },
              ),
              const SizedBox(height: 12),
              CurrencyDropdownField(
                fieldKey: const Key('expenseCurrencyField'),
                value: _currency,
                label: l10n.currency,
                onChanged: (value) {
                  if (value == _currency) return;
                  setState(() {
                    _currency = value;
                    _useTripRate = false;
                    // A rate typed for the previous currency is wrong for this one.
                    _exchangeRateController.clear();
                  });
                },
              ),
              if (_needsNewExchangeRate) ...[
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('expenseExchangeRateField'),
                  controller: _exchangeRateController,
                  decoration: InputDecoration(
                    // "1 home = ? foreign" — the direction a traveler actually
                    // thinks in when exchanging cash, not "1 foreign = ? home".
                    labelText: l10n.exchangeRatePrompt(widget.trip.homeCurrency, _currency),
                  ),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  validator: (value) {
                    final parsed = parseDecimalInput(context, value ?? '');
                    return (parsed != null && parsed > 0) ? null : l10n.errorPositiveRate;
                  },
                ),
                MarketRateHelper(
                  // Rekeyed per currency pair so a stale fetched rate from a
                  // previously-selected currency can't linger after the user
                  // changes it.
                  key: ValueKey('market-rate-${widget.trip.homeCurrency}-$_currency'),
                  fromCurrency: widget.trip.homeCurrency,
                  toCurrency: _currency,
                  targetController: _exchangeRateController,
                  liveRateService: _liveRateService,
                ),
              ],
              ListenableBuilder(
                listenable: Listenable.merge([_amountController, _exchangeRateController]),
                builder: (context, _) => _buildConversionPreview(context),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('expenseDescriptionField'),
                controller: _descriptionController,
                decoration: InputDecoration(labelText: l10n.description),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('expenseLocationField'),
                controller: _locationController,
                decoration:
                    InputDecoration(labelText: l10n.location, hintText: l10n.locationHint),
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                key: const Key('carRentalSwitch'),
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.carRental24Hours),
                subtitle: Text(l10n.carRental24HoursHint),
                value: _isCarRental,
                onChanged: (value) => setState(() => _isCarRental = value),
              ),
              ListTile(
                key: const Key('expenseDateField'),
                title: Text(_isCarRental ? l10n.pickupDate : l10n.startDate),
                subtitle: Text(formatDate(context, _date)),
                onTap: _pickDate,
              ),
              ListTile(
                key: const Key('expenseEndDateField'),
                title: Text(_isCarRental ? l10n.returnDate : l10n.endDate),
                subtitle: Text(formatDate(context, _endDate)),
                onTap: _pickEndDate,
              ),
              if (_isCarRental) ...[
                ListTile(
                  key: const Key('rentalPickupTimeField'),
                  title: Text(l10n.pickupTime),
                  subtitle: Text(TimeOfDay(hour: _rentalPickupMinutes ~/ 60,
                      minute: _rentalPickupMinutes % 60).format(context)),
                  onTap: () => _pickRentalTime(pickup: true),
                ),
                ListTile(
                  key: const Key('rentalReturnTimeField'),
                  title: Text(l10n.returnTime),
                  subtitle: Text(TimeOfDay(hour: _rentalReturnMinutes ~/ 60,
                      minute: _rentalReturnMinutes % 60).format(context)),
                  onTap: () => _pickRentalTime(pickup: false),
                ),
                Text(_rentalDurationMinutes > 0
                    ? l10n.rentalDays(_rentalDays) : l10n.errorRentalReturnTime),
              ],
              const SizedBox(height: 12),
              SegmentedButton<ExpenseStatus>(
                segments: [
                  ButtonSegment(value: ExpenseStatus.planned, label: Text(l10n.statusPlanned)),
                  ButtonSegment(value: ExpenseStatus.actual, label: Text(l10n.statusActual)),
                ],
                selected: {_status},
                onSelectionChanged: (selection) => setState(() => _status = selection.first),
              ),
              CheckboxListTile(
                key: const Key('excludeFromBreakdownCheckbox'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(l10n.excludeFromChart),
                value: _excludeFromBreakdown,
                onChanged: (value) => setState(() => _excludeFromBreakdown = value ?? false),
              ),
              const SizedBox(height: 8),
              ElevatedButton(
                key: const Key('saveExpenseButton'),
                onPressed: _saving ? null : _save,
                child: Text(_isEditing ? l10n.saveChanges : l10n.saveExpense),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
