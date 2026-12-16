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

  test('LinkedIn and Indeed search within the plan\'s radius, snapped to a distance they take', () {
    final linkedin = globalPortals.firstWhere((p) => p.name == 'LinkedIn Jobs');
    expect(linkedin.link('clerk', 'Letchworth', miles: 20).queryParameters['distance'], '25');
    expect(linkedin.link('clerk', 'Letchworth', miles: 500).queryParameters['distance'], '100');
    expect(linkedin.link('clerk', 'Letchworth').queryParameters.containsKey('distance'), isFalse);
    final indeed = portalsFor('GB').firstWhere((p) => p.name == 'Indeed');
    final link = indeed.link('clerk', 'Letchworth', miles: 15);
    expect(link.queryParameters, {'q': 'clerk', 'l': 'Letchworth', 'radius': '15'});
    expect(indeed.link('clerk', 'Letchworth').queryParameters, {'q': 'clerk', 'l': 'Letchworth'});
  });
}
