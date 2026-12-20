library;

import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';

export 'package:path_provider/path_provider.dart'
    show getApplicationDocumentsDirectory, getExternalStorageDirectory;

void ensureWebDatabaseFactory() {}

Future<bool> seedWebDatabaseFromAsset(
  String assetRelPath, {
  String? cacheBust,
  void Function(double progress)? onProgress,
}) async =>
    false;

Future<String?> loadWebTextAsset(
  String assetRelPath, {
  String? cacheBust,
}) async =>
    null;

Future<String?> loadWebGzipTextAsset(
  String assetRelPath, {
  String? cacheBust,
  bool persist = false,
}) async =>
    null;

Future<int> webAudioCachedShardCount() async => 0;

Future<void> clearWebAudioCache() async {}

Future<void> downloadWebAudioShards(
  int fromBucket,
  int toBucket, {
  int concurrency = 4,
  void Function(int done, int total)? onProgress,
  bool Function()? isCancelled,
}) async {}

bool openWebExternalUrl(String url, {bool popup = false}) => false;

Future<String?> pickWebFileToMemory({String accept = ''}) async => null;

Future<Uint8List?> fetchWebPackSlice(
        String packAsset, int offset, int length) async =>
    null;

Future<R> runCompute<R>(R Function() fn) => Isolate.run(fn);

Widget buildFileImage(
  File file, {
  double? width,
  double? height,
  BoxFit? fit,
  int? cacheWidth,
  bool gaplessPlayback = false,
  ImageErrorWidgetBuilder? errorBuilder,
}) =>
    Image.file(
      file,
      width: width,
      height: height,
      fit: fit,
      cacheWidth: cacheWidth,
      gaplessPlayback: gaplessPlayback,
      errorBuilder: errorBuilder,
    );
