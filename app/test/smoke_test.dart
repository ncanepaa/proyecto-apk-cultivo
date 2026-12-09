import 'package:flutter_test/flutter_test.dart';
import 'package:cultivo_control/core/data.dart' show isoDay, friendlyError;

void main() {
  test('isoDay formatea con ceros', () => expect(isoDay(DateTime(2026, 3, 5)), '2026-03-05'));
  test('friendlyError traduce códigos de la base', () {
    expect(friendlyError(Exception('ALREADY_DONE: x')), 'Esta actividad ya fue confirmada.');
    expect(friendlyError(Exception('algo raro')), contains('Ocurrió un error'));
  });
}
