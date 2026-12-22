/// Screen capture on Windows through user32, gdi32 and dwmapi.
library;

import 'dart:ffi';
import 'dart:io' show pid;
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'capture.dart';
import 'picture.dart';

class WindowsScreenCapture implements ScreenCapture {
  /// The parameters stand in for the real thing in tests.
  WindowsScreenCapture({SightCaptureLimit? limit, this._list = _windows, this._take = _capture})
    : limit = limit ?? _shared;

  /// One for the whole app, as a stuck window is stuck for all of it.
  static final _shared = SightCaptureLimit(const Duration(seconds: 10));
  final SightCaptureLimit limit;
  final Future<List<SightWindow>> Function() _list;
  final Future<SightFrame> Function(SightTarget) _take;

  @override
  String? get unsupported => null;
  @override
  bool get listsWindows => true;

  @override
  Future<List<SightWindow>> windows() => limit.run(_list);

  @override
  Future<SightFrame> capture(SightTarget target) => limit.run(() => _take(target));

  // In their own isolate: another program's window can be slow to draw itself,
  // and this app's clicks must not wait for it.
  static Future<List<SightWindow>> _windows() {
    final own = pid;
    return Isolate.run(() => _Win().windows(own));
  }

  static Future<SightFrame> _capture(SightTarget target) => Isolate.run(
    () => switch (target) {
      SightWindow() => _Win().window(target),
      SightScreenArea(:final area) => _Win().screen(area),
    },
  );
}

/// Turns what GDI drew into a picture: it leaves the fourth byte at 0, which
/// would read as see-through.
SightFrame sightFrameFromGdi(Uint8List bgrx, int width, int height) {
  final out = Uint8List.fromList(bgrx);
  for (var i = 3; i < out.length; i += 4) {
    out[i] = 255;
  }
  return SightFrame(width, height, out, bgra: true);
}

final class _Rect extends Struct {
  @Int32()
  external int left;
  @Int32()
  external int top;
  @Int32()
  external int right;
  @Int32()
  external int bottom;
}

/// BITMAPINFOHEADER; without a palette it stands for BITMAPINFO.
final class _BitmapInfo extends Struct {
  @Uint32()
  external int size;
  @Int32()
  external int width;
  @Int32()
  external int height;
  @Uint16()
  external int planes;
  @Uint16()
  external int bitCount;
  @Uint32()
  external int compression;
  @Uint32()
  external int sizeImage;
  @Int32()
  external int xPerMeter;
  @Int32()
  external int yPerMeter;
  @Uint32()
  external int used;
  @Uint32()
  external int important;
}

const _maxPixels = 100 * 1000 * 1000;

class _Win {
  static final _user = DynamicLibrary.open('user32.dll');
  static final _gdi = DynamicLibrary.open('gdi32.dll');
  static final _dwm = DynamicLibrary.open('dwmapi.dll');

