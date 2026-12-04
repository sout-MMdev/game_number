import 'package:flutter_test/flutter_test.dart';
import 'package:guess_the_number/core/config/app_config.dart';

void main() {
  test('AppConfig sem SERVER_URL não é publicado', () {
    expect(const AppConfig().isPublished, isFalse);
    expect(const AppConfig().serverUrl, isNull);
    // Rodando os testes sem --dart-define, o ambiente também não é publicado.
    expect(AppConfig.fromEnvironment().isPublished, isFalse);
  });

  test('AppConfig com serverUrl é publicado', () {
    const config = AppConfig(serverUrl: 'https://x.onrender.com');
    expect(config.isPublished, isTrue);
  });
}
