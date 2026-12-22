import 'dart:convert';
import 'dart:io';

import 'package:brahma_core/brahma_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Something about Mantri that the user has to know.
class MantriException implements Exception, UserFacingError {
  const MantriException(this.message);
  @override
  final String message;
  @override
  String toString() => message;
}

/// Mantri, the dictation app that types what the user says while a key is
/// held, as its own installer puts it on this PC. Brahma opens it and adds to
/// its list of personal words; it changes nothing else there.
class Mantri {
  const Mantri({required this.folder, required this.menuLink});

  /// `%LOCALAPPDATA%\Mantri`: its settings, words and speech models.
  final String folder;

  /// Its entry in the Start menu.
  final String menuLink;

  static const maxWord = 60, _maxFile = 1000000;

  File get wordsFile => File('$folder${Platform.pathSeparator}words.txt');

  Future<bool> get installed => File(menuLink).exists();

  /// Opens Mantri the way the Start menu does.
  Future<void> open() async {
    if (!await installed) throw const MantriException('Mantri is not on this PC any more.');
    await _show(menuLink, 'Mantri did not open. Open it from the Start menu.');
  }

  /// Opens the list in the user's text editor, to change or delete words.
  Future<void> openWords() async {
    if (!await wordsFile.exists()) throw const MantriException('There are no words yet. Add one first.');
    await _show(wordsFile.path, 'The list did not open. It is ${wordsFile.path}');
  }

  static Future<void> _show(String path, String problem) async {
    try {
      await Process.start('${Platform.environment['SystemRoot'] ?? r'C:\Windows'}\\explorer.exe', [
        path,
      ], mode: ProcessStartMode.detached);
    } on ProcessException {
      throw MantriException(problem);
    }
  }

  /// The spellings Mantri has been taught, newest first.
  Future<List<String>> words() async => _wanted(_decode(await _read())).reversed.toList();

  /// Teaches Mantri how [word] is spelled. It only ever adds a line, so what
  /// the user wrote stays, and Mantri reads the list again by itself.
  Future<void> add(String word) async {
    final said = word.trim().replaceAll(RegExp(r'\s+'), ' ');
    final problem = problemWith(said);
    if (problem != null) throw MantriException(problem);
    final raw = await _read();
    if (raw.length + 4 * maxWord > _maxFile) throw const MantriException('The list of words is full.');
    final wide = _wide(raw), text = _decode(raw), key = said.toLowerCase();
    if (_wanted(text).contains(said)) throw MantriException('Mantri already knows "$said".');
    // Mantri goes by the first line for a word, so a second one does nothing.
    for (final line in _lines(text).where((l) => !l.endsWith('='))) {
      if (line.split('=').first.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase() == key) {
        throw MantriException('The list already has "$line". Use "Change or delete words" to correct it.');
      }
    }
    final start = raw.isEmpty ? _header : (text.endsWith('\n') ? '' : '\n');
    final line = '$start$said\n';
    try {
      await wordsFile.parent.create(recursive: true);
      await wordsFile.writeAsBytes(
        wide
            ? [
                for (final c in line.codeUnits) ...[c & 255, c >> 8],
              ]
            : utf8.encode(line),
        mode: FileMode.append,
        flush: true,
      );
    } on FileSystemException {
      throw const MantriException('The word could not be saved. Is the list open in another program?');
    }
  }

  /// Why [word] cannot be added, or null.
  static String? problemWith(String word) {
    if (word.isEmpty) return 'Type a word or a name.';
    if (word.length > maxWord) return 'Use at most $maxWord characters.';
    if (word.contains(RegExp('[\u0000-\u001f\u007f-\u009f\ufeff\ufffd]'))) {
      return 'Use letters and digits only.';
    }
    if (word.contains('=') || word.startsWith('#')) return 'Leave out "=" and a "#" at the start.';
    if (looksLikeSecret(word)) return 'This looks like a password or code. The list is a plain text file.';
    return null;
  }

  Future<List<int>> _read() async {
    try {
      if (await FileSystemEntity.isLink(folder) || await FileSystemEntity.isLink(wordsFile.path)) {
        throw const MantriException(
          'The list of words is a link to another place, so Brahma leaves it alone.',
        );
      }
      if (!await wordsFile.exists()) return const [];
      if (await wordsFile.length() > _maxFile) {
        throw const MantriException('The list of words is too large to read.');
      }
      return await wordsFile.readAsBytes();
    } on FileSystemException {
      throw const MantriException('The list of words could not be read.');
    }
  }

  /// An old Notepad's "Unicode".
  static bool _wide(List<int> raw) => raw.length > 1 && raw[0] == 0xff && raw[1] == 0xfe;

  static String _decode(List<int> raw) => _wide(raw)
      ? String.fromCharCodes([for (var i = 2; i + 1 < raw.length; i += 2) raw[i] | raw[i + 1] << 8])
      : utf8.decode(raw, allowMalformed: true);

  /// Reads the list as Mantri does: "word", "heard = word" or "= word".
  static List<String> _wanted(String text) => {
    for (final line in _lines(text))
      if (line.substring(line.indexOf('=') + 1).trim() case final word when word.isNotEmpty) word,
  }.toList();

  static List<String> _lines(String text) => [
    for (final l in const LineSplitter().convert(text))
      if (l.replaceAll('\ufeff', '').trim() case final line
          when line.isNotEmpty && !line.startsWith('#') && !line.contains('\ufffd') && !line.contains('\x00'))
        line,
  ];

  static const _header =
      '# Mantri\'s personal words. Edit or delete lines as you like.\n'
      '# One name or term on a line teaches Mantri its spelling:      Kozhikode\n'
      '# Heard and wanted, with "=" between, replaces what it hears:  cozy code = Kozhikode\n'
      '# Nothing before the "=" only tells Mantri to expect a word:    = Kozhikode\n';
}

/// Mantri on this PC, or null where it cannot be: it is found on Windows only.
final mantriProvider = Provider<Mantri?>((ref) {
  final local = Platform.environment['LOCALAPPDATA'], roaming = Platform.environment['APPDATA'];
  if (!Platform.isWindows || local == null || roaming == null) return null;
  return Mantri(
    folder: '$local\\Mantri',
    menuLink: '$roaming\\Microsoft\\Windows\\Start Menu\\Programs\\Mantri Dictation.lnk',
  );
});

/// The words Mantri knows, or null while it is not installed.
final mantriWordsProvider = FutureProvider.autoDispose<List<String>?>((ref) async {
  final mantri = ref.watch(mantriProvider);
  return mantri != null && await mantri.installed ? mantri.words() : null;
});
