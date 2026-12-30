import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:flutter_pecha/core/platform/web_files.dart';

/// Sending, sharing and shrinking files, on a phone and in a browser.
///
/// Browsers have no files. [WebFiles] stands in for them, so that `File` works
/// for a picked photo; these are the steps that hand a file to a package which
/// reads it by itself.

/// The file at [path], ready to upload. Use this, not `MultipartFile.fromFile`,
/// which a browser refuses.
Future<MultipartFile> uploadFile(
  String path, {
  String? filename,
  DioMediaType? contentType,
}) async {
  if (!kIsWeb) {
    return MultipartFile.fromFile(
      path,
      filename: filename,
      contentType: contentType,
    );
  }
  final bytes = await File(path).readAsBytes();
  return MultipartFile.fromBytes(
    bytes,
    filename: nameWithExtension(filename ?? path.split('/').last, bytes),
    contentType: contentType,
  );
}

/// The file at [path], for the share sheet.
Future<XFile> shareFile(String path) async {
  if (!kIsWeb) return XFile(path);
  final bytes = await File(path).readAsBytes();
  final name = nameWithExtension(path.split('/').last, bytes);
  return XFile.fromData(
    bytes,
    name: name,
    mimeType: 'image/${imageKind(bytes) ?? 'png'}',
  );
}

/// `FlutterImageCompress.compressAndGetFile`, which a browser does not have.
/// There the photo stays as the picker gave it: already made smaller, and
/// turned the right way up by the browser.
Future<XFile?> compressToFile(
  String source,
  String target, {
  int minWidth = 1920,
  int minHeight = 1080,
  int quality = 95,
  bool autoCorrectionAngle = true,
  bool keepExif = false,
  CompressFormat format = CompressFormat.jpeg,
}) async {
  if (!kIsWeb) {
    return FlutterImageCompress.compressAndGetFile(
      source,
      target,
      minWidth: minWidth,
      minHeight: minHeight,
      quality: quality,
      autoCorrectionAngle: autoCorrectionAngle,
      keepExif: keepExif,
      format: format,
    );
  }
  final bytes = await File(source).readAsBytes();
  await File(target).writeAsBytes(bytes);
  return XFile(target);
}

/// [name], with the ending its content calls for when it has none: a photo
/// picked in a browser is named by an ID only.
@visibleForTesting
String nameWithExtension(String name, Uint8List bytes) {
  if (name.contains('.')) return name;
  final kind = imageKind(bytes);
  return kind == null ? name : '$name.${kind == 'jpeg' ? 'jpg' : kind}';
}

/// `jpeg`, `png`, `gif` or `webp` by the first bytes, or null.
@visibleForTesting
String? imageKind(Uint8List b) {
  bool at(int start, List<int> want) {
    if (b.length < start + want.length) return false;
    for (var i = 0; i < want.length; i++) {
      if (b[start + i] != want[i]) return false;
    }
    return true;
  }

  if (at(0, [0xFF, 0xD8, 0xFF])) return 'jpeg';
  if (at(0, [0x89, 0x50, 0x4E, 0x47])) return 'png';
  if (at(0, [0x47, 0x49, 0x46])) return 'gif';
  if (at(0, [0x52, 0x49, 0x46, 0x46]) && at(8, [0x57, 0x45, 0x42, 0x50])) {
    return 'webp';
  }
  return null;
}
