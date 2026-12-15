import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/domain/book.dart';
import 'package:udyoga/domain/employers.dart';
import 'package:udyoga/domain/licence_watch.dart';
import 'package:udyoga/domain/sponsors.dart';

import 'support.dart';

// Every employer here is made up.

void main() {
  late CareerBook book;
  setUp(() async => book = CareerBook(await Store.open(memoryDatabase())));
  tearDown(() => book.db.close());

  Future<void> saveJob(String company, {String status = 'saved', String id = '1'}) async {
    final ids = await book.importPostings(
      [samplePosting(id: id, company: company, title: 'Care Assistant')],
      sampleProfile,
      today: '2099-01-01',
    );
    await book.setJobStatus(ids.single, status);
  }

  test('saved employers: watched names and aliases, saved and applied jobs', () async {
    await book.saveWatchedEmployer(
      const WatchedEmployer(id: 'w', name: 'Watched Care Ltd', aliases: ['Watched Homecare']),
    );
    await saveJob('Saved Care Ltd');
    await saveJob('Ignored Care Ltd', status: 'dismissed', id: '2');
    final names = await book.savedEmployers();
    expect(names, containsAll(['Watched Care Ltd', 'Watched Homecare', 'Saved Care Ltd']));
    expect(names, isNot(contains('Ignored Care Ltd')));
  });

  test('a saved employer leaving the register or going B-rated becomes a notice, once', () async {
    await saveJob('Saved Care Ltd');
    await saveJob('Rated Care', id: '2');
    await saveJob('Unaffected Care', id: '3');
    final before = SponsorRegister.of(const [
      Sponsor(name: 'Saved Care Limited', routes: {'Skilled Worker'}, rating: 'A'),
      Sponsor(name: 'Rated Care Ltd', routes: {'Skilled Worker'}, rating: 'A'),
      Sponsor(name: 'Unaffected Care Ltd', routes: {'Skilled Worker'}, rating: 'A'),
      Sponsor(name: 'Somebody Else Ltd', routes: {'Skilled Worker'}, rating: 'A'),
    ]);
    final after = SponsorRegister.of(const [
      Sponsor(name: 'Rated Care Ltd', routes: {'Skilled Worker'}, rating: 'B'),
      Sponsor(name: 'Unaffected Care Ltd', routes: {'Skilled Worker'}, rating: 'A'),
    ]);
    final changes = diffRegisters(before, after);
    expect(await book.noteLicenceChanges(changes, today: '2099-02-01'), 2);
    final notices = await book.licenceNotices();
    expect(
      {for (final n in notices) n.employer: n.change},
      {'Saved Care Ltd': 'removed', 'Rated Care': 'downgraded'},
    );
    expect(notices.firstWhere((n) => n.removed).message, contains('licence may be revoked'));
    expect(notices.first.on, '2099-02-01');
    // The same change seen again adds nothing.
    expect(await book.noteLicenceChanges(changes, today: '2099-02-02'), 0);
    await book.dismissLicenceNotice('Saved Care Ltd');
    expect((await book.licenceNotices()).single.employer, 'Rated Care');
  });

  test('no changes, no notices', () async {
    await saveJob('Saved Care Ltd');
    expect(await book.noteLicenceChanges(const SponsorChanges(), today: '2099-02-01'), 0);
    expect(await book.licenceNotices(), isEmpty);
  });
}
