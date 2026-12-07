class OmniPluginOverview {
  const OmniPluginOverview({this.title, required this.order});

  static const markdownOrder = 100;
  static const gitOrder = 200;
  static const workspaceAgentOrder = 300;
  static const defaultOrder = 150;
  static const maxOrder = 999;
  static const maxTitleLength = 80;

  final String? title;
  final int order;

  factory OmniPluginOverview.fromJson(Map<String, dynamic> json) =>
      OmniPluginOverview(
        title: json['title'] as String?,
        order: (json['order'] as num?)?.toInt() ?? defaultOrder,
      );

  Map<String, dynamic> toJson() => {'title': title, 'order': order};
}

class OmniPlugin {
  const OmniPlugin({
    required this.id,
    required this.name,
    required this.description,
    required this.installed,
    required this.enabled,
    required this.overview,
    required this.defaultOverviewTitle,
    required this.previewExtensions,
    this.skillsAvailable = false,
    this.updateAvailable = false,
    this.skills = const [],
  });

  final String id;
  final String name;
  final String description;
  final bool installed;
  final bool enabled;
  final OmniPluginOverview? overview;
  final String? defaultOverviewTitle;
  final List<String> previewExtensions;
  final bool skillsAvailable;
  final bool updateAvailable;
  final List<OmniPluginSkill> skills;

  factory OmniPlugin.fromJson(Map<String, dynamic> json) => OmniPlugin(
        id: json['id'] as String,
        name: json['name'] as String,
        description: json['description'] as String? ?? '',
        installed: json['installed'] as bool? ?? (json['enabled'] == true),
        enabled: json['enabled'] == true,
        overview: switch (json['overview']) {
          final Map<String, dynamic> overview =>
            OmniPluginOverview.fromJson(overview),
          _ => null,
        },
        defaultOverviewTitle: json['default_overview_title'] as String?,
        skillsAvailable: json['skills_available'] == true,
        updateAvailable: json['update_available'] == true,
        skills: (json['skills'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(OmniPluginSkill.fromJson)
            .where((skill) => skill.name.isNotEmpty && skill.path.isNotEmpty)
            .toList(growable: false),
        previewExtensions: (json['preview_extensions'] as List? ?? const [])
            .whereType<String>()
            .map(_fileExtension)
            .toList(growable: false),
      );

  bool supportsFilePreview(String extension) =>
      installed &&
      enabled &&
      previewExtensions.contains(_fileExtension(extension));

  static String _fileExtension(String extension) =>
      extension.toLowerCase().replaceFirst(RegExp(r'^\.'), '');
}

class OmniPluginSkill {
  const OmniPluginSkill({required this.name, required this.path});

  final String name, path;

  factory OmniPluginSkill.fromJson(Map<String, dynamic> json) =>
      OmniPluginSkill(
        name: json['name'] as String? ?? '',
        path: json['path'] as String? ?? '',
      );
}

class SessionPluginOverview {
  const SessionPluginOverview({
    required this.pluginId,
    required this.title,
    required this.defaultTitle,
    required this.order,
    required this.files,
  });

  final String pluginId;
  final String? title;
  final String? defaultTitle;
  final int order;
  final List<String> files;

  factory SessionPluginOverview.fromJson(Map<String, dynamic> json) =>
      SessionPluginOverview(
        pluginId: json['plugin_id'] as String,
        title: json['title'] as String?,
        defaultTitle: json['default_title'] as String?,
        order:
            (json['order'] as num?)?.toInt() ?? OmniPluginOverview.defaultOrder,
        files: (json['files'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map((item) => item['path'])
            .whereType<String>()
            .where((path) => path.isNotEmpty)
            .toList(growable: false),
      );
}
