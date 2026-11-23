import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/data/mock/fixtures.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_detalhe.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/demands/domain/entities/demanda_semelhante.dart';
import 'package:repara/features/demands/domain/entities/status_ocorrencia.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/demands/domain/repositories/repara_repository.dart';
import 'package:repara/features/report/domain/nova_ocorrencia_draft.dart';
import 'package:repara/features/report/domain/resultado_envio.dart';
import 'package:repara/features/tracking/application/espera_requisicao.dart';
import 'package:repara/features/tracking/application/meus_registros_controller.dart';
import 'package:repara/features/tracking/application/tracking_providers.dart';
import 'package:repara/features/tracking/domain/acompanhamento_demanda.dart';
import 'package:repara/features/tracking/domain/ocorrencia_resumo.dart';

/// Repositório cujo `minhasOcorrencias` responde pelo [roteiro], registrando
/// os cursores pedidos.
class _Repo implements ReparaRepository {
  _Repo(this.roteiro);

  final Future<PaginaOcorrencias> Function(int chamada, String? cursor) roteiro;
  final List<String?> cursores = [];

  @override
  Future<PaginaOcorrencias> minhasOcorrencias({String? cursor}) {
    final chamada = cursores.length;
    cursores.add(cursor);
    return roteiro(chamada, cursor);
  }

  @override
  Future<AcompanhamentoDemanda> acompanhamento(String codigo) =>
      throw UnimplementedError();

  @override
  Future<List<Categoria>> categorias() => throw UnimplementedError();

  @override
  Future<DemandaDetalhe> demandaDetalhe(String id) =>
      throw UnimplementedError();

  @override
  Future<List<DemandaProxima>> demandasProximas({
    required Coordenada centro,
    double raioMetros = 2000,
  }) => throw UnimplementedError();

  @override
  Future<List<DemandaSemelhante>> demandasSemelhantes(
    NovaOcorrenciaDraft draft,
  ) => throw UnimplementedError();

  @override
  Future<ResultadoEnvio> registrarOcorrencia(
    NovaOcorrenciaDraft draft, {
    required String chaveIdempotencia,
    String? demandaExistenteId,
  }) => throw UnimplementedError();
}

const _falha = ReparaFailure.dadosIndisponiveis(message: 'Sem conexão agora.');
const _cursorRecusado = ReparaFailure.requisicaoInvalida(
  message: 'Algum dado não foi aceito. Revise e tente novamente.',
);

OcorrenciaResumo _item(String codigo) => OcorrenciaResumo(
  codigo: codigo,
  statusOcorrencia: StatusOcorrencia.recebida,
  categoria: kFixturesCategorias.first,
  criadoEm: DateTime.utc(2026, 11, 1),
  atualizadoEm: DateTime.utc(2026, 11, 1),
);

PaginaOcorrencias _pagina(List<String> codigos, {String? proximo}) =>
    PaginaOcorrencias(
      itens: [for (final c in codigos) _item(c)],
      proximoCursor: proximo,
    );

