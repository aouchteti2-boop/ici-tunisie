import 'package:flutter_test/flutter_test.dart';
import 'package:ici_tunisie/core/theme.dart';
import 'package:ici_tunisie/features/bookings/bookings_common.dart';

void main() {
  test('format date et heure', () {
    final d = DateTime(2026, 11, 20, 9, 5);
    expect(fmtDateTime(d.toUtc().toIso8601String()), '20/11/2026 09:05');
    expect(fmtDateTime(null), '');
    expect(fmtHm(DateTime(2026, 1, 1, 14, 0)), '14:00');
  });

  test('couleurs des statuts de réservation', () {
    expect(bookingColor('completed'), AppColors.green);
    expect(bookingColor('scheduled'), AppColors.primary);
    expect(bookingColor('in_progress'), AppColors.warning);
    expect(bookingColor('cancelled'), AppColors.textSecondary);
    expect(bookingColor('disputed'), AppColors.error);
  });
}
