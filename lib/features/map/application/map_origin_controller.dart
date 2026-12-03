import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/map/application/map_origin_state.dart';
import 'package:repara/features/map/domain/map_projection.dart';
import 'package:repara/features/report/application/report_providers.dart';
import 'package:repara/features/report/data/location_service.dart';

/// Distância (m) acima da qual "centralizar" move a origem das demandas.
const double kLimiteMudancaDeOrigemMetros = 1000;

/// Origem do mapa: posição do usuário, lugar escolhido ou sem localização.
///
/// Leitura única: cada abertura ou ação ([iniciar], [permitir], [centralizar],
/// [tentarDeNovo]) assina `LocationService.observar` uma vez e cancela a
/// assinatura na primeira `LocationPronto`, em `LocationIndisponivel` (inclui o
/// estouro de prazo), em [parar] e no dispose. Sem GPS contínuo. Em permissão
/// negada, negada permanente e serviço desligado a assinatura continua aberta
/// (o serviço não liga o GPS nesses estados, só ouve o ciclo de vida), para
/// que a volta das configurações do sistema troque "Sem localização" (ou o
/// lugar escolhido) pelo usuário.
///
/// A origem (centro das demandas) só muda na primeira leitura ou quando
/// [centralizar] cai a mais de [kLimiteMudancaDeOrigemMetros] dela;
/// `ultimaLeitura` e `precisao` atualizam sempre. Falhas de localização com o
/// usuário já posicionado não rebaixam o mapa para "Sem localização".
///
/// Nenhuma coordenada vai para log ou [toString].
class MapOriginController extends Notifier<MapOriginState> {
  StreamSubscription<LocationState>? _subscription;

  @override
  MapOriginState build() {
    ref.onDispose(() {
      _cancelar();
      leituraEncerrada.dispose();
    });
    return const MapAguardandoLocalizacao();
  }

  /// Abre o mapa: lê a localização sem abrir o diálogo de permissão do SO.
  void iniciar() => _assinar(pedirPermissao: false, centralizando: false);

  /// "Permitir localização": lê a localização podendo abrir o diálogo do SO.
  void permitir() => _assinar(pedirPermissao: true, centralizando: false);

  /// "Centralizar no meu local": nova leitura (sem diálogo). A origem só muda
  /// se a posição cair a mais de [kLimiteMudancaDeOrigemMetros] dela.
  void centralizar() => _assinar(pedirPermissao: false, centralizando: true);

  /// "Tentar de novo": cancela a leitura atual e assina de novo.
  void tentarDeNovo() => _assinar(pedirPermissao: false, centralizando: false);