  final _enumWindows = _user
      .lookupFunction<
        Int32 Function(Pointer<NativeFunction<Int32 Function(IntPtr, IntPtr)>>, IntPtr),
        int Function(Pointer<NativeFunction<Int32 Function(IntPtr, IntPtr)>>, int)
      >('EnumWindows');
  final _isWindow = _user.lookupFunction<Int32 Function(IntPtr), int Function(int)>('IsWindow');
  final _isVisible = _user.lookupFunction<Int32 Function(IntPtr), int Function(int)>('IsWindowVisible');
  final _isIconic = _user.lookupFunction<Int32 Function(IntPtr), int Function(int)>('IsIconic');
  final _isHung = _user.lookupFunction<Int32 Function(IntPtr), int Function(int)>('IsHungAppWindow');
  final _titleOf = _user
      .lookupFunction<Int32 Function(IntPtr, Pointer<Utf16>, Int32), int Function(int, Pointer<Utf16>, int)>(
        'GetWindowTextW',
      );
  final _exStyle = _user.lookupFunction<IntPtr Function(IntPtr, Int32), int Function(int, int)>(
    'GetWindowLongPtrW',
  );
  final _threadProcess = _user
      .lookupFunction<Uint32 Function(IntPtr, Pointer<Uint32>), int Function(int, Pointer<Uint32>)>(
        'GetWindowThreadProcessId',
      );
  final _windowRect = _user
      .lookupFunction<Int32 Function(IntPtr, Pointer<_Rect>), int Function(int, Pointer<_Rect>)>(
        'GetWindowRect',
      );
  final _metric = _user.lookupFunction<Int32 Function(Int32), int Function(int)>('GetSystemMetrics');
  final _getDc = _user.lookupFunction<IntPtr Function(IntPtr), int Function(int)>('GetDC');
  final _releaseDc = _user.lookupFunction<Int32 Function(IntPtr, IntPtr), int Function(int, int)>(
    'ReleaseDC',
  );
  final _printWindow = _user
      .lookupFunction<Int32 Function(IntPtr, IntPtr, Uint32), int Function(int, int, int)>('PrintWindow');
  final _compatibleDc = _gdi.lookupFunction<IntPtr Function(IntPtr), int Function(int)>('CreateCompatibleDC');
  final _dibSection = _gdi
      .lookupFunction<
        IntPtr Function(IntPtr, Pointer<_BitmapInfo>, Uint32, Pointer<Pointer<Uint8>>, IntPtr, Uint32),
        int Function(int, Pointer<_BitmapInfo>, int, Pointer<Pointer<Uint8>>, int, int)
      >('CreateDIBSection');
  final _select = _gdi.lookupFunction<IntPtr Function(IntPtr, IntPtr), int Function(int, int)>(
    'SelectObject',
  );
  final _bitBlt = _gdi
      .lookupFunction<
        Int32 Function(IntPtr, Int32, Int32, Int32, Int32, IntPtr, Int32, Int32, Uint32),
        int Function(int, int, int, int, int, int, int, int, int)
      >('BitBlt');
  final _flush = _gdi.lookupFunction<Int32 Function(), int Function()>('GdiFlush');
  final _deleteObject = _gdi.lookupFunction<Int32 Function(IntPtr), int Function(int)>('DeleteObject');
  final _deleteDc = _gdi.lookupFunction<Int32 Function(IntPtr), int Function(int)>('DeleteDC');
  final _dwmGet = _dwm
      .lookupFunction<
        Int32 Function(IntPtr, Uint32, Pointer<Void>, Uint32),
        int Function(int, int, Pointer<Void>, int)
      >('DwmGetWindowAttribute');

  static const _exStyleIndex = -20, _toolWindow = 0x80;
  static const _frameBounds = 9, _cloaked = 14;

  List<SightWindow> windows(int ownProcess) => using((arena) {
    final found = <SightWindow>[];
    final title = arena<Uint16>(512).cast<Utf16>();
    final flag = arena<Uint32>();
    int each(int w, int _) {
      if (_isVisible(w) == 0 || _isIconic(w) != 0) return 1;
      if (_exStyle(w, _exStyleIndex) & _toolWindow != 0) return 1;
      // Hidden by Windows itself: another desktop, or a sleeping store app.
      flag.value = 0;
      if (_dwmGet(w, _cloaked, flag.cast(), 4) == 0 && flag.value != 0) return 1;
      final process = _processOf(w, flag);
      if (process == 0 || process == ownProcess) return 1;
      final length = _titleOf(w, title, 512);
      if (length <= 0) return 1;
      final name = title.toDartString(length: length).trim();
      if (name.isEmpty || name == 'Program Manager') return 1;
      found.add(SightWindow(id: w, title: name, processId: process));
      return 1;
    }

    final callback = NativeCallable<Int32 Function(IntPtr, IntPtr)>.isolateLocal(each, exceptionalReturn: 1);
    try {
      _enumWindows(callback.nativeFunction, 0);
    } finally {
      callback.close();
    }
    return found;
  });

