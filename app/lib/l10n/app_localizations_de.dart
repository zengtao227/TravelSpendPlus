// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for German (`de`).
class AppLocalizationsDe extends AppLocalizations {
  AppLocalizationsDe([String locale = 'de']) : super(locale);

  @override
  String get appTitle => 'TravelSpendPlus';

  @override
  String get categoryFood => 'Essen';

  @override
  String get categoryDrinks => 'Getränke';

  @override
  String get categoryTransport => 'Transport';

  @override
  String get categoryFlight => 'Flug';

  @override
  String get categoryLodging => 'Unterkunft';

  @override
  String get categoryShopping => 'Einkaufen';

  @override
  String get categoryEntertainment => 'Unterhaltung';

  @override
  String get categorySightseeing => 'Besichtigungen';

  @override
  String get categoryOther => 'Sonstiges';

  @override
  String get newTrip => 'Neue Reise';

  @override
  String get editTrip => 'Reise bearbeiten';

  @override
  String get tripName => 'Reisename';

  @override
  String get startDate => 'Startdatum';

  @override
  String get endDate => 'Enddatum';

  @override
  String get totalBudget => 'Gesamtbudget';

  @override
  String get trackBudget => 'Budget verfolgen';

  @override
  String get homeCurrency => 'Heimatwährung';

  @override
  String get createTrip => 'Reise erstellen';

  @override
  String get saveChanges => 'Änderungen speichern';

  @override
  String get errorEnterTripName => 'Reisenamen eingeben';

  @override
  String get errorPositiveAmount => 'Positiven Betrag eingeben';

  @override
  String get errorEndDateBeforeStart =>
      'Enddatum darf nicht vor dem Startdatum liegen';

  @override
  String get addExpense => 'Ausgabe hinzufügen';

  @override
  String get editExpense => 'Ausgabe bearbeiten';

  @override
  String get category => 'Kategorie';

  @override
  String get amount => 'Betrag';

  @override
  String get currency => 'Währung';

  @override
  String get description => 'Beschreibung';

  @override
  String get date => 'Datum';

  @override
  String get statusPlanned => 'Geplant';

  @override
  String get statusActual => 'Tatsächlich';

  @override
  String get saveExpense => 'Ausgabe speichern';

  @override
  String get errorSelectCategory => 'Kategorie auswählen';

  @override
  String get addCategory => 'Kategorie hinzufügen';

  @override
  String get categoryName => 'Kategoriename';

  @override
  String get errorEnterCategoryName => 'Kategorienamen eingeben';

  @override
  String get errorDuplicateCategory => 'Diese Kategorie gibt es schon';

  @override
  String get errorPositiveRate => 'Positiven Wechselkurs eingeben';

  @override
  String exchangeRatePrompt(String currency, String homeCurrency) {
    return '1 $currency = ? $homeCurrency';
  }

  @override
  String get checkMarketRate => 'Marktkurs abrufen';

  @override
  String marketRateFound(String from, String rate, String to) {
    return 'Marktkurs: 1 $from = $rate $to';
  }

  @override
  String get useThisRate => 'Übernehmen';

  @override
  String get marketRateUnavailable =>
      'Kurs konnte nicht abgerufen werden – bitte manuell eingeben';

  @override
  String get exchangeRates => 'Wechselkurse';

  @override
  String get addRate => 'Kurs hinzufügen';

  @override
  String get newCurrency => 'Währung (3-stelliger Code)';

  @override
  String get saveRate => 'Kurs speichern';

  @override
  String get changeHomeCurrency => 'Heimatwährung ändern';

  @override
  String get newHomeCurrency => 'Neue Heimatwährung';

  @override
  String oldToNewRateLabel(String oldCurrency, String newCurrency) {
    return '1 $oldCurrency = ? $newCurrency';
  }

  @override
  String get confirmChangeCurrency => 'Änderung bestätigen';

  @override
  String get changeCurrencyWarning =>
      'Das Gesamtbudget und alle Ausgaben werden mit dem angegebenen Kurs neu berechnet.';

  @override
  String get errorSameCurrency =>
      'Das ist bereits die Heimatwährung der Reise — bitte eine andere wählen';

