import 'navegador.dart';

/// Fora da web não há navegador: tudo falso.
Navegador navegadorDoSistema() => NavegadorFixo();
