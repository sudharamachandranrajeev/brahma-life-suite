import 'dart:convert';
import 'dart:io' show ZLibCodec;
import 'dart:typed_data';

/// One page: an RGB picture, three bytes a pixel, rows top to bottom.
typedef PdfPage = ({int width, int height, Uint8List rgb});

/// A PDF of [pages], each a full-page picture [pointsWide] points across.
/// Enough for a LinkedIn document post, which shows pages as pictures
/// anyway, without a PDF package.
Uint8List imagePdf(List<PdfPage> pages, {double pointsWide = 540}) {
  final out = BytesBuilder(copy: false);
  final offsets = <int>[];
  void put(String s) => out.add(latin1.encode(s));
  void object(String body, [List<int>? stream]) {
    offsets.add(out.length);
    put('${offsets.length} 0 obj\n$body');
    if (stream != null) {
      put('\nstream\n');
      out.add(stream);
      put('\nendstream');
    }
    put('\nendobj\n');
  }

  put('%PDF-1.4\n%\xE2\xE3\xCF\xD3\n');
  // 1 is the catalog, 2 the page tree; each page then takes three objects:
  // the page, its picture and the drawing that places the picture.
  final kids = [for (var i = 0; i < pages.length; i++) '${3 + i * 3} 0 R'];
  object('<< /Type /Catalog /Pages 2 0 R >>');
  object('<< /Type /Pages /Kids [${kids.join(' ')}] /Count ${pages.length} >>');
  for (final (i, p) in pages.indexed) {
    final n = 3 + i * 3;
    final w = _num(pointsWide), h = _num(pointsWide * p.height / p.width);
    object(
      '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 $w $h] '
      '/Resources << /XObject << /Im0 ${n + 1} 0 R >> >> /Contents ${n + 2} 0 R >>',
    );
    final picture = ZLibCodec(level: 9).encode(p.rgb);
    object(
      '<< /Type /XObject /Subtype /Image /Width ${p.width} /Height ${p.height} /ColorSpace /DeviceRGB '
      '/BitsPerComponent 8 /Filter /FlateDecode /Length ${picture.length} >>',
      picture,
    );
    final draw = latin1.encode('q $w 0 0 $h 0 0 cm /Im0 Do Q');
    object('<< /Length ${draw.length} >>', draw);
  }
  final xref = out.length;
  put('xref\n0 ${offsets.length + 1}\n0000000000 65535 f \n');
  for (final o in offsets) {
    put('${o.toString().padLeft(10, '0')} 00000 n \n');
  }
  put('trailer\n<< /Size ${offsets.length + 1} /Root 1 0 R >>\nstartxref\n$xref\n%%EOF\n');
  return out.takeBytes();
}

