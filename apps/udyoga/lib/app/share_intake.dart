import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../ui/social_check_page.dart';

/// Something shared to Udyoga from another app (Android's share sheet):
/// words or a link, and screenshots copied to this app's cache.
class SharedItem {
  const SharedItem({this.text = '', this.images = const []});
  final String text;
  final List<String> images;

  bool get isEmpty => text.trim().isEmpty && images.isEmpty;

  static SharedItem? fromPlatform(Object? v) {
    if (v is! Map) return null;
    final subject = v['subject'] is String ? v['subject'] as String : '';
    final text = v['text'] is String ? v['text'] as String : '';
    final item = SharedItem(
      // Some apps put the post's title in the subject and repeat it.
      text: subject.trim().isEmpty || text.contains(subject) ? text : '$subject\n$text',
      images: [
        if (v['images'] case final List<Object?> l)
          for (final p in l)
            if (p is String && p.isNotEmpty) p,
      ],
    );
    return item.isEmpty ? null : item;
  }
}

/// Opens the social advert check for each advert shared to Udyoga
/// (MainActivity.kt answers on this channel). Android only.
class ShareHandler extends StatefulWidget {
  const ShareHandler({super.key, required this.child});
  final Widget child;

  static const channel = MethodChannel('dev.brahma.udyoga/share');

  @override
  State<ShareHandler> createState() => _ShareHandlerState();
}

class _ShareHandlerState extends State<ShareHandler> {
  @override
  void initState() {
    super.initState();
    if (!Platform.isAndroid) return;
    ShareHandler.channel.setMethodCallHandler((call) async {
      if (call.method == 'share') _open(SharedItem.fromPlatform(call.arguments));
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        _open(SharedItem.fromPlatform(await ShareHandler.channel.invokeMethod<Object?>('takeShare')));
      } on PlatformException {
        // Nothing shared.
      } on MissingPluginException {
        // Not on this platform.
      }
    });
  }

  @override
  void dispose() {
    if (Platform.isAndroid) ShareHandler.channel.setMethodCallHandler(null);
    super.dispose();
  }

  void _open(SharedItem? item) {
    if (item == null || !mounted) return;
    unawaited(
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SocialCheckPage(text: item.text, images: item.images),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
