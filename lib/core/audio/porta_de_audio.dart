/// O que o motor de som da web precisa do navegador (Web Audio e o elemento
/// de áudio). Separado para o [WebAudioBackend] ser testado na VM.
abstract class PortaDeAudio {
  /// Cria/retoma o contexto de áudio. Chamado de forma síncrona dentro do
  /// toque: no iPhone, só o que nasce no próprio gesto fica liberado.
  void destravar();

  /// Já existe um contexto de áudio (houve ao menos um [destravar]).
  bool get destravada;

  /// Toca [url] em laço no único elemento de música. Lança se o navegador
  /// recusar o `play()`.
  Future<void> tocarMusica(String url, {required double volume});

  void pausarMusica();
  Future<void> retomarMusica();

  /// Pausa e volta ao início, mantendo o elemento e a faixa.
  void pararMusica();

  /// Baixa e decodifica um efeito; o objeto devolvido vai para [tocarEfeito].
  Future<Object> carregarEfeito(String url);

  void tocarEfeito(Object efeito, {required double volume});

  /// Endereço servido de um asset do Flutter (ex.: `src/audio/...`).
  String urlDoAsset(String asset);
}
