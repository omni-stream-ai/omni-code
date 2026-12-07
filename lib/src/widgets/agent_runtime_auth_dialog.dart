import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../agent_runtime_plugin_models.dart';
import '../bridge_client.dart';
import '../l10n/app_locale.dart';
import 'workspace_agent_panel.dart' show agentText;

class AgentRuntimeAuthDialog extends StatefulWidget {
  const AgentRuntimeAuthDialog({
    super.key,
    required this.client,
    required this.plugin,
  });

  final BridgeClient client;
  final AgentRuntimePlugin plugin;

  @override
  State<AgentRuntimeAuthDialog> createState() => _AgentRuntimeAuthDialogState();
}

class _AgentRuntimeAuthDialogState extends State<AgentRuntimeAuthDialog> {
  AgentRuntimeAuthStatus? _status;
  AgentRuntimeLogin? _login;
  Timer? _poll;
  bool _busy = false;
  bool _codeCopied = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final status = await widget.client.getAgentRuntimeAuth(widget.plugin.id);
      if (!mounted) return;
      setState(() {
        _status = status;
        _login = status.pending ? status.login ?? _login : null;
        _error = null;
      });
      if (status.pending && _login != null) {
        _startPolling(_login!.intervalSeconds);
      } else {
        _poll?.cancel();
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    }
  }

  void _startPolling(int seconds) {
    _poll?.cancel();
    _poll = Timer.periodic(Duration(seconds: seconds.clamp(1, 15)), (_) {
      unawaited(_pollStatus());
    });
  }

  Future<void> _pollStatus() async {
    if (!mounted || _busy) return;
    try {
      final status = await widget.client.getAgentRuntimeAuth(widget.plugin.id);
      if (!mounted) return;
      if (status.authenticated) {
        _poll?.cancel();
        setState(() {
          _status = status;
          _login = null;
          _error = null;
        });
      } else if (status.pending) {
        setState(() => _status = status);
      } else if (_login != null) {
        _poll?.cancel();
        setState(() {
          _status = status;
          _login = null;
          _error = status.message ??
              agentText(
                  context, '登录已失效，请重新发起。', 'The login expired. Try again.');
        });
      }
    } catch (_) {
      // Polling is best-effort; the next tick retries.
    }
  }

  Future<void> _start() async {
    await _run(() async {
      final login = await widget.client.startAgentRuntimeAuth(widget.plugin.id);
      if (!mounted) return;
      setState(() {
        _login = login;
        _error = null;
      });
      _startPolling(login.intervalSeconds);
    });
  }

  Future<void> _cancel() async {
    final login = _login;
    await _run(() async {
      _poll?.cancel();
      if (login != null) {
        await widget.client.cancelAgentRuntimeAuth(
          widget.plugin.id,
          login.loginId,
        );
      }
      if (mounted) {
        setState(() => _login = null);
      }
      await _refresh();
    });
  }

  Future<void> _logout() async {
    await _run(() async {
      await widget.client.logoutAgentRuntimeAuth(widget.plugin.id);
      await _refresh();
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copyCode() async {
    final login = _login;
    if (login == null) return;
    await Clipboard.setData(ClipboardData(text: login.userCode));
    if (mounted) setState(() => _codeCopied = true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = _status;
    return AlertDialog(
      title: Text(agentText(context, '登录', 'Sign in')),
      scrollable: true,
      content: SizedBox(
        width: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (status?.authenticated == true) ...[
              Row(
                children: [
                  const Icon(Icons.check_circle_rounded, color: Colors.green),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      status!.accountLabel?.isNotEmpty == true
                          ? status.accountLabel!
                          : agentText(context, '已登录', 'Signed in'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: _busy ? null : _logout,
                child: Text(agentText(context, '退出登录', 'Sign out')),
              ),
            ] else if (_login != null) ...[
              Text(
                agentText(
                  context,
                  '在浏览器中打开下面的链接，并输入一次性代码。',
                  'Open the link below in a browser and enter the one-time code.',
                ),
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 12),
              if (_login!.verificationUrl.isNotEmpty)
                SelectableText(
                  _login!.verificationUrl,
                  key: const Key('agent-auth-verification-url'),
                  style: theme.textTheme.bodyMedium,
                ),
              const SizedBox(height: 12),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: SelectableText(
                          _login!.userCode,
                          key: const Key('agent-auth-user-code'),
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontFamily: 'monospace',
                            letterSpacing: 2,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: _codeCopied
                            ? agentText(context, '已复制', 'Copied')
                            : agentText(context, '复制代码', 'Copy code'),
                        onPressed: _copyCode,
                        icon: Icon(
                          _codeCopied
                              ? Icons.check_rounded
                              : Icons.content_copy_rounded,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (_busy) const LinearProgressIndicator(),
              const SizedBox(height: 8),
              OverflowBar(
                alignment: MainAxisAlignment.end,
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: _busy ? null : _cancel,
                    child: Text(context.l10n.cancel),
                  ),
                  FilledButton(
                    onPressed: _login!.verificationUrl.isEmpty
                        ? null
                        : () => launchUrl(
                              Uri.parse(_login!.verificationUrl),
                              mode: LaunchMode.externalApplication,
                            ),
                    child: Text(agentText(context, '打开链接', 'Open link')),
                  ),
                ],
              ),
            ] else ...[
              Text(
                agentText(
                  context,
                  'Codex 使用 ChatGPT 账号登录。登录凭据保存在运行 Bridge 的电脑上。',
                  'Codex signs in with a ChatGPT account. Credentials stay on the Bridge host.',
                ),
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              if (_busy) const LinearProgressIndicator(),
              FilledButton(
                key: const Key('agent-auth-start'),
                onPressed: _busy ? null : _start,
                child: Text(agentText(
                    context, '使用 ChatGPT 登录', 'Sign in with ChatGPT')),
              ),
            ],
            if (_error case final message?) ...[
              const SizedBox(height: 12),
              Text(message, style: TextStyle(color: theme.colorScheme.error)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: Text(context.l10n.close),
        ),
      ],
    );
  }
}
