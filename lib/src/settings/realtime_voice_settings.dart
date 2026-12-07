class RealtimeVoiceSettings {
  const RealtimeVoiceSettings({
    this.enabled = false,
    this.endpoint = 'wss://api.openai.com/v1/realtime',
    this.apiKey = '',
    this.model = 'gpt-realtime',
    this.voice = 'marin',
  });

  final bool enabled;
  final String endpoint, apiKey, model, voice;

  Uri? get uri {
    final url = Uri.tryParse(endpoint.trim());
    if (url == null ||
        url.scheme != 'wss' ||
        url.host.isEmpty ||
        url.userInfo.isNotEmpty ||
        url.hasFragment ||
        model.trim().isEmpty) {
      return null;
    }
    return url.replace(queryParameters: {
      ...url.queryParameters,
      'model': model.trim(),
    });
  }

  bool get isConfigured =>
      uri != null && apiKey.trim().isNotEmpty && voice.trim().isNotEmpty;

  Map<String, Object> toJson() => {
        'enabled': enabled,
        'endpoint': endpoint,
        'api_key': apiKey,
        'model': model,
        'voice': voice,
      };

  factory RealtimeVoiceSettings.fromJson(Object? json) {
    const defaults = RealtimeVoiceSettings();
    if (json is! Map) return defaults;
    return RealtimeVoiceSettings(
      enabled: json['enabled'] == true,
      endpoint: json['endpoint'] as String? ?? defaults.endpoint,
      apiKey: json['api_key'] as String? ?? defaults.apiKey,
      model: json['model'] as String? ?? defaults.model,
      voice: json['voice'] as String? ?? defaults.voice,
    );
  }
}
