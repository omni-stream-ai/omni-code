import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as paths;
import 'package:path_provider/path_provider.dart';

import '../bridge_client.dart';
import 'agent_file_updates.dart';

String sessionFileExtension(String path) =>
    path.replaceAll('\\', '/').split('/').last.split('.').last.toLowerCase();
bool isHtmlFile(String path) =>
    {'html', 'htm'}.contains(sessionFileExtension(path));
bool isMarkdownFile(String path) =>
    {'md', 'markdown', 'mdown'}.contains(sessionFileExtension(path));
bool isPreviewTextFile(String path) =>
    isHtmlFile(path) ||
    isMarkdownFile(path) ||
    {
      'txt',
      'json',
      'yaml',
      'yml',
      'toml',
      'xml',
      'csv',
      'log',
      'dart',
      'rs',
      'py',
      'js',
      'mjs',
      'cjs',
      'ts',
      'tsx',
      'jsx',
      'css',
      'scss',
      'java',
      'kt',
      'swift',
      'go',
      'c',
      'cc',
      'cpp',
      'h',
      'hpp',
      'sh',
      'bash',
      'zsh',
      'fish',
      'sql',
      'ini',
      'conf',
      'env',
      'gradle',
      'cmake',
      'properties',
    }.contains(sessionFileExtension(path)) ||
    {'Dockerfile', 'Makefile', 'LICENSE', '.gitignore'}
        .contains(path.split('/').last);

String sessionFileMime(String path) => switch (sessionFileExtension(path)) {
      'html' || 'htm' => 'text/html; charset=utf-8',
      'css' => 'text/css',
      'js' || 'mjs' => 'application/javascript',
      'json' => 'application/json',
      'png' => 'image/png',
      'jpg' || 'jpeg' => 'image/jpeg',
      'pdf' => 'application/pdf',
      'svg' => 'image/svg+xml',
      'webp' => 'image/webp',
      'gif' => 'image/gif',
      'ico' => 'image/x-icon',
      'woff' => 'font/woff',
      'woff2' => 'font/woff2',
      'ttf' => 'font/ttf',
      'apk' => 'application/vnd.android.package-archive',
      _ => isPreviewTextFile(path) ? 'text/plain' : 'application/octet-stream',
    };

Future<String?> saveSessionFile(
  String fileName,
  String mime, {
  required Future<void> Function(String path) write,
  required Future<Uint8List> Function() read,
}) async {
  final leaf = fileName.replaceAll('\\', '/').split('/').last;
  final name =
      leaf.isEmpty || leaf == '.' || leaf == '..' ? 'attachment' : leaf;
  if (kIsWeb) {
    final bytes = await read();
    await XFile.fromData(bytes, name: name, mimeType: mime).saveTo(name);
    return null;
  }
  if (Platform.isAndroid) {
    final directory =
        await (await getTemporaryDirectory()).createTemp('omni-download-');
    try {
      final path = '${directory.path}/$name';
      await write(path);
      await const MethodChannel('omni_code/app_update')
          .invokeMethod<String>('saveDocument', {
        'path': path,
        'name': name,
        'mime': mime,
      });
    } finally {
      await directory.delete(recursive: true);
    }
    return null;
  }
  if (Platform.isIOS) {
    final directory = await getApplicationDocumentsDirectory();
    var target = '${directory.path}/$name';
    var number = 1;
    while (await File(target).exists()) {
      target = '${directory.path}/${number++}-$name';
    }
    await write(target);
    return target;
  }
  final target = (await getSaveLocation(suggestedName: name))?.path;
  if (target != null) await write(target);
  return target;
}

class SessionFileAccess {
  SessionFileAccess(
      {required File file,
      required BridgeClient client,
      String? sessionId,
      String? projectId,
      String? rootPath,
      bool absoluteCitation = false})
      : this.fromPath(
            path: file.path,
            client: client,
            sessionId: sessionId,
            projectId: projectId,
            rootPath: rootPath,
            absoluteCitation: absoluteCitation);

