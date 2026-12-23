import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travelspendplus/l10n/app_localizations.dart';
import 'package:travelspendplus/domain/money.dart';
import 'package:travelspendplus/ui/formatting.dart';

void main() {
  test('formatMoney includes the currency code and two decimal places', () {
    final result = formatMoney(Money.fromMajor(1234.5, 'EUR'));
    expect(result, contains('EUR'));
    expect(result, contains('1,234.50'));
  });

  test('formatMoney handles a zero amount', () {
    final result = formatMoney(Money(minorUnits: 0, currencyCode: 'USD'));
    expect(result, contains('0.00'));
  });

  testWidgets('categoryLabel resolves the current locale', (tester) async {
    late BuildContext capturedContext;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('zh'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(builder: (context) {
        capturedContext = context;
        return const SizedBox();
      }),
    ));
    await tester.pumpAndSettle();
    expect(categoryLabel(capturedContext, 'food'), '餐饮');
    expect(categoryLabel(capturedContext, 'drinks'), '饮品');
    expect(categoryLabel(capturedContext, 'transport'), '交通');
    expect(categoryLabel(capturedContext, 'sightseeing'), '观光');
  });

  testWidgets('categoryLabel returns a custom (non-built-in) category name as-is', (tester) async {
    late BuildContext capturedContext;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('zh'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(builder: (context) {
        capturedContext = context;
        return const SizedBox();
      }),
    ));
    await tester.pumpAndSettle();
    expect(categoryLabel(capturedContext, 'Souvenirs'), 'Souvenirs');
  });

  testWidgets('formatDate uses a short readable form', (tester) async {
    late BuildContext capturedContext;
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(builder: (context) {
        capturedContext = context;
        return const SizedBox();
      }),
    ));
    await tester.pumpAndSettle();
    expect(formatDate(capturedContext, DateTime(2026, 7, 24)), 'Jul 24, 2026');
  });

  testWidgets('decimal input accepts a comma but never guesses at thousands separators',
      (tester) async {
    late BuildContext context;
    Future<void> useLocale(String code) => tester.pumpWidget(Localizations(
          key: ValueKey(code),
          locale: Locale(code),
          delegates: const [DefaultWidgetsLocalizations.delegate],
          child: Builder(builder: (c) {
            context = c;
            return const SizedBox();
          }),
        ));

    await useLocale('en');
    expect(parseDecimalInput(context, ' 12,5 '), 12.5);
    expect(parseDecimalInput(context, '0,139'), 0.139);
    expect(parseDecimalInput(context, '0.0057894'), 0.0057894);
    for (final invalid in ['', '.', '-5', '1e5', 'NaN', '1,234.5', '1.2.3', '27,887']) {
      expect(parseDecimalInput(context, invalid), isNull, reason: invalid);
    }
    expect(parseAmountInput(context, '1234,50'), 1234.5);
    expect(parseAmountInput(context, '1.234'), isNull);
    expect(parseAmountInput(context, '1,234'), isNull);

    await useLocale('de');
    await tester.pump();
    expect(parseDecimalInput(context, '7,812'), 7.812);
    expect(parseAmountInput(context, '1,234'), isNull);
  });
}
