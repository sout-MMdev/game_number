import 'package:flutter_test/flutter_test.dart';
import 'package:guess_the_number/core/network/server_address.dart';

void main() {
  test('https://host dá https/wss sem porta', () {
    final a = ServerAddress.parse('https://x.onrender.com');
    expect(a.secure, isTrue);
    expect(a.host, 'x.onrender.com');
    expect(a.port, isNull);
    expect(a.http('/health').toString(), 'https://x.onrender.com/health');
    expect(a.ws.toString(), 'wss://x.onrender.com/ws');
  });

  test('http://host:porta dá http/ws na porta indicada', () {
    final a = ServerAddress.parse('http://h:9000');
    expect(a.secure, isFalse);
    expect(a.port, 9000);
    expect(a.http('/me').toString(), 'http://h:9000/me');
    expect(a.ws.toString(), 'ws://h:9000/ws');
  });

  test('host:porta dá http/ws na porta indicada', () {
    final a = ServerAddress.parse('h:8090');
    expect(a.secure, isFalse);
    expect(a.host, 'h');
    expect(a.port, 8090);
    expect(a.ws.toString(), 'ws://h:8090/ws');
  });

  test('host sozinho usa a porta 8080', () {
    final a = ServerAddress.parse('h');
    expect(a.secure, isFalse);
    expect(a.port, 8080);
    expect(a.ws.toString(), 'ws://h:8080/ws');
  });

  test('aceita espaços nas pontas e barra final', () {
    final a = ServerAddress.parse('  https://x.onrender.com/ ');
    expect(a.secure, isTrue);
    expect(a.host, 'x.onrender.com');
    expect(a.port, isNull);
  });

  test('http() leva a query', () {
    final a = ServerAddress.parse('https://x.onrender.com');
    expect(
      a.http('/players/online/search', {'nick': 'bia'}).toString(),
      'https://x.onrender.com/players/online/search?nick=bia',
    );
  });

  test('valor vazio ou esquema diferente de http/https lança FormatException',
      () {
    expect(() => ServerAddress.parse('  '), throwsFormatException);
    expect(() => ServerAddress.parse('ftp://x.com'), throwsFormatException);
    expect(() => ServerAddress.parse('wss://x.com'), throwsFormatException);
  });
}