String _num(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

/// One paragraph of a text PDF: wrapped to the page, in Helvetica (bold
/// for headings), [before] points below the one above it, with a bullet
/// and a hanging indent when [bullet] is set.
typedef PdfText = ({String text, double size, bool bold, double before, bool bullet});

/// An A4 PDF of real, selectable text (not pictures), one column, in the
/// standard Helvetica fonts every reader has, so applicant tracking systems
/// can read it. Characters outside Windows-1252 print as "?".
Uint8List textPdf(List<PdfText> paragraphs, {String title = ''}) {
  const width = 595.0, height = 842.0, margin = 56.0, indent = 14.0;
  final pages = <StringBuffer>[StringBuffer()];
  var y = height - margin;
  for (final p in paragraphs) {
    final lead = p.size * 1.3;
    final left = margin + (p.bullet ? indent : 0);
    final lines = _wrap(p.text, (width - margin - left) * 1000 / p.size, p.bold);
    y -= p.before;
    for (final (i, line) in lines.indexed) {
      if (y - lead < margin) {
        pages.add(StringBuffer());
        y = height - margin;
      }
      y -= lead;
      final font = p.bold ? '/F2' : '/F1';
      if (p.bullet && i == 0) {
        pages.last.write(
          'BT /F1 ${_num(p.size)} Tf ${_num(margin + 2)} ${_num(y)} Td (${_pdfString('•')}) Tj ET\n',
        );
      }
      pages.last.write(
        'BT $font ${_num(p.size)} Tf ${_num(left)} ${_num(y)} Td (${_pdfString(line)}) Tj ET\n',
      );
    }
  }

  final out = BytesBuilder(copy: false);
  final offsets = <int>[];
  void put(String s) => out.add(latin1.encode(s));
  void object(String body, [List<int>? stream]) {
    offsets.add(out.length);
    put('${offsets.length} 0 obj\n$body');
    if (stream != null) {
      put('\nstream\n');
      out.add(stream);
      put('\nendstream');
    }
    put('\nendobj\n');
  }

  put('%PDF-1.4\n%\xE2\xE3\xCF\xD3\n');
  // 1 catalog, 2 page tree, 3 and 4 the fonts, 5 the document's title;
  // then each page takes two objects: the page and its text.
  final kids = [for (var i = 0; i < pages.length; i++) '${6 + i * 2} 0 R'];
  object('<< /Type /Catalog /Pages 2 0 R >>');
  object('<< /Type /Pages /Kids [${kids.join(' ')}] /Count ${pages.length} >>');
  object('<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>');
  object('<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold /Encoding /WinAnsiEncoding >>');
  object('<< /Title (${_pdfString(title)}) /Producer (Udyoga) >>');
  for (final (i, page) in pages.indexed) {
    final n = 6 + i * 2;
    object(
      '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 ${_num(width)} ${_num(height)}] '
      '/Resources << /Font << /F1 3 0 R /F2 4 0 R >> >> /Contents ${n + 1} 0 R >>',
    );
    final text = latin1.encode(page.toString());
    object('<< /Length ${text.length} >>', text);
  }
  final xref = out.length;
  put('xref\n0 ${offsets.length + 1}\n0000000000 65535 f \n');
  for (final o in offsets) {
    put('${o.toString().padLeft(10, '0')} 00000 n \n');
  }
  put('trailer\n<< /Size ${offsets.length + 1} /Root 1 0 R /Info 5 0 R >>\nstartxref\n$xref\n%%EOF\n');
  return out.takeBytes();
}

/// Windows-1252 for the characters above Latin-1's control range that CVs
/// use; Latin-1 itself maps to the same bytes.
const _winAnsi = {
  '€': 0x80, '‚': 0x82, '„': 0x84, '…': 0x85, '•': 0x95, '–': 0x96, '—': 0x97, //
  '‘': 0x91, '’': 0x92, '“': 0x93, '”': 0x94, '™': 0x99, ' ': 0x20,
};

/// [s] as a PDF literal string's body in WinAnsiEncoding.
String _pdfString(String s) {
  final b = StringBuffer();
  for (final r in s.runes) {
    final c = String.fromCharCode(r);
    final code = _winAnsi[c] ?? (r >= 0x20 && r <= 0x7E || r >= 0xA1 && r <= 0xFF ? r : 0x3F);
    if (code == 0x28 || code == 0x29 || code == 0x5C) b.write('\\');
    b.writeCharCode(code);
  }
  return b.toString();
}

/// Helvetica and Helvetica-Bold advance widths (thousandths of the size)
/// for ASCII 32 to 126, from Adobe's font metrics.
final _regular = _widths(
  '278,278,355,556,556,889,667,191,333,333,389,584,278,333,278,278,556,556,556,556,556,556,556,556,556,556,'
  '278,278,584,584,584,556,1015,667,667,722,722,667,611,778,722,278,500,667,556,833,722,778,667,778,722,667,'
  '611,722,667,944,667,667,611,278,278,278,469,556,333,556,556,500,556,556,278,556,556,222,222,500,222,833,'
  '556,556,556,556,333,500,278,556,500,722,500,500,500,334,260,334,584',
);
final _bold = _widths(
  '278,333,474,556,556,889,722,238,333,333,389,584,278,333,278,278,556,556,556,556,556,556,556,556,556,556,'
  '333,333,584,584,584,611,975,722,722,722,722,667,611,778,722,278,556,722,611,833,722,778,667,778,722,667,'
  '611,722,667,944,667,667,611,333,278,333,584,556,333,556,611,556,611,556,333,611,611,278,278,556,278,889,'
  '611,611,611,611,389,556,333,611,556,778,556,556,500,389,280,389,584',
);
List<int> _widths(String csv) => [for (final w in csv.split(',')) int.parse(w)];

double _width(String s, bool bold) {
  final table = bold ? _bold : _regular;
  var w = 0.0;
  for (final r in s.runes) {
    w += r >= 32 && r <= 126
        ? table[r - 32]
        : switch (r) {
            0x2022 => 350,
            0x2014 => 1000,
            _ => 556,
          };
  }
  return w;
}

/// [text] broken into lines no wider than [room] (thousandths of the size);
/// a word longer than a line is cut. Line breaks in [text] are kept.
List<String> _wrap(String text, double room, bool bold) {
  final out = <String>[];
  for (final para in text.split('\n')) {
    var line = '';
    for (var word in para.split(RegExp(r'\s+')).where((w) => w.isNotEmpty)) {
      final joined = line.isEmpty ? word : '$line $word';
      if (_width(joined, bold) <= room) {
        line = joined;
        continue;
      }
      if (line.isNotEmpty) out.add(line);
      while (_width(word, bold) > room && word.length > 1) {
        var cut = word.length - 1;
        while (cut > 1 && _width(word.substring(0, cut), bold) > room) {
          cut--;
        }
        out.add(word.substring(0, cut));
        word = word.substring(cut);
      }
      line = word;
    }
    out.add(line);
  }
  return out;
}
