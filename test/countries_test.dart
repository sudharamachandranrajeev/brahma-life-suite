import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/domain/countries.dart';

void main() {
  test('Find a job (GOV.UK) opens the current service, not the retired DWP site', () {
    final p = Country.of('GB')!.portals.firstWhere((p) => p.name == 'Find a job (GOV.UK)');
    final link = p.link('care assistant', 'Exampletown');
    expect(link.host, 'www.jobs.service.gov.uk');
    expect(link.queryParameters, {'keywords': 'care assistant', 'location': 'Exampletown'});
    for (final c in countries) {
      for (final portal in c.portals) {
        expect(portal.url, isNot(contains('findajob.dwp.gov.uk')));
      }
    }
  });
}
