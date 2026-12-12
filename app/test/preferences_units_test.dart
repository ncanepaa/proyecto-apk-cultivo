import 'package:flutter_test/flutter_test.dart';
import 'package:cultivo_control/core/preferences.dart';

void main() {
  test('converts entered imperial height to stored centimeters', () {
    expect(storedCentimeters(5, imperial: true), closeTo(12.7, 0.001));
    expect(storedCentimeters(12.7, imperial: false), 12.7);
  });

  test('converts indoor temperatures to stored Celsius', () {
    expect(storedCelsius(68, imperial: true), closeTo(20, 0.001));
    expect(storedCelsius(20, imperial: false), 20);
    expect(formatTemperature(20, imperial: true), '68.0 °F');
  });

  test('formats heights and wind speed with selected units', () {
    expect(formatHeight(12.7, imperial: true), '5.0 in');
    expect(formatHeight(12.7, imperial: false), '12.7 cm');
    expect(formatWindSpeed(10, imperial: true), '6 mph');
    expect(formatWindSpeed(10, imperial: false), '10 km/h');
  });
}
