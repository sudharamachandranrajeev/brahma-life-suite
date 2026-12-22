import 'package:brahma_core/brahma_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('matches the everyday parts, ignoring case', () {
    for (final (pattern, text, expected) in [
      ('invoice', 'Your INVOICE is ready', true),
      ('INVOICE', 'your invoice', true),
      (r'^total', 'the total', false),
      (r'^total', 'the\ntotal', true),
      (r'due$', 'now due', true),
      (r'\bcat\b', 'concatenate', false),
      (r'\bcat\b', 'a cat.', true),
      (r'\d{2,3}', 'a 1 b', false),
      (r'^\d{2,3}$', '123', true),
      (r'^\d{2,3}$', '1234', false),
      (r'^a{2}$', 'aa', true),
      (r'^a{2,}$', 'aaaaa', true),
      ('colou?r', 'Color', true),
      ('^(?:cat|dog)s?\$', 'dogs', true),
      ('^(cat|dog)\$', 'cow', false),
      ('[A-C]x', 'bx', true),
      ('[^a-c]x', 'bx', false),
      (r'[\d,.]+', 'abc', false),
      (r'\$\d', r'cost $5', true),
      ('a.c', 'a\nc', false),
      ('über', 'ÜBER', true),
      ('(a*)*b', 'aaab', true),
      ('(a|)+c', 'c', true),
      ('a|b|', 'zzz', true),
      ('[]]', ']', true),
      ('[a-]', '-', true),
    ]) {
      expect(SafePattern(pattern).hasMatch(text), expected, reason: '$pattern on $text');
    }
  });

  test('gives the named parts, longest or shortest as asked', () {
    final p = SafePattern(r'total:?\s*(?<amount>[\d.,]+)\s*(?<currency>eur|gbp)?');
    expect(p.names, ['amount', 'currency']);
    expect(p.match('Total: 12.50 EUR'), {'amount': '12.50', 'currency': 'EUR'});
    expect(p.match('total 7'), {'amount': '7', 'currency': ''});
    expect(p.match('none'), isNull);
    expect(SafePattern('<(?<x>.+)>').match('<a><b>'), {'x': 'a><b'});
    expect(SafePattern('<(?<x>.+?)>').match('<a><b>'), {'x': 'a'});
    expect(SafePattern('(?<x>b+)').match('a\u{1F600}bbb'), {'x': 'bbb'});
  });

  test('patterns that hang ordinary engines finish at once', () {
    final text = '${'a' * 3000}!';
    final watch = Stopwatch()..start();
    for (final p in [
      r'^(a+)+$',
      r'^(a|a)*$',
      r'(a*)*(a*)*b',
      r'(.*)(.*)(.*)(.*)(.*)x',
      r'(?:a?){50}a{50}b',
      r'((a+)+)+b',
    ]) {
      expect(SafePattern(p).hasMatch(text), isFalse, reason: p);
    }
    // Generous for a busy machine: the usual engine would need years.
    expect(watch.elapsed, lessThan(const Duration(seconds: 20)));
  });

  test('refuses what it cannot run, in plain words', () {
    for (final p in [
      '',
      '  ',
      '(',
      ')',
      '(a',
      '[a',
      '*a',
      'a**',
      'a{2,1}',
      'a{',
      'a{101}',
      r'(a)\1',
      '(?=a)',
      '(?<!a)b',
      '(?<1>a)',
      '(?<x>a)(?<x>b)',
      '[z-a]',
      r'\p',
      r'a\',
      '((a{100}){100}){100}',
      '(?:(?:(?:(?:){100}){100}){100}){100}',
      'a' * 201,
    ]) {
      expect(() => SafePattern(p), throwsA(isA<LearnException>()), reason: p);
    }
  });
}
