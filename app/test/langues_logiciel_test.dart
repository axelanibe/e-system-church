import 'package:esystem_church/services/langues_logiciel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('langues logiciel maximum, repli honnête', () {
    expect(languesLogiciel.length, greaterThanOrEqualTo(36));
    expect(langueLogicielConnue('sw'), isTrue);
    expect(langueLogicielConnue('xx'), isFalse);
    expect(langueInterfacePour('fr'), 'fr');
    expect(langueInterfacePour('en'), 'en');
    expect(langueInterfacePour('sw'), 'fr');
    expect(nomLangueLogiciel('ln'), 'Lingála');
  });
}
