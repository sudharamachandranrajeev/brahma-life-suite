import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'resume.dart';

/// The kinds of file Udyoga reads from the candidate's folders.
const documentExtensions = {'pdf', 'docx', 'txt', 'md'};

/// Larger files are skipped: CVs, letters and notes are far smaller, and the
/// AI takes PDFs only up to about this size.
const maxDocumentBytes = 15 * 1024 * 1024;

/// Folders never worth reading: version control, build output, caches.
const _skipDirs = {'.git', 'node_modules', 'build', '.dart_tool', '__pycache__', '.cache', '.Trash'};

/// A file found in one of the candidate's folders, read and hashed.
class FoundDocument {
  const FoundDocument({
    required this.path,
    required this.name,
    required this.bytes,
    required this.hash,
    this.extracted,
  });
  final String path, name;

  /// The file's content; empty for a file [scanFolders] was told it knows
  /// (only its hash is kept).
  final Uint8List bytes;

  /// SHA-256 of the file, hex: the same file anywhere is the same document.
  final String hash;

  /// The [text] when [scanFolders] already worked it out; null to work it
  /// out on demand.
  final String? extracted;

  String get extension => _extensionOf(name);
  bool get isPdf => extension == 'pdf';

  /// The text, for Word, text and Markdown files; '' for PDFs (the AI reads
  /// those whole) and for files that will not open.
  String get text => extracted ?? _textOf(extension, bytes);
}

String _extensionOf(String name) => name.contains('.') ? name.split('.').last.toLowerCase() : '';

String _textOf(String extension, Uint8List bytes) {
  try {
    return switch (extension) {
      'docx' => docxText(bytes),
      'txt' || 'md' => utf8.decode(bytes, allowMalformed: true),
      _ => '',
    };
  } on FormatException {
    return '';
  }
}

String hashOf(List<int> bytes) => sha256.convert(bytes).toString();

/// [scanFolders] on a background isolate, so reading, hashing and
/// extracting the files does not hold up the screens.
Future<List<FoundDocument>> scanFoldersInBackground(List<String> folders, {Set<String> known = const {}}) =>
    Isolate.run(() => scanFolders(folders, known: known));

/// Every readable document under [folders], each file once even when folders
/// overlap. Hidden files and folders and [_skipDirs] are left out; folders
/// that are missing or cannot be read are skipped silently (a USB drive that
/// is not plugged in is normal).
///
/// A file whose hash is in [known] comes back with its hash only (no bytes,
/// no text); the others come with their bytes and text worked out.
Future<List<FoundDocument>> scanFolders(List<String> folders, {Set<String> known = const {}}) async {
  final seen = <String>{};
  final found = <FoundDocument>[];
  for (final folder in folders) {
    final dir = Directory(folder);
    if (!await dir.exists()) continue;
    await for (final f in _walk(dir)) {
      final name = f.uri.pathSegments.last;
      if (!documentExtensions.contains(name.split('.').last.toLowerCase())) continue;
      if (name.startsWith('~\$')) continue; // Word's lock files
      try {
        if (await f.length() > maxDocumentBytes) continue;
        final path = f.absolute.path;
        if (!seen.add(path)) continue;
        final bytes = await f.readAsBytes();
        final hash = hashOf(bytes);
        final isKnown = known.contains(hash);
        found.add(
          FoundDocument(
            path: path,
            name: name,
            bytes: isKnown ? Uint8List(0) : bytes,
            hash: hash,
            extracted: isKnown ? '' : _textOf(_extensionOf(name), bytes),
          ),
        );
      } on FileSystemException {
        continue;
      }
    }
  }
  return found;
}

Stream<File> _walk(Directory dir) async* {
  List<FileSystemEntity> entries;
  try {
    entries = await dir.list(followLinks: false).toList();
  } on FileSystemException {
    return;
  }
  for (final e in entries) {
    final name = e.uri.pathSegments.where((s) => s.isNotEmpty).last;
    if (name.startsWith('.')) continue;
    if (e is File) {
      yield e;
    } else if (e is Directory && !_skipDirs.contains(name)) {
      yield* _walk(e);
    }
  }
}
