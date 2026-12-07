import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/generated/app_localizations.dart';
import '../bridge_client.dart';
import '../l10n/app_locale.dart';
import '../message_file_citation.dart';
import '../services/session_file_access.dart';
import '../services/session_preview_destination.dart';
import '../settings/app_settings.dart';
import '../theme/app_theme.dart';
import 'desktop_window_appearance.dart';
import 'session_file_preview.dart';

class SessionPreviewWindow extends StatelessWidget {
  const SessionPreviewWindow({super.key, required this.destination});

  final SessionPreviewDestination destination;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: appSettingsController,
        builder: (context, _) {
          final settings = appSettingsController.settings;
          final fileName =
              destination.path.replaceAll('\\', '/').split('/').last;
          return MaterialApp(
            title: fileName,
            debugShowCheckedModeBanner: false,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: localeFromSetting(settings.appLanguage),
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: switch (settings.themeMode) {
              AppThemeModeSetting.system => ThemeMode.system,
              AppThemeModeSetting.light => ThemeMode.light,
              AppThemeModeSetting.dark => ThemeMode.dark,
            },
            builder: (context, child) =>
                DesktopWindowAppearance(documentTitle: fileName, child: child!),
            home: _WindowDocument(destination: destination),
          );
        },
      );
}

class _WindowDocument extends StatefulWidget {
  const _WindowDocument({required this.destination});

  final SessionPreviewDestination destination;

  @override
  State<_WindowDocument> createState() => _WindowDocumentState();
}

class _WindowDocumentState extends State<_WindowDocument> {
  late final _root = _projectRoot();
  StreamSubscription<Map<String, dynamic>>? _subscription;

  @override
  void initState() {
    super.initState();
    unawaited(_listenForChanges());
  }

  Future<void> _listenForChanges() async {
    try {
      final id = widget.destination.sessionId;
      final state = await bridgeClient.getDomainSessionState(id, limit: 1);
      if (!mounted) return;
      _subscription = bridgeClient
          .subscribeToDomainSessionEvents(id, after: state.cursor)
          .listen(bridgeClient.reportAgentFileUpdate, onError: (Object _) {});
    } catch (_) {
      // The standalone preview can still refresh files directly.
    }
  }

  Future<String?> _projectRoot() async {
    final id = widget.destination.projectId;
    try {
      return bridgeClient.peekProject(id)?.rootPath ??
          (await bridgeClient.getProject(id)).rootPath;
    } catch (_) {
      return null;
    }
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
          body: FutureBuilder<String?>(
        future: _root,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final destination = widget.destination;
          final root = snapshot.data;
          final path =
              root == null || BridgeClient.isAbsoluteFilePath(destination.path)
                  ? destination.path
                  : '$root/${destination.path}';
          final access = SessionFileAccess.fromPath(
              path: path,
              rootPath: root,
              client: bridgeClient,
              sessionId: destination.sessionId,
              projectId: destination.projectId,
              absoluteCitation: destination.absoluteCitation);
          return _StandaloneDocument(access: access, destination: destination);
        },
      ));
}

class _StandaloneDocument extends StatefulWidget {
  const _StandaloneDocument({required this.access, required this.destination});
  final SessionFileAccess access;
  final SessionPreviewDestination destination;

  @override
  State<_StandaloneDocument> createState() => _StandaloneDocumentState();
}

class _StandaloneDocumentState extends State<_StandaloneDocument> {
  late final SessionFileAccess _access = widget.access;

  void _openLink(String href) {
    final citation = CodexFileCitationSyntax.pathFromLink(href);
    final link = Uri.tryParse(href);
    if (link == null) return;
    final uri = _access.documentUri.resolveUri(link);
    if (citation != null || uri.scheme == 'file') {
      final path = citation ??
          Uri(scheme: 'file', host: uri.host, path: uri.path)
              .toFilePath(windows: RegExp(r'^/[A-Za-z]:/').hasMatch(uri.path));
      final destination = SessionPreviewDestination(
          path: path,
          sessionId: widget.destination.sessionId,
          projectId: widget.destination.projectId,
          fragment: uri.fragment,
          absoluteCitation: citation != null);
      Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => Scaffold(
              body: _StandaloneDocument(
                  destination: destination,
                  access: SessionFileAccess.fromPath(
                      path: path,
                      client: _access.client,
                      rootPath: _access.rootPath,
                      projectId: destination.projectId,
                      sessionId: destination.sessionId,
                      absoluteCitation: destination.absoluteCitation)))));
    } else if (const {'https', 'http', 'mailto'}.contains(uri.scheme)) {
      unawaited(launchUrl(uri));
    }
  }

  @override
  Widget build(BuildContext context) => SessionFilePreview(
        standalone: true,
        access: _access,
        onOpenLink: _openLink,
        initialFragment: widget.destination.fragment,
        initialSource: widget.destination.source,
        initialScrollOffset: widget.destination.scrollOffset,
        onBack: Navigator.of(context).canPop()
            ? () => Navigator.of(context).pop()
            : null,
      );
}
