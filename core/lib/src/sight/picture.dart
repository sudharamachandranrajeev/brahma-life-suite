/// Pictures in memory: what the text readers, the AI and the watcher work on.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../app/providers.dart' show UserFacingError;

/// Something went wrong with reading, seeing or capturing, in words fit to
/// show the user.
class SightException implements Exception, UserFacingError {
  SightException(this.message);
  @override
  final String message;
  @override
  String toString() => message;
}

/// This device cannot do it at all; the message says what to do about it.
/// Trying again changes nothing.
class SightUnavailableException extends SightException {
  SightUnavailableException(super.message);
}

/// A rectangle in whole pixels.
class SightArea {
  const SightArea(this.left, this.top, this.width, this.height);
  final int left, top, width, height;

  int get right => left + width;
  int get bottom => top + height;
  bool get isEmpty => width <= 0 || height <= 0;

  /// The part of this that lies inside [other].
  SightArea within(SightArea other) {
    final l = math.max(left, other.left), t = math.max(top, other.top);
    return SightArea(l, t, math.min(right, other.right) - l, math.min(bottom, other.bottom) - t);
  }

  @override
  bool operator ==(Object other) =>
      other is SightArea &&
      other.left == left &&
      other.top == top &&
      other.width == width &&
      other.height == height;
  @override
  int get hashCode => Object.hash(left, top, width, height);
  @override
  String toString() => '$left,$top ${width}x$height';
}

/// Longest side a picture is read at: enough for small print, small enough
/// for every text reader's limits.
const maxSightSide = 4000;

/// The largest pictures taken in, so one cannot use up the memory.
class SightLimits {
  const SightLimits({required this.bytes, required this.pixels, required this.side});
  static const desktop = SightLimits(bytes: 60 * 1024 * 1024, pixels: 120 * 1000 * 1000, side: maxSightSide);

  /// Phones have less to spare. Their 50-megapixel photos still fit.
  static const phone = SightLimits(bytes: 30 * 1024 * 1024, pixels: 52 * 1000 * 1000, side: 3000);
  static SightLimits get here => Platform.isAndroid ? phone : desktop;

  /// Of the file, and of the picture it unpacks to.
  final int bytes, pixels;

  /// The longest side worked with; larger pictures are shrunk to it.
  final int side;
}

/// A colour picture: four bytes per pixel, rows top to bottom.
class SightFrame {
  SightFrame(this.width, this.height, this.pixels, {this.bgra = false}) {
    if (width <= 0 || height <= 0 || pixels.length != width * height * 4) {
      throw ArgumentError('A ${width}x$height picture needs ${width * height * 4} bytes');
    }
  }
  final int width, height;
  final Uint8List pixels;

  /// Blue first (Windows captures) instead of red first.
  final bool bgra;

  SightGray toGray() {
    final out = Uint8List(width * height);
    final (r, b) = bgra ? (2, 0) : (0, 2);
    for (var i = 0, j = 0; i < out.length; i++, j += 4) {
      out[i] = (pixels[j + r] * 77 + pixels[j + 1] * 150 + pixels[j + b] * 29) >> 8;
    }
    return SightGray(width, height, out);
  }

  /// Only the part inside [area] (cut to the picture's edges).
  SightFrame cropped(SightArea area) {
    final a = area.within(SightArea(0, 0, width, height));
    if (a.isEmpty) throw SightException('That area is outside the picture.');
    if (a.width == width && a.height == height) return this;
    final out = Uint8List(a.width * a.height * 4);
    for (var y = 0; y < a.height; y++) {
      final from = ((a.top + y) * width + a.left) * 4;
      out.setRange(y * a.width * 4, (y + 1) * a.width * 4, pixels, from);
    }
    return SightFrame(a.width, a.height, out, bgra: bgra);
  }

  /// Whether every pixel is black, as Windows gives for windows that forbid
  /// pictures of themselves.
  bool get isBlack {
    for (var i = 0; i < pixels.length; i += 4) {
      if (pixels[i] | pixels[i + 1] | pixels[i + 2] != 0) return false;
    }
    return true;
  }

  /// This picture with its longest side at most [maxSide].
  Future<SightFrame> shrunk(int maxSide) async {
    if (math.max(width, height) <= maxSide) return this;
    return _resized(maxSide, (image) async {
      final rgba = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      return SightFrame(
        image.width,
        image.height,
        rgba.buffer.asUint8List(rgba.offsetInBytes, rgba.lengthInBytes),
      );
    });
  }

  /// A PNG, its longest side at most [maxSide]. It is made from the pixels
  /// alone, so nothing a camera wrote into the file (place, time) is in it.
  Future<Uint8List> toPng({int? maxSide}) => _resized(maxSide, (image) async {
    final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
    return png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
  });

