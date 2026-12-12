import 'dart:convert';
import 'dart:io';

import 'package:brahma_core/brahma_core.dart' show Store;
import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/db/database.dart';
import 'package:udyoga/domain/book.dart';
import 'package:udyoga/domain/career_handoff.dart';
import 'package:udyoga/domain/companies_house.dart';
import 'package:udyoga/domain/cqc.dart';
import 'package:udyoga/domain/polite.dart';
import 'package:udyoga/domain/social_advert.dart';
import 'package:udyoga/domain/sponsors.dart';

import 'support.dart';

// Every advert, employer, number and address here is made up. Phone
// numbers use Ofcom's drama ranges where they can.

const today = '2026-12-09';

Set<String> ids(AdvertCheck c) => {for (final s in c.signs) s.id};

CqcLocation loc(String provider, {String rating = 'Good', String website = '', String phone = ''}) =>
    CqcLocation(
      locationId: '1-000000001',
      providerId: '1-100000001',
      providerName: provider,
      locationName: '$provider House',
      town: 'Northtown',
      postcode: 'ZZ1 1AA',
      localAuthority: 'Northshire',
      providerLocalAuthority: 'Northshire',
      activities: 'Personal care',
      rating: rating,
      dormant: false,
      careHome: true,
      companiesHouse: '',
      providerKey: cqcKey(provider),
      locationKey: cqcKey('$provider House'),
      website: website,
      phone: phone,
    );

CqcMatch confirmed(String provider, {String website = '', String phone = ''}) => CqcMatch(
  kind: CqcMatchKind.provider,
  providerName: provider,
  locations: [loc(provider, website: website, phone: phone)],
);

