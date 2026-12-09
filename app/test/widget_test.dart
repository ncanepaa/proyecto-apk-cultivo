import 'package:flutter_test/flutter_test.dart';
import 'package:cultivo_control/core/theme.dart';

void main() {
  test('Los estados de salud tienen etiquetas y colores', () {
    expect(CC.healthLabel('green'), 'Sin anomalías visibles');
    expect(CC.health('green'), CC.green);
    expect(CC.healthLabel('unknown'), 'Información insuficiente');
    expect(CC.health('unknown'), CC.gray);
  });
}
