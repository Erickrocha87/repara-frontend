import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:repara/features/report/data/camera_gateway.dart';
import 'package:repara/features/report/data/camera_session.dart';
import 'package:repara/features/report/data/foto_temporaria.dart';

/// Foto temporária falsa que registra leitura e apagamento.
class FakeFotoTemporaria {
  FakeFotoTemporaria({Uint8List? bytes, this.erroNaLeitura})
    : bytes = bytes ?? Uint8List.fromList(<int>[9, 8, 7]);

  final Uint8List bytes;
  final Object? erroNaLeitura;
  int leituras = 0;
  int apagamentos = 0;

  FotoTemporaria get foto => FotoTemporaria(
    ler: () async {
      leituras++;
      final erro = erroNaLeitura;
      if (erro != null) {
        throw erro;
      }
      return bytes;
    },
    apagar: () async => apagamentos++,
  );
}

/// [CameraAtiva] falsa.
class FakeCameraAtiva implements CameraAtiva {
  FakeCameraAtiva({
    this.modosFlash = const <ModoFlash>[
      ModoFlash.desligado,
      ModoFlash.automatico,
      ModoFlash.ligado,
    ],
    List<String>? eventos,
  }) : eventos = eventos ?? <String>[];

  @override
  final List<ModoFlash> modosFlash;

  /// Registro de ordem (compartilhado com o gateway): 'liberar', 'abrir'...
  final List<String> eventos;

  /// Se não nulo, [definirFlash] espera este completer (flash lento).
  Completer<void>? bloqueioNoFlash;

  /// Foto devolvida por [tirarFoto].
  FakeFotoTemporaria fotoTemporaria = FakeFotoTemporaria();

  /// Se não nulo, [tirarFoto] lança este erro.
  Object? erroAoTirarFoto;

  /// Se não nulo, [tirarFoto] espera este completer (simula captura lenta).
  Completer<void>? bloqueioDaCaptura;

  /// Se não nulo, [definirFlash] lança este erro.
  Object? erroNoFlash;

  /// Se não nulo, [liberar] só termina quando este completer completar.
  Completer<void>? bloqueioNaLiberacao;

  int fotosTiradas = 0;
  int liberacoes = 0;
  final List<ModoFlash> flashesDefinidos = <ModoFlash>[];

  @override
  Widget preview() => const SizedBox.expand(key: Key('fake-gateway-preview'));

  @override
  Future<void> definirFlash(ModoFlash modo) async {
    await bloqueioNoFlash?.future;
    final erro = erroNoFlash;
    if (erro != null) {
      throw erro;
    }
    flashesDefinidos.add(modo);
  }

  @override
  Future<FotoTemporaria> tirarFoto() async {
    fotosTiradas++;
    await bloqueioDaCaptura?.future;
    final erro = erroAoTirarFoto;
    if (erro != null) {
      throw erro;
    }
    return fotoTemporaria.foto;
  }

  @override
  Future<void> liberar() async {
    liberacoes++;
    eventos.add('liberar');
    await bloqueioNaLiberacao?.future;
  }
}

/// [CameraGateway] falso: cada [abrir] devolve uma nova [FakeCameraAtiva].
class FakeCameraGateway implements CameraGateway {
  /// Se não nulo, [abrir] lança este erro.
  Object? erroAoAbrir;

  /// Se não nulo, [abrir] espera este completer (simula o diálogo de permissão).
  Completer<void>? bloqueioDaAbertura;

  /// Aplicado (`bloqueioNaLiberacao`) a cada câmera aberta daqui em diante.
  Completer<void>? bloqueioNaLiberacao;

  /// Modos de flash das câmeras abertas.
  List<ModoFlash>? modosFlash;

  int aberturas = 0;
  int aberturasDeConfiguracoes = 0;
  final List<FakeCameraAtiva> abertas = <FakeCameraAtiva>[];

  /// Ordem dos eventos do gateway e das câmeras abertas: 'abrir', 'liberar'.
  final List<String> eventos = <String>[];

  FakeCameraAtiva get ultima => abertas.last;

  @override
  Future<CameraAtiva> abrir() async {
    aberturas++;
    eventos.add('abrir');
    await bloqueioDaAbertura?.future;
    final erro = erroAoAbrir;
    if (erro != null) {
      throw erro;
    }
    final ativa = modosFlash == null
        ? FakeCameraAtiva(eventos: eventos)
        : FakeCameraAtiva(modosFlash: modosFlash!, eventos: eventos);
    ativa.bloqueioNaLiberacao = bloqueioNaLiberacao;
    abertas.add(ativa);
    return ativa;
  }

  @override
  Future<void> abrirConfiguracoes() async => aberturasDeConfiguracoes++;
}