  int _processOf(int window, Pointer<Uint32> room) {
    room.value = 0;
    _threadProcess(window, room);
    return room.value;
  }

  void _check(SightWindow target, Pointer<Uint32> room) {
    if (_isWindow(target.id) == 0 || _processOf(target.id, room) != target.processId) {
      throw SightGoneException();
    }
  }

  SightFrame window(SightWindow target) => using((arena) {
    final room = arena<Uint32>();
    _check(target, room);
    if (_isIconic(target.id) != 0) {
      throw SightException('That window is minimised. Open it again to read it.');
    }
    if (_isHung(target.id) != 0) throw SightException('That window is not responding.');
    final outer = arena<_Rect>(), inner = arena<_Rect>();
    if (_windowRect(target.id, outer) == 0) throw SightGoneException();
    final o = outer.ref;
    final whole = _draw(o.right - o.left, o.bottom - o.top, (dc) {
      // 2: let the desktop compositor draw it, so apps drawn by the graphics
      // card come out too, even behind other windows.
      return _printWindow(target.id, dc, 2) != 0;
    });
    // It may have closed, and its number gone to another, while drawing.
    _check(target, room);
    var frame = refuseBlackSight(whole);
    // The window's rectangle has an invisible border for resizing.
    if (_dwmGet(target.id, _frameBounds, inner.cast(), sizeOf<_Rect>()) == 0) {
      final i = inner.ref;
      final seen = SightArea(
        i.left - o.left,
        i.top - o.top,
        i.right - i.left,
        i.bottom - i.top,
      ).within(SightArea(0, 0, whole.width, whole.height));
      if (!seen.isEmpty) frame = whole.cropped(seen);
    }
    return target.part == null ? frame : frame.cropped(target.part!);
  });

  SightFrame screen(SightArea? area) {
    // The rectangle around all screens.
    final all = SightArea(_metric(76), _metric(77), _metric(78), _metric(79));
    final a = (area ?? all).within(all);
    if (a.isEmpty) throw SightException('That area is outside the screen.');
    final from = _getDc(0);
    if (from == 0) throw SightException('Windows did not allow reading the screen.');
    try {
      // SRCCOPY with CAPTUREBLT, which takes in see-through windows.
      final frame = _draw(
        a.width,
        a.height,
        (dc) => _bitBlt(dc, 0, 0, a.width, a.height, from, a.left, a.top, 0x40CC0020) != 0,
      );
      // A named area may simply be black.
      return area == null ? refuseBlackSight(frame) : frame;
    } finally {
      _releaseDc(0, from);
    }
  }

  /// A [width] by [height] picture of what [paint] draws.
  SightFrame _draw(int width, int height, bool Function(int dc) paint) => using((arena) {
    if (width <= 0 || height <= 0) throw SightException('That window has nothing to show.');
    if (width * height > _maxPixels) throw SightException('That window is too large to read.');
    final info = arena<_BitmapInfo>();
    info.ref
      ..size = sizeOf<_BitmapInfo>()
      ..width = width
      ..height =
          -height // rows top to bottom
      ..planes = 1
      ..bitCount = 32;
    final bits = arena<Pointer<Uint8>>();
    final dc = _compatibleDc(0);
    if (dc == 0) throw SightException('Windows could not make room for the picture.');
    var bitmap = 0, before = 0;
    try {
      bitmap = _dibSection(dc, info, 0, bits, 0, 0);
      if (bitmap == 0 || bits.value == nullptr) {
        throw SightException('Windows could not make room for the picture.');
      }
      before = _select(dc, bitmap);
      if (!paint(dc)) throw SightException('Windows could not read that window.');
      _flush();
      return sightFrameFromGdi(bits.value.asTypedList(width * height * 4), width, height);
    } finally {
      if (before != 0) _select(dc, before);
      if (bitmap != 0) _deleteObject(bitmap);
      _deleteDc(dc);
    }
  });
}
