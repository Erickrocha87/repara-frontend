import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/map/data/maptiler_geocoding_source.dart';
import 'package:repara/features/map/domain/geocoding_source.dart';

/// Mínimo de caracteres para buscar.
const int kBuscaMinimoDeCaracteres = 3;

/// Espera depois da última tecla antes de buscar.
const Duration kBuscaDebounce = Duration(milliseconds: 450);

/// Debounce da busca (testes o sobrescrevem).
final Provider<Duration> mapSearchDebounceProvider = Provider<Duration>(
  (ref) => kBuscaDebounce,
);

/// Estado da busca de endereço no mapa. Não guarda o texto digitado.
sealed class MapSearchState {
  const MapSearchState();
}

/// Sem busca em andamento nem resultados (texto vazio, curto ou lista fechada).
final class BuscaInativa extends MapSearchState {
  const BuscaInativa();
}

/// Esperando o debounce ou a resposta.
final class BuscaCarregando extends MapSearchState {
  const BuscaCarregando();
}

final class BuscaComResultados extends MapSearchState {
  const BuscaComResultados(this.lugares);

  final List<LugarEncontrado> lugares;
}

final class BuscaVazia extends MapSearchState {
  const BuscaVazia();
}

final class BuscaComErro extends MapSearchState {
  const BuscaComErro(this.falha);

  final GeocodingFailure falha;
}

/// Controla a busca: mínimo de [kBuscaMinimoDeCaracteres], debounce, um pedido
/// por vez e descarte de respostas velhas (token de geração).
///
/// Privacidade: o texto fica só num campo privado (para "Tentar de novo") e
/// nunca em estado, [toString] ou log; sem histórico nem persistência. A
/// proximidade vem de uma função chamada só na hora do pedido, com o centro
/// do mapa que a pessoa está vendo.
class MapSearchController extends Notifier<MapSearchState> {
  Timer? _timer;
  int _geracao = 0;
  bool _emVoo = false;
  bool _reexecutar = false;
  String _texto = '';
  Coordenada? Function()? _proximidade;

  @override
  MapSearchState build() {
    ref.onDispose(() {
      _geracao++;
      _timer?.cancel();
    });
    return const BuscaInativa();
  }

  /// Chamado a cada mudança do campo. [proximidade] devolve o centro atual do
  /// mapa (ou `null`) e só é chamada quando o pedido sai.
  void alterarTexto(String texto, {Coordenada? Function()? proximidade}) {
    _proximidade = proximidade;
    _geracao++;
    _timer?.cancel();
    _texto = texto.trim();
    if (_texto.length < kBuscaMinimoDeCaracteres) {
      _reexecutar = false;
      state = const BuscaInativa();
      return;
    }
    state = const BuscaCarregando();
    _timer = Timer(ref.read(mapSearchDebounceProvider), _disparar);
  }

  /// "Tentar de novo" depois de um erro: repete a última busca já.
  void tentarDeNovo() {
    if (_texto.length < kBuscaMinimoDeCaracteres) return;
    _geracao++;
    _timer?.cancel();
    state = const BuscaCarregando();
    _disparar();
  }

  /// Fecha a lista e descarta qualquer pedido pendente (lugar escolhido, ficha
  /// aberta, campo limpo).
  void fechar() {
    _geracao++;
    _timer?.cancel();
    _reexecutar = false;
    _texto = '';
    if (state is! BuscaInativa) state = const BuscaInativa();
  }

  void _disparar() {
    if (!ref.mounted) return;
    if (_emVoo) {
      // Um pedido por vez: este sai quando o atual terminar.
      _reexecutar = true;
      return;
    }
    unawaited(_executar());
  }

  Future<void> _executar() async {
    final fonte = ref.read(geocodingSourceProvider);
    if (fonte == null) {
      state = const BuscaInativa();
      return;
    }
    final minha = _geracao;
    final texto = _texto;
    _emVoo = true;
    MapSearchState resultado;
    try {
      final lugares = await fonte.buscar(
        texto,
        proximidade: _proximidade?.call(),
      );
      resultado = lugares.isEmpty
          ? const BuscaVazia()
          : BuscaComResultados(lugares.take(5).toList(growable: false));
    } on GeocodingFailure catch (falha) {
      resultado = BuscaComErro(falha);
    } on Object {
      // Falha inesperada da fonte: nada dela é repassado.
      resultado = const BuscaComErro(GeocodingIndisponivel());
    } finally {
      _emVoo = false;
    }
    if (!ref.mounted) return;
    if (_reexecutar) {
      _reexecutar = false;
      if (_geracao != minha) {
        // Texto mudou durante o pedido: a resposta é velha; busca o último,
        // a menos que um debounce já esteja armado (ele dispara o pedido, e
        // buscar aqui furaria o debounce e duplicaria o pedido).
        if (_timer?.isActive != true) unawaited(_executar());
        return;
      }
    }
    if (_geracao == minha) state = resultado;
  }

  @override
  String toString() => 'MapSearchController()';
}

/// `autoDispose`: ao sair da página do mapa (que o assiste) o estado, o
/// debounce e o pedido pendente são descartados.
final NotifierProvider<MapSearchController, MapSearchState>
mapSearchControllerProvider =
    NotifierProvider.autoDispose<MapSearchController, MapSearchState>(
      MapSearchController.new,
    );
