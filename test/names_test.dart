import 'package:garagerunner_mobile/core/names.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('names show in Title Case', () {
    expect(titleName('rohan mehta'), 'Rohan Mehta');
    expect(titleName('ROHAN  MEHTA '), 'Rohan Mehta');
    expect(titleName('bruno'), 'Bruno');
    expect(titleName('dr. meera rao'), 'Dr. Meera Rao');
    expect(titleName('mary-jane o\'brien'), "Mary-Jane O'Brien");
    // Mixed case was typed on purpose.
    expect(titleName('Ronald McDonald'), 'Ronald McDonald');
    expect(titleName(''), '');
  });
}
