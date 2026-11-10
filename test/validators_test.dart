import 'package:flutter_test/flutter_test.dart';
import 'package:ici_tunisie/core/validators.dart';

void main() {
  test('numéros tunisiens valides', () {
    expect(normalizeTnPhone('22 123 456'), '+21622123456');
    expect(normalizeTnPhone('+216 98 765 432'), '+21698765432');
    expect(normalizeTnPhone('0021671234567'), '+21671234567');
  });
  test('numéros tunisiens invalides', () {
    expect(normalizeTnPhone('12345678'), isNull);
    expect(normalizeTnPhone('2212345'), isNull);
    expect(normalizeTnPhone('abc'), isNull);
    expect(normalizeTnPhone(null), isNull);
  });
}
