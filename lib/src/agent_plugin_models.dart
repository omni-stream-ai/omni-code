enum PluginAgent {
  codex('Codex'),
  claude('Claude Code');

  const PluginAgent(this.label);
  final String label;
}

enum AgentPluginAction { install, enable, disable, update, uninstall }

class AgentPlugin {
  AgentPlugin.fromJson(Map<String, dynamic> json)
      : id = json['id'] as String,
        name = json['name'] as String,
        source = json['source'] as String,
        version = json['version'] as String?,
        scope = json['scope'] as String,
        installed = json['installed'] == true,
        enabled = json['enabled'] as bool?,
        canInstall = json['can_install'] == true,
        canToggle = json['can_toggle'] == true,
        canUpdate = json['can_update'] == true,
        canUninstall = json['can_uninstall'] == true;

  final String id;
  final String name;
  final String source;
  final String? version;
  final String scope;
  final bool installed;
  final bool? enabled;
  final bool canInstall;
  final bool canToggle;
  final bool canUpdate;
  final bool canUninstall;

  List<AgentPluginAction> get actions => [
        if (canToggle && enabled != null)
          enabled! ? AgentPluginAction.disable : AgentPluginAction.enable,
        if (canUpdate) AgentPluginAction.update,
        if (canUninstall) AgentPluginAction.uninstall,
      ];
}

class AgentPluginCatalog {
  AgentPluginCatalog.fromJson(Map<String, dynamic> json)
      : plugins = (json['plugins'] as List<dynamic>)
            .map((item) => AgentPlugin.fromJson(item as Map<String, dynamic>))
            .toList(growable: false),
        partial = json['partial'] == true;

  final List<AgentPlugin> plugins;
  final bool partial;
}
