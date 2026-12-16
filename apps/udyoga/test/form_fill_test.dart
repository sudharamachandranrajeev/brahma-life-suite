import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/domain/form_fill.dart';
import 'package:udyoga/domain/profile.dart';

const _p = CandidateProfile(
  name: 'Sam Example',
  email: 'sam@example.com',
  phone: '07700 900123',
  location: 'Exampletown, EX1 2AB',
  currentRole: 'Ward Clerk',
  currentEmployer: 'Sample Trust',
  skills: ['Rotas', 'Patient records'],
);

FillData get _data =>
    FillData.of(_p, statement: 'I meet the person specification because I keep ward records.');

void main() {
  group('which box asks for what', () {
    FillSlot? slot(String label, {String type = 'text', String name = '', String nearby = ''}) =>
        slotFor(FormBox(selector: '#x', label: label, type: type, name: name, nearby: nearby));

    test('contact boxes', () {
      expect(slot('First name'), FillSlot.firstName);
      expect(slot('', name: 'applicant_lastName'), FillSlot.lastName);
      expect(slot('Surname'), FillSlot.lastName);
      expect(slot('Full name'), FillSlot.fullName);
      expect(slot('Email address'), FillSlot.email);
      expect(slot('Mobile number'), FillSlot.phone);
      expect(slot('Lastly, tell me your mobile number?', name: 'Mobile'), FillSlot.phone);
      expect(slot('Postcode'), FillSlot.postcode);
      expect(slot('Town or city'), FillSlot.town);
      expect(slot('LinkedIn profile URL'), FillSlot.linkedin);
    });

    test('names that are not the person are not filled with theirs', () {
      expect(slot('Employer name'), isNot(FillSlot.fullName));
      expect(slot('Referee name'), isNot(FillSlot.fullName));
      expect(slot('Middle name'), isNot(FillSlot.fullName));
      expect(slot('Address line 2'), isNot(FillSlot.address));
      expect(slot('Country of birth'), isNot(FillSlot.country));
      expect(slot('Job reference number'), isNot(FillSlot.references));
    });

    test('long answers and files', () {
      expect(slot('Supporting information', type: 'textarea'), FillSlot.statement);
      expect(slot('Cover letter', type: 'textarea'), FillSlot.coverLetter);
      expect(slot('Upload your CV', type: 'file'), FillSlot.cvFile);
      expect(slot('Upload a covering letter', type: 'file'), FillSlot.coverLetterFile);
      expect(slot('Describe a time you helped a patient', type: 'textarea'), isNull);
    });
  });

  group('the preview', () {
    test('every matched box is ticked with its value and source', () {
      final plan = matchBoxes([
        const FormBox(selector: '#f', label: 'First name'),
        const FormBox(selector: '#e', label: 'Email', type: 'email'),
        const FormBox(selector: '#s', label: 'Supporting information', type: 'textarea'),
      ], _data);
      expect(plan.rows.map((r) => (r.box.selector, r.value, r.include)), [
        ('#f', 'Sam', true),
        ('#e', 'sam@example.com', true),
        ('#s', 'I meet the person specification because I keep ward records.', true),
      ]);
      expect(plan.rows.last.source, 'The CV tailored for this job');
    });

    test('passwords, hidden and button boxes are never listed', () {
      final plan = matchBoxes([
        const FormBox(selector: '#p', label: 'Email password', type: 'password'),
        const FormBox(selector: '#h', label: 'Email', type: 'hidden'),
        const FormBox(selector: '#b', label: 'Submit application', type: 'submit'),
        const FormBox(selector: '#c', label: 'I agree', type: 'checkbox'),
      ], _data);
      expect(plan.rows, isEmpty);
      expect(plan.unmatched, isEmpty);
    });

    test('a box already filled in, a file box and an over-limit answer are unticked', () {
      final plan = matchBoxes([
        const FormBox(selector: '#f', label: 'First name', hasValue: true),
        const FormBox(selector: '#cv', label: 'Upload your CV', type: 'file'),
        const FormBox(selector: '#s', label: 'Supporting information (max 5 words)', type: 'textarea'),
      ], FillData.of(_p, statement: 'One two three four five six seven.', hasCv: true));
      expect(plan.rows.map((r) => r.include), [false, false, false]);
      expect(plan.rows[1].note, contains('upload'));
      expect(plan.rows[2].note, contains('5 words'));
    });

    test('values are cut to the box and lists pick their own choice', () {
      final plan = matchBoxes([
        const FormBox(selector: '#e', label: 'Current employer', maxLength: 6),
        const FormBox(selector: '#t', label: 'Town', type: 'select', options: ['Othertown', 'Exampletown']),
        const FormBox(selector: '#n', label: 'Postcode', type: 'select', options: ['Not listed']),
      ], _data);
      expect(plan.rows[0].value, 'Sample');
      expect(plan.rows[0].note, contains('6 characters'));
      expect((plan.rows[1].value, plan.rows[1].include), ('Exampletown', true));
      expect(plan.rows[2].include, isFalse);
    });

    test('a question with no profile answer uses an approved answer, else waits for one', () {
      const q = FormBox(selector: '#q', label: 'Describe a time you helped a patient', type: 'textarea');
      const other = FormBox(selector: '#o', label: 'Tell us about a hobby of yours', type: 'textarea');
      final plan = matchBoxes(
        [q, other],
        _data,
        answerFor: (b) => b.selector == '#q'
            ? const SavedAnswer(answerId: 'a1', questionId: 'q1', text: 'On a busy ward ...', length: 'short')
            : null,
      );
      expect(plan.rows.single.value, 'On a busy ward ...');
      expect(plan.rows.single.answer?.answerId, 'a1');
      expect(plan.unmatched.single.selector, '#o');
    });

    test('limits are read from the question', () {
      expect(limitOf('Why this job? (max 250 words)'), (words: 250, chars: null));
      expect(limitOf('Up to 1,500 characters'), (words: null, chars: 1500));
      expect(limitOf('500 words maximum'), (words: 500, chars: null));
      expect(limitOf('Tell us about yourself'), (words: null, chars: null));
    });
  });

  group('never submits', () {
    test('the fill and list scripts press nothing', () {
      final fill = fillFormScript([(selector: '#a', value: 'x')], origin: 'https://jobs.example.org');
      // Portals that check a box on key release see it filled, with no key.
      expect(fill, contains("new Event('keyup', {bubbles: true})"));
      for (final script in [fill, listFieldsScript]) {
        for (final banned in [
          '.click(',
          '.submit(',
          'requestSubmit',
          'MouseEvent',
          'KeyboardEvent',
          'KeyEvent',
        ]) {
          expect(script.contains(banned), isFalse, reason: banned);
        }
      }
      expect(listFieldsScript, contains("'password'"));
    });

    test('no code in the fill path presses a button or submits a form', () {
      for (final path in ['lib/domain/form_fill.dart', 'lib/ui/form_fill_ui.dart']) {
        final code = File(path).readAsStringSync();
        for (final banned in ['.click(', '.submit(', 'requestSubmit', 'MouseEvent', 'KeyboardEvent']) {
          expect(code.contains(banned), isFalse, reason: '$path has $banned');
        }
      }
    });

    test('the fill runs only on the page the boxes were listed from', () {
      final fill = fillFormScript([(selector: '#a', value: 'x')], origin: "https://jobs.example.org'};x()//");
      // The origin is embedded as a JSON string, so a crafted one stays text.
      expect(fill, contains(r'location.origin !== "https://jobs.example.org'));
      expect(fill.indexOf('location.origin'), lessThan(fill.indexOf('querySelector')));
      expect(fill, contains('pageChanged'));
      expect(fillPageChanged('{"pageChanged":true,"results":[]}'), isTrue);
      expect(fillPageChanged('{"results":[{"s":"#a","ok":true}]}'), isFalse);
      expect(fillPageChanged(null), isFalse);
      expect(listFieldsScript, contains('origin: location.origin'));
    });

    test('boxes that cannot be seen are not listed', () {
      for (final check in ['aria-hidden', 'inert', 'opacity', 'clipPath', 'scrollWidth', 'visibility']) {
        expect(listFieldsScript, contains(check), reason: check);
      }
    });

    test('the fill reply lists only the boxes that took their value', () {
      expect(filledSelectors('{"results":[{"s":"#a","ok":true},{"s":"#b","ok":false}]}'), {'#a'});
      expect(filledSelectors('"{\\"results\\":[{\\"s\\":\\"#a\\",\\"ok\\":true}]}"'), {'#a'});
      expect(filledSelectors(null), isEmpty);
    });
  });

  group('the confirmation page', () {
    test('is recognised with its reference', () {
      final s = submissionSeen(
        'Application submitted',
        'Thank you for your application. Your application reference number is: SAMPLE-4471.',
      );
      expect(s?.phrase, isNotNull);
      expect(s?.reference, 'SAMPLE-4471');
      expect(submissionSeen('', 'We have received your application for Ward Clerk.'), isNotNull);
      expect(submissionSeen('Done', 'You have successfully applied.'), isNotNull);
    });

    test('the form itself is not taken for one', () {
      expect(submissionSeen('Apply', 'Before you submit your application, check your answers.'), isNull);
      expect(submissionSeen('Job advert', 'Job reference: ABC. Apply now.'), isNull);
      expect(submissionSeen('Guidance', 'Your reference is your manager.'), isNull);
    });

    test('the filled answers are kept as question and answer', () {
      expect(
        filledAnswersText([(label: 'First name', value: 'Sam'), (label: 'Why us?', value: 'Because ...')]),
        'First name\nSam\n\nWhy us?\nBecause ...',
      );
    });
  });

  group('what the page says is not trusted', () {
    test('only http and https addresses with a site are kept', () {
      expect(safeWebUrl('https://jobs.example.org/apply'), 'https://jobs.example.org/apply');
      expect(safeWebUrl('http://jobs.example.org/'), 'http://jobs.example.org/');
      for (final bad in [
        'javascript:alert(1)',
        'file:///C:/x',
        'data:text/html,x',
        'intent://x',
        'https://',
        '',
        42,
        null,
        'https://jobs.example.org/${'a' * 3000}',
      ]) {
        expect(safeWebUrl(bad), '', reason: '$bad');
      }
    });

    test("the web view's own address wins over the page's", () {
      const native = 'https://jobs.example.org/apply';
      expect(
        trustedPageUrl(native, 'https://jobs.example.org/apply#step2'),
        'https://jobs.example.org/apply#step2',
      );
      expect(trustedPageUrl(native, 'https://elsewhere.example.com/'), native);
      expect(trustedPageUrl(native, 'javascript:x'), native);
      expect(trustedPageUrl(null, 'https://jobs.example.org/'), 'https://jobs.example.org/');
      expect(trustedPageUrl(null, 'file:///etc/passwd'), '');
      expect(originOf('https://jobs.example.org:8443/a?b'), 'https://jobs.example.org:8443');
    });

    test('boxes are capped in number and length', () {
      final long = {
        'selector': '#${'s' * 900}',
        'name': 'n' * 900,
        'label': 'L' * 5000,
        'nearby': 'N' * 5000,
        'type': 'text',
        'options': [for (var i = 0; i < 500; i++) 'o' * 900],
      };
      final raw = jsonEncode({
        'url': 'https://jobs.example.org/apply',
        'title': 'Apply',
        'fields': [
          long,
          for (var i = 0; i < 400; i++) {'selector': '#b$i', 'label': 'Box $i', 'type': 'text'},
        ],
      });
      final page = decodeBoxes(raw);
      expect(page.url, 'https://jobs.example.org/apply');
      expect(page.origin, 'https://jobs.example.org');
      expect(page.boxes, hasLength(maxBoxes));
      final b = page.boxes.first;
      expect(b.selector.length, lessThanOrEqualTo(maxSelector));
      expect(b.name.length, lessThanOrEqualTo(maxSelector));
      expect(b.label.length, lessThanOrEqualTo(maxLabel));
      expect(b.nearby.length, lessThanOrEqualTo(maxLabel));
      expect(b.options.length, lessThanOrEqualTo(maxOptions));
      expect(b.options.every((o) => o.length <= maxSelector), isTrue);
      expect(decodeBoxes(jsonEncode({'url': 'javascript:x', 'fields': []})).url, '');
      // Far too much text from a page is not read at all.
      expect(decodeBoxes('"${'x' * 4000001}"').boxes, isEmpty);
    });
  });
}
