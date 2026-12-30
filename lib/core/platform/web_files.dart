import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart' show XFile;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

/// Makes `File` work in a browser for what the app does with it: a picked
/// photo or a recording (a `blob:` address) can be read, and a temporary file
/// can be written, read back and deleted. Nothing is kept after a reload.
///
/// Call once at start, in a browser only.
void installWebFiles() {
  IOOverrides.global = WebFiles();
  PathProviderPlatform.instance = _WebPaths();
}

final class WebFiles extends IOOverrides {
  final _written = <String, Uint8List>{};

  @override
  File createFile(String path) => _WebFile(path, _written);
}

/// A temporary folder in name only. The other folders stay missing, as they
/// are: features that keep files on the phone find none and go without.
class _WebPaths extends PathProviderPlatform {
  @override
  Future<String?> getTemporaryPath() async => '/tmp';
}

class _WebFile implements File {
  _WebFile(this.path, this._written);

  @override
  final String path;

  final Map<String, Uint8List> _written;

  bool get _isPicked => path.startsWith('blob:') || path.startsWith('data:');

  @override
  Future<Uint8List> readAsBytes() async {
    final written = _written[path];
    if (written != null) return written;
    if (_isPicked) return XFile(path).readAsBytes();
    throw PathNotFoundException(path, const OSError('No such file'));
  }

  @override
  Uint8List readAsBytesSync() =>
      _written[path] ??
      (throw PathNotFoundException(path, const OSError('No such file')));

  @override
  Future<String> readAsString({Encoding encoding = utf8}) async =>
      encoding.decode(await readAsBytes());

  @override
  Stream<Uint8List> openRead([int? start, int? end]) async* {
    final bytes = await readAsBytes();
    yield Uint8List.sublistView(bytes, start ?? 0, end ?? bytes.length);
  }

  @override
  Future<int> length() async => (await readAsBytes()).length;

  @override
  int lengthSync() => readAsBytesSync().length;

  @override
  Future<File> writeAsBytes(
    List<int> bytes, {
    FileMode mode = FileMode.write,
    bool flush = false,
  }) async {
    _written[path] = Uint8List.fromList(bytes);
    return this;
  }

  @override
  Future<bool> exists() async => existsSync();

  @override
  bool existsSync() => _isPicked || _written.containsKey(path);

  @override
  Future<FileSystemEntity> delete({bool recursive = false}) async {
    deleteSync();
    return this;
  }

  @override
  void deleteSync({bool recursive = false}) => _written.remove(path);

  @override
  Uri get uri => Uri.parse(path);

  @override
  File get absolute => this;

  @override
  bool get isAbsolute => true;

  @override
  String toString() => "File: '$path'";

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('${invocation.memberName} in a browser');
}
