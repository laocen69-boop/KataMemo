import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

import '../native_channel.dart';
import '../platform/io_shim.dart' show pickWebFileToMemory;

class DictPickException implements Exception {
  const DictPickException(this.message);

  final String message;

  @override
  String toString() => message;
}

Future<String?> pickDictFilePath() async {
  if (kIsWeb) {
    try {
      return await pickWebFileToMemory(accept: '.csv,.tsv,.txt,.json');
    } catch (_) {
      throw const DictPickException('打不开文件选择器');
    }
  }
  try {
    return await kNativeChannel.invokeMethod<String>('pickDict');
  } on PlatformException catch (e) {
    throw DictPickException(e.message ?? '打不开文件选择器');
  } on MissingPluginException {
    throw const DictPickException('当前平台暂不支持导入本地词典');
  }
}