ProviderContainer _container(_Repo repo, {DateTime Function()? clock}) {
  final c = ProviderContainer(
    overrides: [
      reparaRepositoryProvider.overrideWithValue(repo),
      if (clock != null) trackingClockProvider.overrideWithValue(clock),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

void main() {
  group('primeira página', () {
    test('carrega e expõe itens e cursor opaco', () async {
      final repo = _Repo(
        (_, _) async => _pagina(['AAAAAAAA', 'BBBBBBBB'], proximo: 'cursor-1'),
      );
      final c = _container(repo);

      final r = await c.read(meusRegistrosProvider.future);

      expect(r.itens.map((i) => i.codigo), ['AAAAAAAA', 'BBBBBBBB']);
      expect(r.proximoCursor, 'cursor-1');
      expect(r.temMais, isTrue);
      expect(r.vazio, isFalse);
      expect(repo.cursores, [null]);
    });

    test('estado inicial é loading', () {
      final repo = _Repo((_, _) => Completer<PaginaOcorrencias>().future);
      final c = _container(repo);
      c.listen(meusRegistrosProvider, (_, _) {});
      expect(c.read(meusRegistrosProvider).isLoading, isTrue);
    });

    test('lista vazia é vazio e sem mais páginas', () async {
      final c = _container(_Repo((_, _) async => _pagina(const [])));
      final r = await c.read(meusRegistrosProvider.future);
      expect(r.vazio, isTrue);
      expect(r.temMais, isFalse);
    });

    test(
      'falha vira AsyncError com ReparaFailure e atualizar recupera',
      () async {
        final repo = _Repo(
          (n, _) async => n == 0 ? throw _falha : _pagina(['AAAAAAAA']),
        );
        final c = _container(repo);
        final sub = c.listen(meusRegistrosProvider, (_, _) {});

        await expectLater(
          c.read(meusRegistrosProvider.future),
          throwsA(same(_falha)),
        );
        expect(c.read(meusRegistrosProvider).hasError, isTrue);

        await c.read(meusRegistrosProvider.notifier).atualizar();

        expect(c.read(meusRegistrosProvider).value?.itens, hasLength(1));
        sub.close();
      },
    );
  });

  group('carregarMais', () {
    test('pede a página seguinte com o cursor sem alteração', () async {
      final repo = _Repo(
        (n, cursor) async => n == 0
            ? _pagina(['AAAAAAAA'], proximo: 'Opaco+/==')
            : _pagina(['BBBBBBBB']),
      );
      final c = _container(repo);
      await c.read(meusRegistrosProvider.future);

      await c.read(meusRegistrosProvider.notifier).carregarMais();

      final r = c.read(meusRegistrosProvider).requireValue;
      expect(repo.cursores, [null, 'Opaco+/==']);
      expect(r.itens.map((i) => i.codigo), ['AAAAAAAA', 'BBBBBBBB']);
      expect(r.proximoCursor, isNull);
      expect(r.carregandoMais, isFalse);
    });

    test('marca carregandoMais e não reentra com um pedido em voo', () async {
      final segunda = Completer<PaginaOcorrencias>();
      final repo = _Repo(
        (n, _) => n == 0
            ? Future.value(_pagina(['AAAAAAAA'], proximo: 'c1'))
            : segunda.future,
      );
      final c = _container(repo);
      await c.read(meusRegistrosProvider.future);
      final notifier = c.read(meusRegistrosProvider.notifier);

      final primeira = notifier.carregarMais();
      await notifier.carregarMais();
      expect(c.read(meusRegistrosProvider).requireValue.carregandoMais, isTrue);

      segunda.complete(_pagina(['BBBBBBBB']));
      await primeira;

      expect(repo.cursores, [null, 'c1'], reason: 'um único pedido');
      expect(c.read(meusRegistrosProvider).requireValue.itens, hasLength(2));
    });

    test('sem próximo cursor não faz pedido', () async {
      final repo = _Repo((_, _) async => _pagina(['AAAAAAAA']));
      final c = _container(repo);
      await c.read(meusRegistrosProvider.future);

      await c.read(meusRegistrosProvider.notifier).carregarMais();

      expect(repo.cursores, [null]);
    });

    test('não duplica itens que o servidor repete entre páginas', () async {
      final repo = _Repo(
        (n, _) async => n == 0
            ? _pagina(['AAAAAAAA', 'BBBBBBBB'], proximo: 'c1')
            : _pagina(['BBBBBBBB', 'CCCCCCCC']),
      );
      final c = _container(repo);
      await c.read(meusRegistrosProvider.future);

      await c.read(meusRegistrosProvider.notifier).carregarMais();

      expect(
        c.read(meusRegistrosProvider).requireValue.itens.map((i) => i.codigo),
        ['AAAAAAAA', 'BBBBBBBB', 'CCCCCCCC'],
      );
    });

    test(
      'falha mantém a lista, expõe o erro e permite tentar de novo',
      () async {
        final repo = _Repo((n, _) async {
          if (n == 0) return _pagina(['AAAAAAAA'], proximo: 'c1');
          if (n == 1) throw _falha;
          return _pagina(['BBBBBBBB']);
        });
        final c = _container(repo);
        await c.read(meusRegistrosProvider.future);
        final notifier = c.read(meusRegistrosProvider.notifier);

        await notifier.carregarMais();

        var r = c.read(meusRegistrosProvider).requireValue;
        expect(r.itens, hasLength(1));
        expect(r.falhaAoCarregarMais, same(_falha));
        expect(r.carregandoMais, isFalse);
        expect(r.proximoCursor, 'c1', reason: 'o cursor é mantido');

        await notifier.carregarMais();

        r = c.read(meusRegistrosProvider).requireValue;
        expect(r.itens, hasLength(2));
        expect(r.falhaAoCarregarMais, isNull);
        expect(repo.cursores, [null, 'c1', 'c1']);
      },
    );

    test('exceção inesperada vira falha curada, sem texto cru', () async {
      final repo = _Repo((n, _) async {
        if (n == 0) return _pagina(['AAAAAAAA'], proximo: 'c1');
        throw StateError('segredo-interno');
      });
      final c = _container(repo);
      await c.read(meusRegistrosProvider.future);

      await c.read(meusRegistrosProvider.notifier).carregarMais();

      final falha = c
          .read(meusRegistrosProvider)
          .requireValue
          .falhaAoCarregarMais;
      expect(falha, isA<ReparaFailure>());
      expect(falha!.message, isNot(contains('segredo')));
    });

    test('cursor recusado (400) recomeça da primeira página', () async {
      final repo = _Repo((n, cursor) async {
        if (n == 0) return _pagina(['AAAAAAAA'], proximo: 'velho');
        if (cursor == 'velho') throw _cursorRecusado;
        return _pagina(['ZZZZZZZZ'], proximo: 'novo');
      });
      final c = _container(repo);
      final sub = c.listen(meusRegistrosProvider, (_, _) {});
      await c.read(meusRegistrosProvider.future);

      await c.read(meusRegistrosProvider.notifier).carregarMais();
      final r = await c.read(meusRegistrosProvider.future);

      expect(repo.cursores, [null, 'velho', null]);
      expect(r.itens.map((i) => i.codigo), ['ZZZZZZZZ']);
      expect(r.proximoCursor, 'novo');
      sub.close();
    });

    test(
      'resposta de uma lista recarregada no meio do pedido é descartada',
      () async {
        final segunda = Completer<PaginaOcorrencias>();
        final repo = _Repo((n, _) {
          if (n == 0) return Future.value(_pagina(['AAAAAAAA'], proximo: 'c1'));
          if (n == 1) return segunda.future;
          return Future.value(_pagina(['NOVO0000']));
        });
        final c = _container(repo);
        final sub = c.listen(meusRegistrosProvider, (_, _) {});
        await c.read(meusRegistrosProvider.future);
        final notifier = c.read(meusRegistrosProvider.notifier);

        final mais = notifier.carregarMais();
        await notifier.atualizar();
        segunda.complete(_pagina(['VELHO000']));
        await mais;

        final itens = c.read(meusRegistrosProvider).requireValue.itens;
        expect(itens.map((i) => i.codigo), ['NOVO0000']);
        sub.close();
      },
    );
  });

  group('429 (limiteExcedido)', () {
    const limite = ReparaFailure.limiteExcedido(
      message: 'Muitas tentativas.',
      retryAfter: Duration(seconds: 30),
    );

    test('carregarMais 429 guarda a espera e não repete antes do '
        'retryAfter', () async {
      var agora = DateTime.utc(2026, 11, 20, 12);
      final repo = _Repo((n, _) async {
        if (n == 0) return _pagina(['AAAAAAAA'], proximo: 'c1');
        if (n == 1) throw limite;
        return _pagina(['BBBBBBBB']);
      });
      final c = _container(repo, clock: () => agora);
      await c.read(meusRegistrosProvider.future);
      final notifier = c.read(meusRegistrosProvider.notifier);

      await notifier.carregarMais();

      expect(
        c.read(meusRegistrosProvider).requireValue.falhaAoCarregarMais,
        same(limite),
      );
      expect(
        c.read(esperaListaProvider),
        DateTime.utc(2026, 11, 20, 12, 0, 30),
      );

      // Dentro da espera: nenhum pedido novo, a falha e a lista ficam.
      agora = agora.add(const Duration(seconds: 10));
      await notifier.carregarMais();
      expect(repo.cursores, [null, 'c1']);
      expect(
        c.read(meusRegistrosProvider).requireValue.falhaAoCarregarMais,
        same(limite),
      );

      // Passada a espera, repete e limpa a espera.
      agora = agora.add(const Duration(seconds: 21));
      await notifier.carregarMais();
      expect(repo.cursores, [null, 'c1', 'c1']);
      expect(c.read(esperaListaProvider), isNull);
      expect(c.read(meusRegistrosProvider).requireValue.itens, hasLength(2));
    });

    test('primeira página 429 guarda a espera e atualizar só refaz depois '
        'dela', () async {
      var agora = DateTime.utc(2026, 11, 20, 12);
      final repo = _Repo(
        (n, _) async => n == 0 ? throw limite : _pagina(['AAAAAAAA']),
      );
      final c = _container(repo, clock: () => agora);
      final sub = c.listen(meusRegistrosProvider, (_, _) {});
      await expectLater(
        c.read(meusRegistrosProvider.future),
        throwsA(same(limite)),
      );
      expect(
        c.read(esperaListaProvider),
        DateTime.utc(2026, 11, 20, 12, 0, 30),
      );
      final notifier = c.read(meusRegistrosProvider.notifier);

      await notifier.atualizar();
      expect(repo.cursores, [null], reason: 'dentro da espera');
      expect(c.read(meusRegistrosProvider).hasError, isTrue);

      agora = agora.add(const Duration(seconds: 31));
      await notifier.atualizar();

      expect(repo.cursores, [null, null]);
      expect(c.read(meusRegistrosProvider).value?.itens, hasLength(1));
      expect(c.read(esperaListaProvider), isNull);
      sub.close();
    });

    test('falhas que não são 429 não criam espera', () async {
      final repo = _Repo((n, _) async {
        if (n == 0) return _pagina(['AAAAAAAA'], proximo: 'c1');
        throw _falha;
      });
      final c = _container(repo);
      await c.read(meusRegistrosProvider.future);

      await c.read(meusRegistrosProvider.notifier).carregarMais();

      expect(c.read(esperaListaProvider), isNull);
    });
  });

  group('MeusRegistros.copiarCom', () {
    final base = MeusRegistros(itens: [_item('AAAAAAAA')], proximoCursor: 'c1');

    test('proximoCursor nulo mantém o atual (comportamento existente)', () {
      expect(base.copiarCom(carregandoMais: true).proximoCursor, 'c1');
    });

    test('proximoCursor informado substitui o atual', () {
      expect(base.copiarCom(proximoCursor: 'c2').proximoCursor, 'c2');
    });

    test('limparProximoCursor zera o cursor e temMais', () {
      final r = base.copiarCom(limparProximoCursor: true);
      expect(r.proximoCursor, isNull);
      expect(r.temMais, isFalse);
      expect(r.itens, base.itens);
    });
  });

  group('atualizar', () {
    test('recarrega a primeira página', () async {
      final repo = _Repo(
        (n, _) async => _pagina([n == 0 ? 'AAAAAAAA' : 'BBBBBBBB']),
      );
      final c = _container(repo);
      final sub = c.listen(meusRegistrosProvider, (_, _) {});
      await c.read(meusRegistrosProvider.future);

      await c.read(meusRegistrosProvider.notifier).atualizar();

      expect(repo.cursores, [null, null]);
      expect(
        c.read(meusRegistrosProvider).requireValue.itens.single.codigo,
        'BBBBBBBB',
      );
      sub.close();
    });
  });
}
