/// Exact monetary value represented in the smallest currency unit.
/// For BDT, 100 minor units = 1 taka.
class Money {
  const Money({
    required this.minorUnits,
    this.currencyCode = 'BDT',
  });

  final int minorUnits;
  final String currencyCode;

  // SQLite INTEGER and native Dart int are signed 64-bit values.
  static const int _maxInt64 = 0x7FFFFFFFFFFFFFFF;
  static const int _minInt64 = -0x7FFFFFFFFFFFFFFF - 1;

  Money operator +(Money other) {
    _ensureSameCurrency(other);
    if ((other.minorUnits > 0 &&
            minorUnits > _maxInt64 - other.minorUnits) ||
        (other.minorUnits < 0 &&
            minorUnits < _minInt64 - other.minorUnits)) {
      throw RangeError(
        'Money addition exceeds the supported signed 64-bit range.',
      );
    }
    return Money(
      minorUnits: minorUnits + other.minorUnits,
      currencyCode: currencyCode,
    );
  }

  Money operator -(Money other) {
    _ensureSameCurrency(other);
    if ((other.minorUnits < 0 &&
            minorUnits > _maxInt64 + other.minorUnits) ||
        (other.minorUnits > 0 &&
            minorUnits < _minInt64 + other.minorUnits)) {
      throw RangeError(
        'Money subtraction exceeds the supported signed 64-bit range.',
      );
    }
    return Money(
      minorUnits: minorUnits - other.minorUnits,
      currencyCode: currencyCode,
    );
  }

  void _ensureSameCurrency(Money other) {
    if (currencyCode != other.currencyCode) {
      throw ArgumentError(
        'Currency mismatch: $currencyCode / ${other.currencyCode}',
      );
    }
  }
}