  SessionFileAccess.fromPath(
      {required this.path,
      required this.client,
      this.sessionId,
      this.projectId,
      this.rootPath,
      this.absoluteCitation = false});

  final String path;
  late final File file = File(path);
  Uri get documentUri {
    if (!kIsWeb) return file.absolute.uri;
    final normal = path.replaceAll('\\', '/');
    return Uri(
            scheme: 'file', path: normal.startsWith('/') ? normal : '/$normal')
        .normalizePath();
  }

  String get displayPath {
    final normal = path.replaceAll('\\', '/');
    final root =
        rootPath?.replaceAll('\\', '/').replaceFirst(RegExp(r'/+$'), '');
    return root != null && normal.startsWith('$root/')
        ? normal.substring(root.length + 1)
        : normal;
  }

  ({String? relative, String? absolute}) pathsFromProject(String? projectRoot) {
    final absolute = BridgeClient.isAbsoluteFilePath(path);
    if (projectRoot == null || !BridgeClient.isAbsoluteFilePath(projectRoot)) {
      return absolute
          ? (relative: null, absolute: path)
          : (relative: path, absolute: null);
    }
    // Use the Bridge host's path style, even on web or a different client OS.
    final context =
        paths.posix.isAbsolute(projectRoot) ? paths.posix : paths.windows;
    if (!absolute) {
      return (relative: path, absolute: context.join(projectRoot, path));
    }
    if (context.isRelative(path) || context.isRootRelative(path)) {
      return (relative: null, absolute: path);
    }
    final relative = context.relative(path, from: projectRoot);
    return (
      relative: context.isRelative(relative) ? relative : null,
      absolute: path,
    );
  }

