/// Origem da localização guardada no rascunho de uma ocorrência.
enum OrigemLocalizacao {
  /// Leitura direta do GPS do aparelho.
  gps,

  /// Posição ajustada manualmente pelo usuário ("Ajustar pino").
  ajustada,
}
