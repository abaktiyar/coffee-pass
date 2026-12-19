import 'package:flutter_test/flutter_test.dart';

import 'package:coffee_pass/utils/format.dart';

void main() {
  test('pluralRu picks the right form', () {
    String cups(int n) => pluralRu(n, 'чашка', 'чашки', 'чашек');
    expect(cups(1), 'чашка');
    expect(cups(3), 'чашки');
    expect(cups(5), 'чашек');
    expect(cups(11), 'чашек');
    expect(cups(21), 'чашка');
    expect(cups(22), 'чашки');
  });

  test('formatDistance uses meters, then kilometers', () {
    expect(formatDistance(3), '10 м');
    expect(formatDistance(644), '640 м');
    expect(formatDistance(1530), '1,5 км');
  });

  test('formatDate uses the genitive month', () {
    expect(formatDate(DateTime(2027, 1, 17)), '17 января');
  });

  test('formatTenge groups thousands', () {
    expect(formatTenge(990), '990\u00A0₸');
    expect(formatTenge(24900), '24\u00A0900\u00A0₸');
    expect(formatTenge(1250000), '1\u00A0250\u00A0000\u00A0₸');
  });

  test('formatCups', () {
    expect(formatCups(1), '1 чашка');
    expect(formatCups(22), '22 чашки');
    expect(formatCups(30), '30 чашек');
  });
}
