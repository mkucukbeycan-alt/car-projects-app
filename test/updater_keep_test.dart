import 'package:carprojects/updater.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('kept download path and stale APK clean-up', () {
    expect(apkPath('/t', '0.25.3.54'), '/t/MKsGarage-0.25.3.54.apk');
    final files = [
      '/t/MKsGarage-0.25.2.53.apk',
      '/t/MKsGarage-0.25.3.54.apk',
      '/t/MKsGarage-0.25.4.55.apk.part',
      '/t/MKsGarage-0.25.1.52.apk.part',
      '/t/other.apk',
    ];
    expect(staleApks(files, 54), [
      '/t/MKsGarage-0.25.2.53.apk',
      '/t/MKsGarage-0.25.3.54.apk',
      '/t/MKsGarage-0.25.1.52.apk.part',
    ]);
  });
}
