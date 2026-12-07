import 'package:flutter/material.dart';

import '../widgets/workspace_agent_panel.dart' show agentText;

String omniPluginOverviewTitle(
  BuildContext context,
  String pluginId,
  String? title,
  String? defaultTitle,
) =>
    title ??
    switch (pluginId) {
      'openpencil' => agentText(context, '设计稿', 'Design files'),
      _ => defaultTitle ?? pluginId,
    };
