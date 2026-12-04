/// Configuração fixa do app, definida na hora de montar (build).
class AppConfig {
  /// Endereço fixo do servidor publicado (`--dart-define=SERVER_URL=...`).
  /// `null` no teste local: o endereço vem do aparelho (Wi-Fi).
  final String? serverUrl;

  const AppConfig({this.serverUrl});

  factory AppConfig.fromEnvironment() {
    const url = String.fromEnvironment('SERVER_URL');
    return AppConfig(serverUrl: url.trim().isEmpty ? null : url.trim());
  }

  bool get isPublished => serverUrl != null;
}
