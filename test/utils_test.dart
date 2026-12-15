import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/core/utils.dart';

void main() {
  test('дата рождения без времени не теряется и не сдвигается', () {
    final date = parseServerDate('1995-05-10');

    expect(date, isNotNull);
    expect(date!.year, 1995);
    expect(date.month, 5);
    expect(date.day, 10);
    expect(date.hour, 0);
    expect(formatBirthDate(date), '10 мая 1995');
  });

  test('время с UTC по-прежнему разбирается как момент времени', () {
    final date = parseServerDate('2026-12-15T06:54:27.691819Z');

    expect(date, isNotNull);
    expect(date!.toUtc().year, 2026);
    expect(date.toUtc().month, 12);
    expect(date.toUtc().day, 15);
  });
}
