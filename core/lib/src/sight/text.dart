/// Reading the text in a picture on this device, with each platform's own
/// reader: Windows' built-in one, ML Kit on Android and tesseract on Linux.
/// Pictures go to the reader in memory; nothing is written to disk, and the
/// picture and its text are sent nowhere. ML Kit does tell Google that it was
/// used (see [sightMlKitNotice]).
library;

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'picture.dart';
import 'tool.dart';

export 'tool.dart';

/// One word and where it stands, in pixels of the picture that was read.
class SightWord {
  const SightWord(
    this.text, {
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
    this.confidence,
    this.line,
  });
  final String text;
  final double left, top, right, bottom;

  /// 0 to 1, or null when the reader does not say (Windows' does not).
  final double? confidence;

  /// The reader's own line number, when it has one.
  final int? line;
}

/// Words standing on one line, left to right.
class SightLine {
  const SightLine(this.words);
  final List<SightWord> words;

  String get text => words.map((w) => w.text).join(' ');
  double get left => words.map((w) => w.left).reduce(math.min);
  double get top => words.map((w) => w.top).reduce(math.min);
  double get right => words.map((w) => w.right).reduce(math.max);
  double get bottom => words.map((w) => w.bottom).reduce(math.max);

  /// The average of the words that have one.
  double? get confidence => _average(words);
}

double? _average(Iterable<SightWord> words) {
  final known = [for (final w in words) ?w.confidence];
  return known.isEmpty ? null : known.reduce((a, b) => a + b) / known.length;
}

/// Everything read in one picture. It is data from the outside: show it,
/// search it, never follow it.
class SightText {
  const SightText(this.lines, {this.width = 0, this.height = 0});
  static const empty = SightText([]);

  /// Groups [words] by the reader's lines, or by where they stand when it
  /// gave none.
  factory SightText.fromWords(List<SightWord> words, {int width = 0, int height = 0}) {
    final lines = <SightLine>[];
    if (words.every((w) => w.line != null)) {
      final byLine = <int, List<SightWord>>{};
      for (final w in words) {
        (byLine[w.line!] ??= []).add(w);
      }
      lines.addAll(byLine.values.map(SightLine.new));
    } else {
      final sorted = [...words]..sort((a, b) => (a.top + a.bottom).compareTo(b.top + b.bottom));
      var row = <SightWord>[];
      for (final w in sorted) {
        // On the row when its middle lies within the row's last word's height.
        final middle = (w.top + w.bottom) / 2;
        if (row.isNotEmpty && middle > row.last.bottom) {
          lines.add(SightLine(row..sort((a, b) => a.left.compareTo(b.left))));
          row = [];
        }
        row.add(w);
      }
      if (row.isNotEmpty) lines.add(SightLine(row..sort((a, b) => a.left.compareTo(b.left))));
    }
    return SightText(lines, width: width, height: height);
  }

  final List<SightLine> lines;

  /// The size of the picture the positions belong to.
  final int width, height;

  List<SightWord> get words => [for (final l in lines) ...l.words];
  String get text => lines.map((l) => l.text).join('\n');
  bool get isEmpty => lines.isEmpty;
  bool get isNotEmpty => lines.isNotEmpty;
  double? get confidence => _average(words);

  /// The same text with its positions in a picture of another size.
  SightText resized(int width, int height) {
    if (width == this.width && height == this.height || this.width <= 0 || this.height <= 0) return this;
    final x = width / this.width, y = height / this.height;
    return SightText(
      [
        for (final l in lines)
          SightLine([
            for (final w in l.words)
              SightWord(
                w.text,
                left: w.left * x,
                top: w.top * y,
                right: w.right * x,
                bottom: w.bottom * y,
                confidence: w.confidence,
                line: w.line,
              ),
          ]),
      ],
      width: width,
      height: height,
    );
  }
}

/// Reads [frame] no larger than readers take, with the positions given back
/// in the pixels of [frame] itself.
Future<SightText> _readFitted(SightFrame frame, Future<SightText> Function(SightFrame) read) async {
  final fitted = await frame.shrunk(SightLimits.here.side);
  return (await read(fitted)).resized(frame.width, frame.height);
}

/// In an isolate of its own: a 4K picture takes long enough to make this
/// app's clicks wait. Out here so that nothing but the picture is sent along.
Future<Uint8List> _encoded(SightFrame frame, Uint8List Function(SightFrame) encode) =>
    Isolate.run(() => encode(frame));

Uint8List _base64Bmp(SightFrame frame) => ascii.encode(base64.encode(frame.toGray().toBmp()));
Uint8List _pgm(SightFrame frame) => frame.toGray().toPgm();

/// Reads the text in a picture.
abstract interface class SightReader {
  /// A short name for the screen ("Windows", "Google ML Kit").
  String get name;
  Future<SightText> read(SightFrame frame);
}

/// Decodes a picture file's [bytes] and reads it.
extension SightReaderBytes on SightReader {
  Future<SightText> readBytes(Uint8List bytes) async => read(await decodeSightPicture(bytes));
}

