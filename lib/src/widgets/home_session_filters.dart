import 'package:flutter/material.dart';

import '../models.dart';

typedef HomeFilter = ({String project, bool appOnly});
const allHomeSessions = (project: '', appOnly: false);

String _label(BuildContext context, String zh, String en) =>
    Localizations.localeOf(context).languageCode == 'zh' ? zh : en;

String homeProjectLabel(
        BuildContext context, List<ProjectSummary> projects, String id) =>
    id.isEmpty
        ? _label(context, '全部项目', 'All projects')
        : projects.where((p) => p.id == id).firstOrNull?.name ?? id;

class DesktopHomeFilters extends StatelessWidget {
  const DesktopHomeFilters(
      {super.key,
      required this.projects,
      required this.value,
      required this.onChanged});
  final List<ProjectSummary> projects;
  final HomeFilter value;
  final ValueChanged<HomeFilter> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget menu<T>(String title, String hint, T selected,
            Map<T, String> options, ValueChanged<T> choose) =>
        PopupMenuButton<T>(
            tooltip: hint,
            initialValue: selected,
            onSelected: choose,
            itemBuilder: (_) => [
                  for (final entry in options.entries)
                    CheckedPopupMenuItem(
                        value: entry.key,
                        checked: selected == entry.key,
                        child: Text(entry.value))
                ],
            child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                    border: Border.all(color: Theme.of(context).dividerColor),
                    borderRadius: BorderRadius.circular(6)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 200),
                      child: Text(title,
                          maxLines: 1, overflow: TextOverflow.ellipsis)),
                  const SizedBox(width: 8),
                  const Icon(Icons.expand_more, size: 16)
                ])));
    final sources = {
      false: _label(context, '全部来源', 'All sources'),
      true: 'Omni Code'
    };
    return Wrap(spacing: 8, runSpacing: 4, children: [
      menu(
          homeProjectLabel(context, projects, value.project),
          _label(context, '项目', 'Project'),
          value.project,
          {
            '': homeProjectLabel(context, projects, ''),
            for (final p in projects) p.id: p.name
          },
          (id) => onChanged((project: id, appOnly: value.appOnly))),
      menu(
          sources[value.appOnly]!,
          _label(context, '会话来源', 'Session source'),
          value.appOnly,
          sources,
          (only) => onChanged((project: value.project, appOnly: only)))
    ]);
  }
}

class MobileHomeFilterSheet extends StatefulWidget {
  const MobileHomeFilterSheet(
      {super.key, required this.projects, required this.value});
  final List<ProjectSummary> projects;
  final HomeFilter value;
  @override
  State<MobileHomeFilterSheet> createState() => _MobileHomeFilterSheetState();
}

class _MobileHomeFilterSheetState extends State<MobileHomeFilterSheet> {
  late HomeFilter draft = widget.value;
  Future<void> chooseProject() async {
    final id = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (context) =>
            _ProjectPicker(projects: widget.projects, selected: draft.project));
    if (mounted && id != null) {
      setState(() => draft = (project: id, appOnly: draft.appOnly));
    }
  }

  @override
  Widget build(BuildContext context) {
    final light = Theme.of(context).brightness == Brightness.light;
    final accent = light ? const Color(0xff104e47) : const Color(0xffa4ded4);
    final actionStyle = TextButton.styleFrom(foregroundColor: accent);
    return SafeArea(
        child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(children: [
                    Expanded(
                        child: Text(
                            _label(context, '筛选最近工作', 'Filter recent work'),
                            style: Theme.of(context).textTheme.titleLarge)),
                    TextButton(
                        style: actionStyle,
                        onPressed: () => Navigator.pop(context),
                        child: Text(MaterialLocalizations.of(context)
                            .cancelButtonLabel))
                  ]),
                  ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(_label(context, '项目', 'Project')),
                      subtitle: Text(
                          homeProjectLabel(
                              context, widget.projects, draft.project),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: chooseProject),
                  Text(_label(context, '会话来源', 'Session source')),
                  const SizedBox(height: 8),
                  SegmentedButton<bool>(
                      style: SegmentedButton.styleFrom(
                          selectedForegroundColor: accent,
                          selectedBackgroundColor: light
                              ? const Color(0xffe2f0ed)
                              : const Color(0xff24443f)),
                      segments: [
                        ButtonSegment(
                            value: false,
                            label:
                                Text(_label(context, '全部来源', 'All sources'))),
                        const ButtonSegment(
                            value: true, label: Text('Omni Code'))
                      ],
                      selected: {draft.appOnly},
                      onSelectionChanged: (s) => setState(() =>
                          draft = (project: draft.project, appOnly: s.single))),
                  const SizedBox(height: 16),
                  Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        TextButton(
                            style: actionStyle,
                            onPressed: () =>
                                setState(() => draft = allHomeSessions),
                            child: Text(_label(context, '重置', 'Reset'))),
                        FilledButton(
                            style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xff17655f),
                                foregroundColor: Colors.white),
                            onPressed: () => Navigator.pop(context, draft),
                            child: Text(_label(context, '应用', 'Apply')))
                      ])
                ])));
  }
}

class _ProjectPicker extends StatefulWidget {
  const _ProjectPicker({required this.projects, required this.selected});
  final List<ProjectSummary> projects;
  final String selected;
  @override
  State<_ProjectPicker> createState() => _ProjectPickerState();
}

class _ProjectPickerState extends State<_ProjectPicker> {
  String query = '';
  @override
  Widget build(BuildContext context) {
    final entries = {
      '': homeProjectLabel(context, widget.projects, ''),
      for (final p in widget.projects) p.id: p.name
    }
        .entries
        .where((entry) => entry.value.toLowerCase().contains(query))
        .toList();
    return Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SafeArea(
            child: FractionallySizedBox(
                heightFactor: .78,
                child: Column(children: [
                  ListTile(
                      leading: const BackButton(),
                      title: Text(_label(context, '选择项目', 'Select project'))),
                  Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: TextField(
                          decoration: InputDecoration(
                              prefixIcon: const Icon(Icons.search),
                              hintText:
                                  _label(context, '搜索项目名称', 'Search projects')),
                          onChanged: (s) =>
                              setState(() => query = s.trim().toLowerCase()))),
                  Expanded(
                      child: entries.isEmpty
                          ? Center(
                              child: Text(_label(
                                  context, '没有匹配的项目', 'No matching projects')))
                          : ListView.builder(
                              itemCount: entries.length,
                              itemBuilder: (context, index) {
                                final entry = entries[index];
                                return ListTile(
                                    title: Text(entry.value),
                                    trailing: entry.key == widget.selected
                                        ? const Icon(Icons.check)
                                        : null,
                                    onTap: () =>
                                        Navigator.pop(context, entry.key));
                              }))
                ]))));
  }
}
