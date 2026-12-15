import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/app/providers.dart';
import 'package:udyoga/app/share_intake.dart';
import 'package:udyoga/domain/social_advert.dart';
import 'package:udyoga/domain/sponsors.dart';
import 'package:udyoga/ui/social_check_page.dart';

import 'app_harness.dart';

// Every advert and employer here is made up.

void main() {
  testWidgets('a pasted advert asking for a CoS fee says do not pay, and saves as a lead', (tester) async {
    final app = AppHarness(tester)..phone();
    await app.open();
    await app.run(
      home: const SocialCheckPage(text: 'Senior carer jobs. Pay £3,000 for your CoS. WhatsApp only.'),
      overrides: [
        sponsorRegisterProvider.overrideWith((_) async => SponsorRegister.of(const [])),
        cqcStoreProvider.overrideWith((_) async => null),
        companiesHouseProvider.overrideWith((_) async => null),
      ],
    );
    await app.settle();
    expect(find.text('Do not pay'), findsOneWidget);
    expect(find.textContaining('Report Fraud: 0300 123 2040'), findsOneWidget);
    expect(find.textContaining('Modern Slavery and Exploitation Helpline: 08000 121 700'), findsOneWidget);
    await app.tap(find.byKey(const Key('social-save')));
    final leads = (await tester.runAsync(app.book.socialLeads))!;
    expect(leads.single.verdictBand, AdvertVerdict.doNotPay);
    expect(leads.single.text, contains('£3,000 for your CoS'));
    expect(tester.takeException(), isNull);
    await app.close();
  });

  testWidgets('the saved adverts page lists leads and searches', (tester) async {
    final app = AppHarness(tester)..phone();
    await app.open(
      seed: (b) async {
        await b.saveSocialLead(
          const SocialLead(
            platform: 'facebook',
            text: 'Care job',
            employer: 'Bright Meadow Care Ltd',
            verdict: 'checkFirst',
          ),
        );
        await b.setSocialSearches(const [SocialSearch('Facebook care adverts', 'site:facebook.com "carer"')]);
      },
    );
    await app.run(home: const SocialLeadsPage());
    expect(find.text('Bright Meadow Care Ltd'), findsOneWidget);
    expect(find.text('Check first'), findsOneWidget);
    expect(find.text('Facebook care adverts'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await app.close();
  });

  test('a shared item keeps text, subject and images', () {
    final item = SharedItem.fromPlatform({
      'subject': 'Carers wanted',
      'text': 'https://www.facebook.com/groups/1/posts/2',
      'images': ['/cache/shared/a.png'],
    })!;
    expect(item.text, 'Carers wanted\nhttps://www.facebook.com/groups/1/posts/2');
    expect(item.images, ['/cache/shared/a.png']);
    expect(SharedItem.fromPlatform({'text': ' '}), isNull);
  });
}
