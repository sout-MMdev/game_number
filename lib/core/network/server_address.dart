/// Endereço do servidor: http/ws (teste local) ou https/wss (publicado).
class ServerAddress {
  final bool secure;
  final String host;

  /// `null` = porta padrão do esquema (443 no https).
  final int? port;

  const ServerAddress({
    required this.secure,
    required this.host,
    required this.port,
  });

  /// Aceita `https://x.onrender.com`, `http://h:9000`, `h:8090` e `h`
  /// (este usa a porta 8080, como sempre). Espaços nas pontas e uma barra
  /// final são ignorados.
  factory ServerAddress.parse(String value) {
    var text = value.trim();
    if (text.endsWith('/')) text = text.substring(0, text.length - 1);
    if (text.isEmpty) {
      throw const FormatException('Endereço do servidor vazio.');
    }

    if (text.contains('://')) {
      final uri = Uri.tryParse(text);
      final scheme = uri?.scheme;
      if (uri == null ||
          (scheme != 'http' && scheme != 'https') ||
          uri.host.isEmpty) {
        throw const FormatException(
          'Endereço do servidor inválido: use http:// ou https://.',
        );
      }
      return ServerAddress(
        secure: scheme == 'https',
        host: uri.host,
        port: uri.hasPort ? uri.port : null,
      );
    }

    final colon = text.lastIndexOf(':');
    if (colon < 0) {
      return ServerAddress(secure: false, host: text, port: 8080);
    }
    return ServerAddress(
      secure: false,
      host: text.substring(0, colon),
      port: int.tryParse(text.substring(colon + 1)) ?? 8080,
    );
  }

  Uri http(String path, [Map<String, String>? query]) => Uri(
    scheme: secure ? 'https' : 'http',
    host: host,
    port: port,
    path: path,
    queryParameters: query,
  );

  Uri get ws =>
      Uri(scheme: secure ? 'wss' : 'ws', host: host, port: port, path: '/ws');
}