  late final Directory root =
      rootPath != null && file.absolute.path.startsWith('$rootPath/')
          ? Directory(rootPath!)
          : file.parent;
  final BridgeClient client;
  final String? sessionId, projectId, rootPath;
  final bool absoluteCitation;
  HttpServer? _server;
  Future<Uri>? _htmlUri;
  bool _closed = false;
  final String _token = List.generate(24,
          (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'))
      .join();

  bool isAffectedBy(AgentFileUpdate update) {
    final sameScope = (sessionId != null && sessionId == update.sessionId) ||
        (projectId != null && projectId == update.projectId);
    if ((sessionId != null || projectId != null) && !sameScope) return false;
    final paths = update.paths;
    if (paths == null) return sameScope;

    final target = _normalizePath(kIsWeb ? path : file.absolute.path);
    final projectRoot =
        rootPath ?? client.peekProject(update.projectId ?? '')?.rootPath;
    for (final path in paths) {
      if (BridgeClient.isAbsoluteFilePath(path)) {
        if (_normalizePath(path) == target) return true;
      } else if (projectRoot != null &&
          _normalizePath('$projectRoot/$path') == target) {
        return true;
      }
    }
    return false;
  }

  static String _normalizePath(String value) {
    final uri = Uri.tryParse(value);
    final path = uri?.scheme == 'file' ? uri!.path : value;
    return Uri(path: path.replaceAll('\\', '/')).normalizePath().path;
  }

  bool get _readsLocalFiles {
    if (kIsWeb || !BridgeClient.isAbsoluteFilePath(path)) return false;
    if (!absoluteCitation && sessionId == null && projectId == null)
      return true;
    final host = Uri.tryParse(client.baseUrl)?.host;
    return host != null &&
        (host == 'localhost' ||
            InternetAddress.tryParse(host)?.isLoopback == true);
  }

  Future<Map<String, dynamic>> info() async {
    if (_readsLocalFiles && await file.exists()) {
      final stat = await file.stat();
      return {
        'name': file.uri.pathSegments.last,
        'path': file.path,
        'size': stat.size,
        'modified': stat.modified.toIso8601String(),
        'content_type': sessionFileMime(file.path)
      };
    }
    return client.fileInfo(path,
        sessionId: absoluteCitation ? null : sessionId,
        projectId: absoluteCitation || sessionId != null ? null : projectId);
  }

  Future<Stream<List<int>>> open([File? target]) async {
    final source = target?.path ?? path;
    if (_readsLocalFiles && await File(source).exists()) {
      return File(source).openRead();
    }
    // Only the file the user clicked uses Bridge's absolute-path access.
    final useScope =
        !absoluteCitation || _normalizePath(source) != _normalizePath(path);
    return (await client.openFileStream(source,
            sessionId: useScope ? sessionId : null,
            projectId: useScope && sessionId == null ? projectId : null))
        .stream;
  }

  Future<String> text() async {
    final bytes = <int>[];
    await for (final chunk in await open()) {
      bytes.addAll(chunk);
      if (bytes.length > 2 * 1024 * 1024) {
        throw const FormatException('File is too large for source preview');
      }
    }
    if (bytes.contains(0)) throw const FormatException('Binary file');
    return utf8.decode(bytes, allowMalformed: true);
  }

  Future<void> writeText(String value) async {
    final bytes = Uint8List.fromList(utf8.encode(value));
    if (_readsLocalFiles) {
      await file.writeAsBytes(bytes, flush: true);
      return;
    }
    await client.writeFile(
      path,
      bytes,
      sessionId: absoluteCitation ? null : sessionId,
      projectId: absoluteCitation || sessionId != null ? null : projectId,
    );
  }

  Future<void> saveTo(String path) async {
    if (_readsLocalFiles &&
        File(path).absolute.path == file.absolute.path &&
        await file.exists()) {
      return;
    }
    await (await open()).pipe(File(path).openWrite());
  }

  // A private, per-preview loopback origin serves HTML and relative assets.
  // Bridge credentials remain in Dart and are never sent into the WebView.
  Future<Uri> htmlUrl() => _htmlUri ??= _startHtmlServer();
  Future<Uri> _startHtmlServer() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    if (_closed) {
      await server.close(force: true);
      throw StateError('Preview closed');
    }
    _server = server;
    server.listen((request) async {
      try {
        if (!{'GET', 'HEAD'}.contains(request.method) ||
            !request.uri.path.startsWith('/$_token/')) {
          request.response.statusCode = HttpStatus.forbidden;
          return;
        }
        final relative = request.uri.path.substring(_token.length + 2);
        final resolved = root.absolute.uri.resolveUri(Uri(path: relative));
        if (!resolved.path.startsWith(root.absolute.uri.path)) {
          request.response.statusCode = HttpStatus.forbidden;
          return;
        }
        final target = File.fromUri(resolved);
        if (_readsLocalFiles && await target.exists()) {
          final realRoot = await root.resolveSymbolicLinks();
          final realFile = await target.resolveSymbolicLinks();
          if (!realFile.startsWith('$realRoot${Platform.pathSeparator}')) {
            request.response.statusCode = HttpStatus.forbidden;
            return;
          }
        }
        request.response.headers
            .set(HttpHeaders.contentTypeHeader, sessionFileMime(target.path));
        request.response.headers
            .set(HttpHeaders.cacheControlHeader, 'no-store');
        if (request.method == 'GET') {
          await request.response.addStream(await open(target));
        }
      } catch (_) {
        request.response.statusCode = HttpStatus.notFound;
      } finally {
        await request.response.close();
      }
    });
    final relative = file.absolute.path
        .substring(root.absolute.path.length)
        .replaceFirst(RegExp(r'^/'), '');
    return Uri(
        scheme: 'http',
        host: '127.0.0.1',
        port: server.port,
        path: '/$_token/$relative');
  }

  File? fileForPreviewUrl(Uri uri) {
    final server = _server;
    if (server == null ||
        uri.host != '127.0.0.1' ||
        uri.port != server.port ||
        !uri.path.startsWith('/$_token/')) {
      return null;
    }
    final resolved = root.absolute.uri
        .resolveUri(Uri(path: uri.path.substring(_token.length + 2)));
    if (!resolved.path.startsWith(root.absolute.uri.path)) return null;
    return File.fromUri(resolved);
  }

  Future<void> close() async {
    _closed = true;
    await _server?.close(force: true);
  }
}
