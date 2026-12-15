import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the Windows installer has a unique AppId and safe interactive uninstall', () {
    final iss = File('windows/installer/brahma.iss').readAsStringSync();
    final idPattern = RegExp(r'^AppId=\{\{([0-9A-Fa-f-]{36})\}', multiLine: true);
    final id = idPattern.firstMatch(iss)?.group(1)?.toUpperCase();
    expect(id, '6DAAFB0C-B2A5-440A-92B9-370050674767');

    // Scan every sibling app installer in ../apps/ to ensure Brahma's AppId is
    // never reused (sharing an AppId makes Windows overwrite one app with another).
    final appsDir = Directory('../apps');
    expect(appsDir.existsSync(), isTrue, reason: 'Expected sibling apps/ directory next to app/');
    var checkedApps = 0;
    for (final entity in appsDir.listSync()) {
      if (entity is! Directory) continue;
      final installerDir = Directory('${entity.path}/windows/installer');
      if (!installerDir.existsSync()) continue;
      for (final file in installerDir.listSync().whereType<File>()) {
        if (!file.path.endsWith('.iss')) continue;
        final otherId = idPattern.firstMatch(file.readAsStringSync())?.group(1)?.toUpperCase();
        expect(otherId, isNotNull, reason: '${file.path} missing valid AppId');
        expect(otherId, isNot(id), reason: '${file.path} shares Brahma AppId $id');
        checkedApps++;
      }
    }
    expect(checkedApps, greaterThanOrEqualTo(7));

    expect(iss, contains(r'Name: "{autoprograms}\Brahma"'));
    // Silent uninstall must keep encrypted data; interactive uninstall offers clean
    // removal scoped strictly to \Brahma\Brahma (never the shared CompanyName parent).
    expect(iss, contains('CurUninstallStep = usPostUninstall'));
    expect(iss, contains('not UninstallSilent'));
    expect(iss, contains('Length(RoamingBase) > 3'));
    expect(iss, contains('Length(LocalBase) > 3'));
    expect(iss, contains('MB_YESNO or MB_DEFBUTTON2'));
    expect(iss, contains('= IDYES'));
    expect(iss, contains(r"'\Brahma\Brahma'"));
    expect(iss, isNot(contains(r"ExpandConstant('{userappdata}\Brahma')")));
    expect(iss, isNot(contains(r"ExpandConstant('{localappdata}\Brahma')")));
  });
}