  Future<T> _resized<T>(int? maxSide, Future<T> Function(ui.Image image) use) async {
    final longest = math.max(width, height);
    final scale = maxSide == null || longest <= maxSide ? 1.0 : maxSide / longest;
    final buffer = await ui.ImmutableBuffer.fromUint8List(pixels);
    final descriptor = ui.ImageDescriptor.raw(
      buffer,
      width: width,
      height: height,
      pixelFormat: bgra ? ui.PixelFormat.bgra8888 : ui.PixelFormat.rgba8888,
    );
    ui.Codec? codec;
    ui.Image? image;
    try {
      codec = await descriptor.instantiateCodec(
        targetWidth: scale < 1 ? math.max(1, (width * scale).round()) : null,
        targetHeight: scale < 1 ? math.max(1, (height * scale).round()) : null,
      );
      image = (await codec.getNextFrame()).image;
      return await use(image);
    } finally {
      image?.dispose();
      codec?.dispose();
      descriptor.dispose();
      buffer.dispose();
    }
  }
}

/// A grayscale picture: one byte per pixel, rows top to bottom.
class SightGray {
  SightGray(this.width, this.height, this.pixels) : assert(pixels.length == width * height);
  final int width, height;
  final Uint8List pixels;

  /// An 8-bit palettised BMP (Windows' decoder reads it).
  Uint8List toBmp() {
    final stride = (width + 3) & ~3;
    const header = 14 + 40 + 256 * 4;
    final size = header + stride * height;
    final b = ByteData(size);
    b.setUint8(0, 0x42);
    b.setUint8(1, 0x4D);
    b.setUint32(2, size, Endian.little);
    b.setUint32(10, header, Endian.little);
    b.setUint32(14, 40, Endian.little);
    b.setInt32(18, width, Endian.little);
    b.setInt32(22, -height, Endian.little); // top-down rows
    b.setUint16(26, 1, Endian.little);
    b.setUint16(28, 8, Endian.little);
    b.setUint32(34, stride * height, Endian.little);
    b.setUint32(46, 256, Endian.little);
    for (var i = 0; i < 256; i++) {
      b.setUint32(54 + i * 4, i | i << 8 | i << 16, Endian.little);
    }
    final out = b.buffer.asUint8List();
    for (var y = 0; y < height; y++) {
      out.setRange(header + y * stride, header + y * stride + width, pixels, y * width);
    }
    return out;
  }

  /// A binary PGM (tesseract reads it from its input).
  Uint8List toPgm() {
    final head = ascii.encode('P5\n$width $height\n255\n');
    return Uint8List(head.length + pixels.length)
      ..setRange(0, head.length, head)
      ..setRange(head.length, head.length + pixels.length, pixels);
  }

  /// NV21 with neutral colour, which ML Kit takes as raw bytes.
  Uint8List toNv21() {
    final chroma = ((width + 1) ~/ 2) * ((height + 1) ~/ 2) * 2;
    return Uint8List(pixels.length + chroma)
      ..setRange(0, pixels.length, pixels)
      ..fillRange(pixels.length, pixels.length + chroma, 128);
  }
}

/// Decodes a JPEG, PNG, WebP or whatever else Flutter reads, shrunk to
/// [maxSide] (this device's usual limit when null) when it is larger.
Future<SightFrame> decodeSightPicture(Uint8List bytes, {int? maxSide, SightLimits? limits}) async {
  final most = limits ?? SightLimits.here;
  if (bytes.length > most.bytes) {
    throw SightException('That picture file is too large (over ${most.bytes >> 20} MB).');
  }
  ui.ImmutableBuffer? buffer;
  ui.ImageDescriptor? descriptor;
  ui.Codec? codec;
  ui.Image? image;
  try {
    buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    descriptor = await ui.ImageDescriptor.encoded(buffer);
    final (w, h) = (descriptor.width, descriptor.height);
    // A tiny file can claim a huge picture; refuse before making room for it.
    if (w * h > most.pixels) throw SightException('That picture is too large to read.');
    final scale = (maxSide ?? most.side) / math.max(w, h);
    codec = await descriptor.instantiateCodec(
      targetWidth: scale < 1 ? math.max(1, (w * scale).round()) : null,
      targetHeight: scale < 1 ? math.max(1, (h * scale).round()) : null,
    );
    image = (await codec.getNextFrame()).image;
    final rgba = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    return SightFrame(
      image.width,
      image.height,
      rgba!.buffer.asUint8List(rgba.offsetInBytes, rgba.lengthInBytes),
    );
  } on SightException {
    rethrow;
  } catch (_) {
    throw SightException('That picture could not be opened. Use a JPEG or PNG picture.');
  } finally {
    image?.dispose();
    codec?.dispose();
    descriptor?.dispose();
    buffer?.dispose();
  }
}