  /// "Abrir configurações" / "Ativar localização".
  ///
  /// Não cancela a leitura: a posição que chegar depois troca o mapa para o
  /// usuário.
  Future<void> abrirConfiguracoes() async {
    try {
      await ref.read(locationServiceProvider).abrirConfiguracoes();
    } on Object catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'repara map',
          context: ErrorDescription('while opening location settings'),
        ),
      );
    }
  }

  /// "Agora não": para de ler a localização e vai para "Sem localização"
  /// (motivo [MapMotivoSemLocalizacao.usuarioRecusou]). Num lugar escolhido o
  /// lugar fica (só o motivo muda); com o usuário já posicionado não muda.
  void recusar() {
    _cancelar();
    final atual = state;
    switch (atual) {
      case MapAguardandoLocalizacao() || MapSemLocalizacao():
        state = const MapSemLocalizacao(
          motivo: MapMotivoSemLocalizacao.usuarioRecusou,
        );
      case MapNoLugar(:final centro):
        state = MapNoLugar(
          centro: centro,
          motivo: MapMotivoSemLocalizacao.usuarioRecusou,
        );
      case MapNoUsuario():
        break;
    }
  }

  /// Vai para "Sem localização" com [motivo] sem ler a localização (resultado
  /// da tela "Pedir localização"). Não mexe na leitura em andamento. Com o
  /// usuário já posicionado não muda; num lugar escolhido o lugar fica.
  void semLocalizacao(MapMotivoSemLocalizacao motivo) {
    final atual = state;
    switch (atual) {
      case MapAguardandoLocalizacao() || MapSemLocalizacao():
        state = MapSemLocalizacao(motivo: motivo);
      case MapNoLugar(:final centro):
        state = MapNoLugar(centro: centro, motivo: motivo);
      case MapNoUsuario():
        break;
    }
  }

  /// Abre o mapa no lugar [centro] escolhido pela busca: de "Sem localização"
  /// ou de outro lugar escolhido, [centro] passa a ser a origem das demandas
  /// (o motivo é mantido). Com o usuário posicionado ou aguardando a primeira
  /// leitura a origem não muda. A leitura em andamento continua: se a
  /// permissão chegar, o mapa passa para o usuário (AC-8).
  void escolherLugar(Coordenada centro) {
    final atual = state;
    switch (atual) {
      case MapSemLocalizacao(:final motivo) || MapNoLugar(:final motivo):
        state = MapNoLugar(centro: centro, motivo: motivo);
      case MapAguardandoLocalizacao() || MapNoUsuario():
        break;
    }
  }

  /// Incrementa a cada [parar] (inclui [suspenderParaRegistro]): quem guarda
  /// uma espera por uma leitura (ex.: "Centralizar") a encerra aqui.
  final ValueNotifier<int> leituraEncerrada = ValueNotifier<int>(0);

  bool _emRegistro = false;

  /// Se o fluxo de registro está em andamento (e assina a sua localização):
  /// enquanto isso [retomar] não faz nada (AC-12).
  bool get emRegistro => _emRegistro;

  /// Encerra a leitura (ex.: ao abrir o fluxo de registro, que assina a sua).
  void parar() {
    _cancelar();
    if (ref.mounted) leituraEncerrada.value++;
  }

  /// Abre o fluxo de registro: encerra a leitura e a mantém parada, mesmo que
  /// a aba do mapa volte a ficar ativa por baixo do fluxo, até
  /// [encerrarRegistro]. Chamar em todo ponto de entrada do registro.
  void suspenderParaRegistro() {
    _emRegistro = true;
    parar();
  }

  /// O fluxo de registro terminou (a rota voltou para fora dele): [retomar]
  /// volta a valer. Não retoma sozinho.
  void encerrarRegistro() => _emRegistro = false;

  /// Volta a ler a localização depois de [parar] (aba do mapa reaberta, fim do
  /// fluxo de registro): sem pedir permissão, só se o mapa ainda aguarda a
  /// primeira leitura ou está sem localização (ou num lugar escolhido) por
  /// permissão negada, negada permanente ou serviço desligado; não retoma com o usuário já posicionado, com
  /// "Agora não", em "indisponível" (a nova tentativa fica explícita em "Tentar
  /// de novo", sem 20 s de GPS a cada troca de aba), com o registro em
  /// andamento nem com uma leitura já ativa (idempotente).
  void retomar() {
    if (_emRegistro || _subscription != null) return;
    final precisa = switch (state) {
      MapAguardandoLocalizacao() => true,
      MapSemLocalizacao(:final motivo) || MapNoLugar(:final motivo) =>
        motivo != MapMotivoSemLocalizacao.usuarioRecusou &&
            motivo != MapMotivoSemLocalizacao.indisponivel,
      MapNoUsuario() => false,
    };
    if (precisa) iniciar();
  }

  void _assinar({required bool pedirPermissao, required bool centralizando}) {
    _cancelar();
    _subscription = ref
        .read(locationServiceProvider)
        .observar(pedirPermissao: pedirPermissao)
        .listen(
          (estado) => _aoReceber(estado, centralizando: centralizando),
          // Erro do stream = localização indisponível (sem detalhes na UI).
          onError: (Object _) => _aoReceber(
            const LocationIndisponivel(),
            centralizando: centralizando,
          ),
        );
  }

  void _aoReceber(LocationState estado, {required bool centralizando}) {
    if (!ref.mounted) return;
    switch (estado) {
      case LocationAdquirindo():
        // O estado visível não muda: Aguardando continua, sem localização,
        // lugar e usuário seguem até a nova resposta (sem piscar nem recarregar).
        break;
      case LocationPronto():
        _cancelar();
        _aplicarLeitura(estado, centralizando: centralizando);
      case LocationPermissaoNegada():
        _aplicarFalha(MapMotivoSemLocalizacao.permissaoNegada);
      case LocationPermissaoNegadaPermanente():
        _aplicarFalha(MapMotivoSemLocalizacao.permissaoNegadaPermanente);
      case LocationServicoDesligado():
        _aplicarFalha(MapMotivoSemLocalizacao.servicoDesligado);
      case LocationIndisponivel():
        // Inclui o estouro dos 20 s: sem GPS contínuo depois do prazo.
        // "Tentar de novo" assina outra vez.
        _cancelar();
        _aplicarFalha(MapMotivoSemLocalizacao.indisponivel);
    }
  }

  void _aplicarLeitura(LocationPronto leitura, {required bool centralizando}) {
    final atual = state;
    final origem = switch (atual) {
      MapNoUsuario(:final origem) =>
        centralizando &&
                distanceMeters(origem, leitura.coordenada) >
                    kLimiteMudancaDeOrigemMetros
            ? leitura.coordenada
            : origem,
      MapAguardandoLocalizacao() ||
      MapSemLocalizacao() ||
      MapNoLugar() => leitura.coordenada,
    };
    state = MapNoUsuario(
      origem: origem,
      ultimaLeitura: leitura.coordenada,
      precisao: leitura.precisaoMetros,
    );
  }

  void _aplicarFalha(MapMotivoSemLocalizacao motivo) {
    final atual = state;
    switch (atual) {
      case MapNoUsuario():
        // Já no usuário: uma falha ao centralizar não rebaixa o mapa.
        break;
      case MapNoLugar(:final centro):
        // Num lugar escolhido o lugar fica; só o motivo muda.
        state = MapNoLugar(centro: centro, motivo: motivo);
      case MapAguardandoLocalizacao() || MapSemLocalizacao():
        state = MapSemLocalizacao(motivo: motivo);
    }
  }

  void _cancelar() {
    unawaited(_subscription?.cancel());
    _subscription = null;
  }

  @override
  String toString() => 'MapOriginController()';
}

/// Provider da origem do mapa.
final mapOriginControllerProvider =
    NotifierProvider<MapOriginController, MapOriginState>(
      MapOriginController.new,
    );