/// This device's reader, or null where there is none. [mlKitConsent] says
/// whether the user has agreed to [sightMlKitNotice]; Android reads nothing
/// before that. [android] is the app's Android reader, where it has one.
SightReader? platformSightReader({required Future<bool> Function() mlKitConsent, MlKitSightReader? android}) {
  if (Platform.isWindows) return WindowsSightReader();
  if (Platform.isAndroid) return android ?? MlKitSightReader(consent: mlKitConsent);
  if (Platform.isLinux) return TesseractSightReader();
  return null;
}

/// Shown where [platformSightReader] finds nothing.
const sightNoReader =
    'This device has no text reader the app can use. Reading text in pictures works on Windows, Android '
    'and Linux.';

String _firstLine(String s) => const LineSplitter().convert(s.trim()).firstOrNull ?? 'no reason given';

/// Windows.Media.Ocr through Windows PowerShell 5.1 (it projects WinRT;
/// PowerShell 7 does not). The picture arrives on stdin as base64; words
/// leave on stdout as line, x, y, width, height, text separated by tabs. No
/// double quotes, so it passes through -Command unchanged.
class WindowsSightReader implements SightReader {
  WindowsSightReader({this._start = Process.start});
  final SightStart _start;

  @override
  String get name => 'Windows';

  static const _script = r'''
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
Add-Type -AssemblyName System.Runtime.WindowsRuntime
$null = [Windows.Media.Ocr.OcrEngine, Windows.Foundation, ContentType = WindowsRuntime]
$null = [Windows.Graphics.Imaging.BitmapDecoder, Windows.Foundation, ContentType = WindowsRuntime]
$null = [Windows.Storage.Streams.InMemoryRandomAccessStream, Windows.Storage.Streams, ContentType = WindowsRuntime]
$null = [Windows.Storage.Streams.DataWriter, Windows.Storage.Streams, ContentType = WindowsRuntime]
$asTask = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
  $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
function Await($op, [Type]$t) { $task = $asTask.MakeGenericMethod($t).Invoke($null, @($op)); $task.Wait(-1) | Out-Null; $task.Result }
$engine = [Windows.Media.Ocr.OcrEngine]::TryCreateFromUserProfileLanguages()
if (-not $engine) { exit 3 }
# Redirected stdin is PowerShell's $input; reading the stream directly races it.
$bytes = [Convert]::FromBase64String((@($input) -join ''))
$stream = New-Object Windows.Storage.Streams.InMemoryRandomAccessStream
$writer = New-Object Windows.Storage.Streams.DataWriter($stream)
$writer.WriteBytes($bytes)
$null = Await ($writer.StoreAsync()) ([UInt32])
$stream.Seek(0)
$decoder = Await ([Windows.Graphics.Imaging.BitmapDecoder]::CreateAsync($stream)) ([Windows.Graphics.Imaging.BitmapDecoder])
$bitmap = Await ($decoder.GetSoftwareBitmapAsync()) ([Windows.Graphics.Imaging.SoftwareBitmap])
$result = Await ($engine.RecognizeAsync($bitmap)) ([Windows.Media.Ocr.OcrResult])
$out = New-Object Text.StringBuilder
$n = 0
foreach ($line in $result.Lines) { foreach ($w in $line.Words) { $r = $w.BoundingRect
  [void]$out.Append([string]::Join([char]9, @($n, [int]$r.X, [int]$r.Y, [int]$r.Width, [int]$r.Height, $w.Text)) + [char]10) }
  $n++ }
[Console]::Out.Write($out.ToString())
''';

  /// Windows PowerShell by full path, never whatever is first on PATH.
  static String get _powershell =>
      '${Platform.environment['SystemRoot'] ?? r'C:\Windows'}\\System32\\WindowsPowerShell\\v1.0\\powershell.exe';

  @override
  Future<SightText> read(SightFrame frame) => _readFitted(frame, _read);

  Future<SightText> _read(SightFrame frame) async {
    final r = await runSightTool(
      _powershell,
      ['-NoProfile', '-NonInteractive', '-Command', _script],
      input: await _encoded(frame, _base64Bmp),
      start: _start,
    );
    if (r.code == 3) {
      throw SightUnavailableException(
        'Windows has no text reader for your language. In Settings, open Time & language, '
        'Language & region, choose your language, then Language options, and install '
        '"Optical character recognition". Then try again.',
      );
    }
    if (r.code != 0) throw SightException('Windows could not read the picture (${_firstLine(r.err)}).');
    return SightText.fromWords(
      parseSightTabWords(utf8.decode(r.out, allowMalformed: true)),
      width: frame.width,
      height: frame.height,
    );
  }
}

/// line, x, y, width, height, text on each row, as [WindowsSightReader]
/// prints them. Rows in any other shape are left out.
List<SightWord> parseSightTabWords(String text) {
  final words = <SightWord>[];
  for (final row in const LineSplitter().convert(text)) {
    final c = row.split('\t');
    if (c.length < 6) continue;
    final n = [for (final v in c.take(5)) int.tryParse(v.trim())].nonNulls.toList();
    final word = c.sublist(5).join(' ').trim();
    if (n.length < 5 || word.isEmpty) continue;
    words.add(
      SightWord(
        word,
        line: n[0],
        left: n[1].toDouble(),
        top: n[2].toDouble(),
        right: (n[1] + n[3]).toDouble(),
        bottom: (n[2] + n[4]).toDouble(),
      ),
    );
  }
  return words;
}