void main() {
  group('extraction', () {
    test('contacts, IDs, postcodes and organisation names', () {
      final f = extractFacts(
        'Care assistants wanted at Bright Meadow Care Ltd, ZZ1 1AA. CQC ID 1-000000001. '
        'Company number 01234567. Email jobs@bright-meadow.example or sam.example@gmail.com, '
        'call 0113 496 0000 or WhatsApp wa.me/440000000000. See https://bright-meadow.example/jobs.',
      );
      expect(f.employers, ['Bright Meadow Care Ltd']);
      expect(f.cqcIds, ['1-000000001']);
      expect(f.companyNumbers, ['01234567']);
      expect(f.postcodes, ['ZZ1 1AA']);
      expect(f.emails, ['jobs@bright-meadow.example', 'sam.example@gmail.com']);
      expect(f.phones.first, '0113 496 0000');
      expect(f.messaging, contains('wa.me/440000000000'));
      expect(f.urls, contains('https://bright-meadow.example/jobs'));
    });

    test('platform from a link, and a reposted advert hashes the same', () {
      expect(platformOf('https://m.facebook.com/groups/1/posts/2'), 'facebook');
      expect(platformOf('https://www.instagram.com/p/x'), 'instagram');
      expect(platformOf('https://t.me/s/somechannel'), 'telegram');
      expect(platformOf('https://example.org'), 'other');
      expect(
        advertHash('Care Assistant needed!!  Sponsorship.'),
        advertHash('care assistant needed sponsorship'),
      );
    });

    test('UK number ranges', () {
      expect(phoneKind('07700 900000'), PhoneKind.mobile);
      expect(phoneKind('070 1234 5678'), PhoneKind.personal);
      expect(phoneKind('+44 7624 000000'), PhoneKind.mobile);
      expect(phoneKind('07600 000000'), PhoneKind.pager);
      expect(phoneKind('0909 879 0000'), PhoneKind.premium);
      expect(phoneKind('0871 000 0000'), PhoneKind.premium);
      expect(phoneKind('0113 496 0000'), PhoneKind.geographic);
      expect(phoneKind('0300 123 2040'), PhoneKind.nonGeographic);
      expect(phoneKind('0800 432 0804'), PhoneKind.freephone);
      expect(phoneKind('+91 90000 00000'), PhoneKind.international);
    });
  });

  group('stop signs', () {
    test('a fee for the certificate is a stop: do not pay', () {
      final c = checkAdvert(
        'Senior carer jobs. Pay £3,000 for your CoS and start next month. WhatsApp only.',
        hourFloor: 12.82,
        today: today,
      );
      expect(ids(c), contains('C1'));
      expect(c.verdict, AdvertVerdict.doNotPay);
      expect(c.summary, contains('Pay £3,000 for your CoS'));
      final steps = [for (final s in c.nextSteps) '${s.title} ${s.phone}'];
      expect(steps, contains('Report Fraud 0300 123 2040'));
      expect(steps, contains('Fair Work Agency 0800 432 0804'));
      expect(steps, contains('Modern Slavery and Exploitation Helpline 08000 121 700'));
    });

    test('a wage next to "sponsorship" is not a fee, and "we never charge" is not a demand', () {
      final c = checkAdvert(
        'Care assistant, £12.90 per hour, 37.5 hours a week. Visa sponsorship available.\n'
        'We never charge any fee for sponsorship.',
        hourFloor: 12.82,
        today: today,
      );
      expect(ids(c), isNot(contains('C1')));
      expect(ids(c), contains('P4'));
    });

    test('guaranteed visas, paper jobs, gift cards and overseas care visas', () {
      expect(ids(checkAdvert('100% visa guaranteed for all applicants.', today: today)), contains('C3'));
      expect(
        ids(checkAdvert('Care assistants wanted. Visa sponsorship guaranteed.', today: today)),
        contains('C3'),
      );
      expect(ids(checkAdvert('Your sponsorship is guaranteed.', today: today)), contains('C3'));
      expect(ids(checkAdvert('Payroll only, no work needed, just for visa.', today: today)), contains('C2'));
      expect(ids(checkAdvert('Pay by gift card to secure your place.', today: today)), contains('C4'));
      expect(
        ids(
          checkAdvert(
            'Care workers needed. Overseas applicants welcome, visa sponsorship provided.',
            today: today,
          ),
        ),
        contains('C5'),
      );
      // Nurses can still come from abroad: no C5.
      expect(
        ids(
          checkAdvert(
            'Registered nurses. Overseas applicants welcome, visa sponsorship provided.',
            today: today,
          ),
        ),
        isNot(contains('C5')),
      );
    });
  });

  group('warning signs and bands', () {
    test('only WhatsApp and a personal email, with low pay, is high risk', () {
      final c = checkAdvert(
        'Care assistants needed urgently! Sponsorship available. £11.50 per hour, zero hours. '
        'Limited slots. Message on WhatsApp or email carejobs.example@gmail.com.',
        hourFloor: 12.82,
        today: today,
      );
      expect(ids(c), containsAll(['M1', 'M2', 'M5', 'M9']));
      expect(c.verdict, AdvertVerdict.highRisk);
      final m2 = c.signs.firstWhere((s) => s.id == 'M2');
      // The evidence names the service, not the address.
      expect(m2.evidence, contains('gmail.com'));
      expect(m2.evidence, isNot(contains('carejobs.example')));
    });

    test('WhatsApp with a website and landline is not flagged on its own', () {
      final c = checkAdvert(
        'Care assistant at Bright Meadow Care Ltd, ZZ1 1AA. WhatsApp us or call 0113 496 0000. '
        'https://bright-meadow.example',
        today: today,
      );
      expect(ids(c), isNot(contains('M1')));
    });

    test('an employer that cannot be identified cannot be verified, which is not an accusation', () {
      final c = checkAdvert('Care job in Northtown, ZZ1 1AA. Good team.', today: today);
      expect(c.verdict, AdvertVerdict.couldNotVerify);
      expect(c.verdict.heading, 'We could not identify the employer yet');
      expect(c.notChecked, contains('Whether the job is real.'));
    });

    test('an A-rated, CQC-registered, well-rated employer checks out so far', () {
      final c = checkAdvert(
        'Care assistant at Bright Meadow Care Ltd, ZZ1 1AA. Sponsorship available after three months. '
        'Apply at https://bright-meadow.example/jobs',
        l: AdvertLookups(
          employer: 'Bright Meadow Care Ltd',
          sponsor: const Sponsor(name: 'Bright Meadow Care Ltd', routes: {'Skilled Worker'}, rating: 'A'),
          registerChecked: true,
          cqcReady: true,
          cqc: confirmed('Bright Meadow Care Ltd', website: 'www.bright-meadow.example'),
        ),
        today: today,
      );
      expect(ids(c), containsAll(['P1', 'P2', 'P3']));
      expect(c.verdict, AdvertVerdict.checksOut);
      expect(c.summary, contains('A-rated licensed sponsor'));
    });

    test('not on the register, no CQC care registration and a new company', () {
      final c = checkAdvert(
        'Care workers wanted at Example Homecare Ltd, ZZ1 1AA. We sponsor your visa.',
        l: AdvertLookups(
          employer: 'Example Homecare Ltd',
          registerChecked: true,
          registerDay: '9 Dec 2026',
          cqcReady: true,
          cqc: CqcMatch.none,
          company: const CompanyFacts(
            number: '01234567',
            name: 'EXAMPLE HOMECARE LTD',
            created: '2026-06-01',
            status: 'active',
          ),
        ),
        today: today,
      );
      expect(ids(c), containsAll(['H4', 'H7', 'M3']));
      expect(c.verdict, AdvertVerdict.highRisk);
      final h4 = c.signs.firstWhere((s) => s.id == 'H4');
      expect(h4.evidence, contains('not found on the register of 9 Dec 2026'));
      expect(h4.evidence, isNot(contains('fake')));
      expect(h4.source.url, contains('register-of-licensed-sponsors'));
    });

    test('every sign keeps its evidence and source through JSON', () {
      final c = checkAdvert('100% visa guaranteed. Pay a £500 fee for sponsorship.', today: today);
      final back = [for (final s in c.signs) AdvertSign.fromJson(s.toJson())];
      expect(back.map((s) => s.id), c.signs.map((s) => s.id));
      expect(back.first.source.name, isNotEmpty);
      expect(back.first.evidence, isNotEmpty);
    });
  });

  group('lookups', () {
    test('a CQC ID belonging to another provider is flagged', () async {
      final db = memoryDatabase();
      addTearDown(db.close);
      await db.into(db.cqcLocations).insert(loc('Other Care Ltd'));
      final tmp = Directory.systemTemp.createTempSync('udyoga-social');
      addTearDown(() => tmp.deleteSync(recursive: true));
      final store = CqcStore(db, PoliteFetcher(db, quietClient()), tmp);
      final l = await lookupAdvert(
        'Join Example Homecare Ltd. CQC ID 1-000000001. We sponsor.',
        cqc: store,
        register: SponsorRegister.of(const []),
      );
      expect(l.employer, 'Example Homecare Ltd');
      expect(l.cqcIdProblem, contains('belongs to Other Care Ltd'));
      expect(l.registerChecked, isTrue);
    });
  });

  group('saved social leads', () {
    late CareerBook book;
    setUp(() async => book = CareerBook(await Store.open(memoryDatabase())));

    test('the same advert saved twice is one lead; searches are kept', () async {
      final c = checkAdvert('Care job, Bright Meadow Care Ltd. 100% visa guaranteed.', today: today);
      final a = await book.saveSocialLead(
        SocialLead(
          platform: 'facebook',
          url: 'https://www.facebook.com/groups/1',
          text: 'Care job, Bright Meadow Care Ltd. 100% visa guaranteed.',
          verdict: c.verdict.name,
          evidence: jsonEncode(c.toJson()),
        ),
      );
      final b = await book.saveSocialLead(
        const SocialLead(platform: 'instagram', text: 'care job bright meadow care ltd 100% visa guaranteed'),
      );
      expect(b.id, a.id);
      expect(b.url, 'https://www.facebook.com/groups/1');
      expect((await book.socialLeads()).length, 1);
      expect(await book.socialLeadHashes(), {advertHash(a.text)});
      expect(a.verdictBand, AdvertVerdict.doNotPay);
      expect(a.signs.map((s) => s.id), contains('C3'));

      await book.setSocialSearches(suggestedSocialSearches(['care assistant'], ['Northtown']));
      final saved = await book.socialSearches();
      expect(saved.first.query, contains('site:facebook.com ("care assistant") (Northtown)'));
      expect(saved.first.url, startsWith('https://duckduckgo.com/?q=site%3Afacebook.com'));
    });
  });

  group('hand-off', () {
    test('a helper\'s social advert becomes a lead with its screenshot copied', () async {
      final book = CareerBook(await Store.open(memoryDatabase()));
      final dir = Directory.systemTemp.createTempSync('udyoga-handoff');
      addTearDown(() => dir.deleteSync(recursive: true));
      Directory('${dir.path}/inbox').createSync();
      Directory('${dir.path}/media').createSync();
      File('${dir.path}/media/a1.png').writeAsBytesSync([137, 80, 78, 71]);
      File('${dir.path}/inbox/1.jsonl').writeAsStringSync(
        '${[
          {
            'v': 1,
            'kind': 'social_advert',
            'id': 'a1',
            'url': 'https://www.facebook.com/groups/1',
            'text': 'Care workers. Pay £2,000 for your CoS.',
            'image': 'media/a1.png',
            'helper': {'verdict': 'high'},
          },
          {'v': 1, 'kind': 'social_advert', 'id': 'a2', 'image': '../secret.png'},
        ].map(jsonEncode).join('\n')}\n',
      );
      final r = await HandoffFolder(dir.path, evidence: '${dir.path}/evidence').run(book, today: today);
      expect(r.imported, 1);
      expect(r.rejected, 1);
      final lead = (await book.socialLeads()).single;
      expect(lead.platform, 'facebook');
      expect(lead.verdictBand, AdvertVerdict.doNotPay);
      expect(lead.helperView['verdict'], 'high');
      expect(File(lead.imageFile).existsSync(), isTrue);
      expect(lead.imageFile, startsWith('${dir.path}/evidence'));
    });
  });
}
