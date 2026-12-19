import 'package:expense_app/core/money/money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Money', () {
    test('adds integer minor units exactly', () {
      const Money a = Money(minorUnits: 2550);
      const Money b = Money(minorUnits: 100);
      expect((a + b).minorUnits, 2650);
    });

    test('subtracts integer minor units exactly', () {
      const Money a = Money(minorUnits: 2550);
      const Money b = Money(minorUnits: 100);
      expect((a - b).minorUnits, 2450);
    });

    test('rejects signed 64-bit overflow', () {
      const Money a = Money(minorUnits: 0x7FFFFFFFFFFFFFFF);
      const Money b = Money(minorUnits: 1);
      expect(() => a + b, throwsA(isA<RangeError>()));
    });

    test('rejects signed 64-bit underflow', () {
      const Money a = Money(minorUnits: -0x7FFFFFFFFFFFFFFF - 1);
      const Money b = Money(minorUnits: 1);
      expect(() => a - b, throwsA(isA<RangeError>()));
    });

    test('rejects mixed currencies', () {
      const Money taka = Money(minorUnits: 100, currencyCode: 'BDT');
      const Money usd = Money(minorUnits: 100, currencyCode: 'USD');
      expect(() => taka + usd, throwsArgumentError);
    });
  });
}