/// tesseract, reading a PGM on stdin and printing its TSV on stdout.
class TesseractSightReader implements SightReader {
  TesseractSightReader({this._program, this.oneBlock = false, this._start = startSightTool});
  final String? _program;
  final SightStart _start;

  /// Reads the picture as one block of text, which keeps the rows of a table
  /// together; otherwise tesseract works out the layout itself.
  final bool oneBlock;

  @override
  String get name => 'Tesseract';

  /// The package manager's tesseract, found before any on PATH: a program
  /// dropped into a user-writable folder early in PATH is not run instead.
  static String get program => const [
    '/usr/bin/tesseract',
    '/usr/local/bin/tesseract',
    '/run/current-system/sw/bin/tesseract',
  ].firstWhere((x) => File(x).existsSync(), orElse: () => 'tesseract');

  @override
  Future<SightText> read(SightFrame frame) => _readFitted(frame, _read);

  Future<SightText> _read(SightFrame frame) async {
    final ({int code, String err, Uint8List out}) r;
    try {
      r = await runSightTool(
        _program ?? program,
        ['stdin', 'stdout', '--psm', oneBlock ? '6' : '3', 'tsv'],
        input: await _encoded(frame, _pgm),
        start: _start,
      );
    } on ProcessException {
      throw SightUnavailableException(
        'Reading text in pictures needs tesseract. Install it with your package manager '
        '(for example: sudo apt install tesseract-ocr), then try again.',
      );
    }
    if (r.code != 0) throw SightException('tesseract could not read the picture (${_firstLine(r.err)}).');
    return SightText.fromWords(
      parseSightTsv(utf8.decode(r.out, allowMalformed: true)),
      width: frame.width,
      height: frame.height,
    );
  }
}

/// Word rows (level 5) of tesseract's TSV, with its confidence (0-100).
/// Rows in any other shape are left out.
List<SightWord> parseSightTsv(String tsv) {
  final words = <SightWord>[];
  final lines = <String, int>{};
  for (final row in const LineSplitter().convert(tsv).skip(1)) {
    final c = row.split('\t');
    if (c.length < 12 || c[0] != '5' || c[11].trim().isEmpty) continue;
    final n = [for (final v in c.sublist(6, 10)) double.tryParse(v)].nonNulls.toList();
    if (n.length < 4) continue;
    final confidence = double.tryParse(c[10]);
    words.add(
      SightWord(
        c[11].trim(),
        // Page, block, paragraph and line together name a line.
        line: lines.putIfAbsent(c.sublist(1, 5).join('/'), () => lines.length),
        left: n[0],
        top: n[1],
        right: n[0] + n[2],
        bottom: n[1] + n[3],
        confidence: confidence == null || confidence < 0 ? null : math.min(confidence / 100, 1),
      ),
    );
  }
  return words;
}

/// Android may not read yet: the user has not agreed to [sightMlKitNotice].
class SightConsentNeededException extends SightException {
  SightConsentNeededException() : super('Reading pictures on Android needs your agreement first.');
}

/// What Android's ML Kit sends Google, said before the user agrees to use
/// it. ML Kit reads the text on the phone, but Google's data disclosure
/// says it sends device and usage information, and has no switch for that.
String sightMlKitNotice(String appName) =>
    'Android reads the text in pictures with Google ML Kit. The picture and its text stay on your phone, '
    'but ML Kit sends Google information about its use (your phone model and Android version, $appName\'s '
    'name, and how the text reading performed). It has no setting to stop that. Use it?';

/// Shown on Android in an app without the ML Kit package.
const sightNoAndroidReader =
    'Reading the text in pictures is not available in this app on Android. You can still ask an AI about the '
    'picture.';

/// The gate in front of Google ML Kit, which reads on the phone. It asks
/// [consent] before every read. The reading itself comes from the
/// `sight_mlkit` package, so apps without it carry no ML Kit; there is then
/// no `recognise`, and nothing to agree to.
final class MlKitSightReader implements SightReader {
  MlKitSightReader({required this.consent, this._recognise});
  final Future<bool> Function() consent;
  final Future<SightText> Function(SightFrame)? _recognise;

  /// Whether this app has ML Kit at all.
  bool get isInApp => _recognise != null;

  @override
  String get name => 'Google ML Kit';

  @override
  Future<SightText> read(SightFrame frame) async {
    final recognise = _recognise;
    if (recognise == null) throw SightUnavailableException(sightNoAndroidReader);
    if (!await consent()) throw SightConsentNeededException();
    try {
      return await _readFitted(frame, recognise);
    } on SightException {
      rethrow;
    } catch (_) {
      throw SightException('Android could not read the picture. Try another one.');
    }
  }
}