  @override
  String daysUntilDeparture(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days Tage bis zur Abreise',
      one: '1 Tag bis zur Abreise',
    );
    return '$_temp0';
  }

  @override
  String tripLengthDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days Tage',
      one: '1 Tag',
    );
    return '$_temp0';
  }

  @override
  String get tripFinished => 'Reise beendet';

  @override
  String dailyBudgetRemaining(String amount) {
    return 'Verbleibendes Tagesbudget: $amount/Tag';
  }

  @override
  String get totalSpentLabel => 'Bisher ausgegeben';

  @override
  String get avgPerDayLabel => 'Ø bis heute';

  @override
  String get plannedLabel => 'Geplant';

  @override
  String get actualLabel => 'Tatsächlich';

  @override
  String get remainingLabel => 'Verbleibend';

  @override
  String get viewInCurrency => 'Anzeigen in';

  @override
  String setAsHomeCurrencyPrompt(String currency) {
    return '$currency als Heimatwährung dieser Reise festlegen?';
  }

  @override
  String get viewOnly => 'Nur anzeigen';

  @override
  String get spendingByCategory => 'Ausgaben nach Kategorie';

  @override
  String get noExpensesYet => 'Noch keine Ausgaben';

  @override
  String get expenses => 'Ausgaben';

  @override
  String get markAsSpent => 'Als ausgegeben markieren';

  @override
  String get markAsSpentPrompt =>
      'Betrag anpassen, falls er vom Schätzwert abweicht, sonst unverändert lassen.';

  @override
  String get confirm => 'Bestätigen';

  @override
  String get cancel => 'Abbrechen';

  @override
  String get language => 'Sprache';

  @override
  String get systemLanguage => 'Systemsprache';

  @override
  String get myTrips => 'Meine Reisen';

  @override
  String get noTripsYet =>
      'Noch keine Reisen — tippe auf +, um deine erste zu planen';

  @override
  String get plannedTotal => 'Geplant';

  @override
  String get spentTotal => 'Ausgegeben';

  @override
  String get backupAll => 'Vollständiges Backup';

  @override
  String get restoreFromBackup => 'Aus Backup wiederherstellen';

  @override
  String importSuccess(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Reisen wiederhergestellt',
      one: '1 Reise wiederhergestellt',
    );
    return '$_temp0';
  }

  @override
  String get errorImportParseFailed =>
      'Diese Datei konnte nicht als TravelSpendPlus-Backup gelesen werden';

  @override
  String get errorImportUnsupportedVersion =>
      'Dieses Backup wurde mit einer neueren App-Version erstellt — bitte zuerst aktualisieren';

  @override
  String get errorExportFailed =>
      'Export fehlgeschlagen — bitte erneut versuchen';

  @override
  String get exportTripCsv => 'Als CSV exportieren';

  @override
  String get deleteTrip => 'Reise löschen';

  @override
  String deleteTripConfirm(String name) {
    return '„$name“ und alles darin löschen? Das kann nicht rückgängig gemacht werden.';
  }

  @override
  String get deleteExpense => 'Ausgabe löschen';

  @override
  String get deleteExpenseConfirm =>
      'Diese Ausgabe löschen? Das kann nicht rückgängig gemacht werden.';

  @override
  String get csvHeaderDate => 'Datum';

  @override
  String get csvHeaderEndDate => 'Enddatum';

  @override
  String get csvHeaderCategory => 'Kategorie';

  @override
  String get csvHeaderStatus => 'Status';

  @override
  String get csvHeaderDescription => 'Beschreibung';

  @override
  String get csvHeaderLocation => 'Ort';

  @override
  String get csvHeaderAmount => 'Betrag';

  @override
  String get csvHeaderCurrency => 'Währung';

  @override
  String get csvHeaderAmountInHomeCurrency => 'Betrag (Heimatwährung)';

  @override
  String get location => 'Ort';

  @override
  String get locationHint => 'z. B. eine Stadt';

  @override
  String get spendingByLocation => 'Ausgaben nach Ort';

  @override
  String get groupByCategory => 'Kategorie';

  @override
  String get groupByLocation => 'Ort';

  @override
  String get noLocation => 'Kein Ort';

  @override
  String get excludeFromChart => 'Vom Diagramm ausschließen';

  @override
  String get fullTripAverageLabel => 'Ø gesamte Reise';

  @override
  String expenseDailyAverage(String amount, int days) {
    return 'Ø $amount/Tag für $days Tage';
  }

  @override
  String dailyActualTotal(String amount) {
    return 'Tatsächliche Summe: $amount';
  }

  @override
  String dailyPlannedTotal(String amount) {
    return 'Geplante Summe: $amount';
  }

  @override
  String get manageCategories => 'Kategorien verwalten';

  @override
  String get chooseCategoryIcon => 'Symbol auswählen';

  @override
  String get hiddenCategory => 'Ausgeblendet';

  @override
  String get restoreCategory => 'Wiederherstellen';

  @override
  String hideCategoryConfirm(String name) {
    return '$name für neue Ausgaben ausblenden? Bestehende Ausgaben behalten Kategorie und Betrag.';
  }

  @override
  String get errorSaveCategory =>
      'Kategorie konnte nicht gespeichert werden. Bitte erneut versuchen.';

  @override
  String get deleteCategory => 'Kategorie löschen';

  @override
  String deleteCategoryConfirm(String name) {
    return '„$name“ löschen? Dies kann nicht rückgängig gemacht werden.';
  }

  @override
  String moveCategoryExpenses(int count) {
    return 'Diese Kategorie enthält $count Ausgaben. Verschiebe sie vor dem Löschen in eine andere Kategorie. Beträge und Daten bleiben erhalten.';
  }

  @override
  String get replacementCategory => 'Ausgaben verschieben nach';

  @override
  String get errorDeleteCategory =>
      'Kategorie konnte nicht gelöscht werden. Es wurden keine Änderungen gespeichert.';

  @override
  String get carRental24Hours => 'Mietwagen (24-Stunden-Tage)';

  @override
  String get carRental24HoursHint =>
      'Jeder begonnene 24-Stunden-Zeitraum zählt als ein Miettag. Die Kosten werden ab dem Abholtag verteilt.';

  @override
  String get pickupDate => 'Abholdatum';

  @override
  String get returnDate => 'Rückgabedatum';

  @override
  String get pickupTime => 'Abholzeit';

  @override
  String get returnTime => 'Rückgabezeit';

  @override
  String get errorRentalReturnTime =>
      'Die Rückgabe muss nach der Abholung liegen.';

  @override
  String rentalDays(int count) {
    return 'Mietwagen: $count Tag(e)';
  }

  @override
  String get errorPhotoSaveFailed =>
      'Dieses Foto konnte nicht gespeichert werden. Bitte ein anderes wählen oder entfernen.';

  @override
  String recalculateAtTripRate(String rate) {
    return 'Mit aktuellem Reisekurs neu berechnen ($rate)';
  }
}
