import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('1. App icon PNG exists and has valid PNG signature', () {
    final file = File('assets/icon/app_icon.png');
    expect(file.existsSync(), isTrue);
    final bytes = file.readAsBytesSync();
    expect(bytes.length, greaterThan(1000));
    expect(bytes.sublist(0, 8), [137, 80, 78, 71, 13, 10, 26, 10]);
  });
}
