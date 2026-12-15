import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/domain/eligibility.dart';
import 'package:udyoga/domain/profile.dart';
import 'package:udyoga/domain/sponsorship_wording.dart';
import 'package:udyoga/domain/work_rights.dart';

// Made-up advert lines, written the way real UK adverts word them.

const nhsLine =
    'Applications from job seekers who require current Skilled worker sponsorship to work in the UK are '
    'welcome and will be considered alongside all other applications.';

const careAdvert = '''
Care Assistant, Example Lodge Care Home.
Guaranteed 37.5 hours a week, £12.90 an hour.
Visa Sponsorship is available for UK based candidates only.
''';

const refusesVisaHolders = '''
Support Worker, Example Homecare Ltd.
Please note we are unable to accept applicants with Skilled Worker Visas.
''';

const conditionalAdvert = '''
Healthcare Assistant, Band 3.
Sponsorship will only be offered if eligible under the current Home Office rules.
''';

void main() {
  group('sentence by sentence', () {
    const cases = {
      nhsLine: SponsorshipWording.boilerplate,
      'Candidates requiring sponsorship will be considered.': SponsorshipWording.boilerplate,
      'We are a licensed sponsor and can offer Skilled Worker sponsorship.': SponsorshipWording.offer,
      'Visa sponsorship is available for this role.': SponsorshipWording.offer,
      'A certificate of sponsorship will be issued to the successful candidate.': SponsorshipWording.offer,
      'Unfortunately we cannot offer visa sponsorship.': SponsorshipWording.refusal,
      'This post does not meet the eligibility criteria for Skilled Worker sponsorship.':
          SponsorshipWording.refusal,
      'Please note we are unable to accept applicants with Skilled Worker Visas.': SponsorshipWording.refusal,
      'Applicants requiring sponsorship will not be considered.': SponsorshipWording.refusal,
      'Sponsorship may not be available for this post.': SponsorshipWording.maybeNot,
      'Visa Sponsorship is available for UK based candidates only.': SponsorshipWording.ukBasedOnly,
      'We offer in-country sponsorship to people already working in care.': SponsorshipWording.ukBasedOnly,
      'Sponsorship will only be offered if eligible.': SponsorshipWording.conditional,
      'Applicants may be considered for sponsorship if the role does not meet eligibility for sponsorship '
              'they will be told.':
          SponsorshipWording.conditional,
      'Sponsorship is available subject to meeting Home Office requirements.': SponsorshipWording.conditional,
      'Experience of EPR systems is essential.': SponsorshipWording.none,
    };
    for (final e in cases.entries) {
      test('"${e.key.length > 50 ? '${e.key.substring(0, 50)}...' : e.key}" is ${e.value.name}', () {
        expect(sponsorshipWordingOf(e.key), e.value);
      });
    }
  });

  group('the whole advert', () {
    test('the strongest line decides: a refusal beats the NHS standard line', () {
      final v = sponsorshipVerdict(
        sentencesOf(
          '$nhsLine\nPlease note: this post does not meet the eligibility criteria for sponsorship.',
        ),
      );
      expect(v!.wording, SponsorshipWording.refusal);
    });

    test('the NHS standard line alone is not an offer', () {
      final v = sponsorshipVerdict(sentencesOf(nhsLine));
      expect(v!.wording, SponsorshipWording.boilerplate);
      expect(v.wording.offers, isFalse);
    });

    test('UK-based only, refusal of visa holders and conditional adverts', () {
      expect(sponsorshipVerdict(sentencesOf(careAdvert))!.wording, SponsorshipWording.ukBasedOnly);
      expect(sponsorshipVerdict(sentencesOf(refusesVisaHolders))!.wording, SponsorshipWording.refusal);
      expect(sponsorshipVerdict(sentencesOf(conditionalAdvert))!.wording, SponsorshipWording.conditional);
    });

    test('an advert that says nothing has no verdict', () {
      expect(sponsorshipVerdict(sentencesOf('Band 5 Staff Nurse. Full time.')), isNull);
    });
  });

  group('in the eligibility check', () {
    CandidateProfile person({String country = 'GB'}) => CandidateProfile(country: country);

    test('a UK-only offer is a plain offer for someone living in the UK, a caution otherwise', () {
      final here = checkEligibility(
        person(),
        title: 'Care Assistant',
        description: careAdvert,
        country: 'GB',
        today: '2026-12-09',
      );
      final f = here.findings.firstWhere((f) => f.kind == EligibilityKind.sponsorshipOffered);
      expect(f.severity, Severity.info);
      expect(f.note, contains('already living in the UK'));

      final abroad = checkEligibility(
        person(country: 'IN'),
        title: 'Care Assistant',
        description: careAdvert,
        country: 'GB',
        today: '2026-12-09',
      );
      expect(
        abroad.findings.firstWhere((f) => f.kind == EligibilityKind.sponsorshipOffered).severity,
        Severity.caution,
      );
    });

    test('a conditional offer is a caution', () {
      final c = checkEligibility(
        person(),
        title: 'Healthcare Assistant',
        description: conditionalAdvert,
        country: 'GB',
        today: '2026-12-09',
      );
      final f = c.findings.firstWhere((f) => f.kind == EligibilityKind.sponsorshipOffered);
      expect(f.severity, Severity.caution);
      expect(f.note, contains('only if the job meets the visa rules'));
    });

    test('with a lasting right to work, none of it matters', () {
      const settled = CandidateProfile(
        country: 'GB',
        rights: WorkRights(
          rightToWork: [RightToWork(country: 'GB', status: 'Settled')],
        ),
      );
      final c = checkEligibility(
        settled,
        title: 'Care Assistant',
        description: '$careAdvert\n$nhsLine',
        country: 'GB',
        today: '2026-12-09',
      );
      expect(c.findings.where((f) => f.kind.name.startsWith('sponsorship')).map((f) => f.severity).toSet(), {
        Severity.clear,
      });
    });
  });
}
