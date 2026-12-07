library;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

import 'native_channel.dart';
import 'platform/io_shim.dart' show openWebExternalUrl;

Future<bool> openExternalUrl(String url, {bool popup = false}) async {
  final uri = Uri.tryParse(url);
  final isLocalHttp = uri != null &&
      uri.scheme == 'http' &&
      (uri.host == '127.0.0.1' || uri.host == 'localhost');
  if (!url.startsWith('https://') && !isLocalHttp) return false;
  if (kIsWeb) return openWebExternalUrl(url, popup: popup);
  try {
    return await kNativeChannel.invokeMethod<bool>('openUrl', {'url': url}) ?? false;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  }
}
