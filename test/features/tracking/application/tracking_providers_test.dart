import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repara/core/formatting/codigo_protocolo.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/data/mock/fixtures.dart';
import 'package:repara/features/demands/data/mock/mock_repara_repository.dart';
import 'package:repara/features/demands/data/mock/mock_scenario.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_detalhe.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/demands/domain/entities/demanda_semelhante.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/demands/domain/repositories/repara_repository.dart';
import 'package:repara/features/report/domain/nova_ocorrencia_draft.dart';
import 'package:repara/features/report/domain/resultado_envio.dart';
import 'package:repara/features/tracking/application/tracking_providers.dart';
import 'package:repara/features/tracking/domain/acompanhamento_demanda.dart';
import 'package:repara/features/tracking/domain/etapas_acompanhamento.dart';
import 'package:repara/features/tracking/domain/ocorrencia_resumo.dart';

/// Repositório que só conta as consultas de acompanhamento (o resto não é
/// usado nestes testes).
class _RepositorioEspiao implements ReparaRepository {
  int chamadas = 0;
  final List<String> codigos = [];

  @override
  Future<AcompanhamentoDemanda> acompanhamento(String codigo) {
    chamadas++;
    codigos.add(codigo);
    return Completer<AcompanhamentoDemanda>().future;
  }

  @override
  Future<PaginaOcorrencias> minhasOcorrencias({String? cursor}) =>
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

void main() {
  final inicio = DateTime(2026, 11, 17, 10);

  NovaOcorrenciaDraft draft() => NovaOcorrenciaDraft(
    categoria: kFixturesCategorias.first,
    localizacao: const Coordenada(latitude: -23.5505, longitude: -46.6333),
    descricao: 'texto livre',
    criadoEm: inicio,
  );

  MockReparaRepository repo(MockScenario scenario) => MockReparaRepository(
    scenario: scenario,
    defaultDelay: Duration.zero,
    slowDelay: Duration.zero,
    agora: () => inicio,
  );

  ProviderContainer container(MockReparaRepository r) {
    final c = ProviderContainer(
      overrides: [reparaRepositoryProvider.overrideWithValue(r)],
    );
    addTearDown(c.dispose);
    return c;
  }

  group('acompanhamentoProvider', () {
    test('devolve o acompanhamento do código registrado', () async {
      final r = repo(MockScenario.success);
      final envio = await r.registrarOcorrencia(
        draft(),
        chaveIdempotencia: 'chave-teste',
      );
      final c = container(r);

      final a = await c.read(
        acompanhamentoProvider(envio.codigoRastreio).future,
      );

      expect(a.codigo, envio.codigoRastreio);
      expect(a.etapa, TipoEtapa.demandaAberta);
    });

    test('código desconhecido vira erro ReparaFailure', () async {
      final c = container(repo(MockScenario.success));
      await expectLater(
        c.read(acompanhamentoProvider('7K2MQ9XT').future),
        throwsA(isA<ReparaFailure>()),
      );
    });

    group('formato do código (validado antes do repositório)', () {
      const malformados = <String>[
        '',
        ' ',
        'REP-DEMO-000001',
        '0000000',
        '000000001',
        '0000000O',
        '0000000I',
        '0000000L',
        '0000000U',
        '00000001/../x',
        'RPR-<script>',
        "RPR-1'; DROP TABLE",
        'RPR-%00%00%00',
        'RPR-ÁÉÁÉ-ÁÉÁÉ',
        // 33 caracteres: um acima do máximo do normalizador.
        'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA',
      ];

      for (final (indice, codigo) in malformados.indexed) {
        test('malformado #$indice (${codigo.length} caracteres) é rejeitado '
            'sem consultar o repositório nem ecoar a entrada', () async {
          final espiao = _RepositorioEspiao();
          final c = ProviderContainer(
            overrides: [reparaRepositoryProvider.overrideWithValue(espiao)],
          );
          addTearDown(c.dispose);

          Object? erro;
          try {
            await c.read(acompanhamentoProvider(codigo).future);
          } on Object catch (e) {
            erro = e;
          }

          expect(erro, isA<ReparaFailure>());
          final falha = erro! as ReparaFailure;
          // Mesma falha curada do código desconhecido, sem a entrada.
          expect(falha.message, kProtocoloNaoEncontrado.message);
          if (codigo.trim().isNotEmpty) {
            expect(falha.message, isNot(contains(codigo.trim())));
          }
          expect(espiao.chamadas, 0);
        });
      }

      test('formas canônica e de exibição chegam ao repositório na forma '
          'canônica', () {
        final espiao = _RepositorioEspiao();
        final c = ProviderContainer(
          overrides: [reparaRepositoryProvider.overrideWithValue(espiao)],
        );
        addTearDown(c.dispose);

        c.listen(acompanhamentoProvider('7K2MQ9XT'), (_, _) {});
        c.listen(acompanhamentoProvider(' rpr-7k2m-q9xt '), (_, _) {});

        expect(espiao.chamadas, 2);
        expect(espiao.codigos, ['7K2MQ9XT', '7K2MQ9XT']);
      });

      test('forma de exibição acha o registro do mock', () async {
        final r = repo(MockScenario.success);
        final envio = await r.registrarOcorrencia(
          draft(),
          chaveIdempotencia: 'chave-teste',
        );
        final c = container(r);

        final a = await c.read(
          acompanhamentoProvider(formatarCodigo(envio.codigoRastreio)).future,
        );

        expect(a.codigo, envio.codigoRastreio);
      });

      test('o código desconhecido do mock tem a mesma mensagem', () async {
        final c = container(repo(MockScenario.success));
        Object? erro;
        try {
          await c.read(acompanhamentoProvider('7K2MQ9XT').future);
        } on Object catch (e) {
          erro = e;
        }
        expect(erro, kProtocoloNaoEncontrado);
      });
    });

    test('invalidar refaz a consulta (retry)', () async {
      final r = repo(MockScenario.success);
      final c = container(r);
      const codigo = '00000001';
      final sub = c.listen(acompanhamentoProvider(codigo), (_, _) {});
      await expectLater(
        c.read(acompanhamentoProvider(codigo).future),
        throwsA(isA<ReparaFailure>()),
      );

      await r.registrarOcorrencia(
        draft(),
        chaveIdempotencia: 'chave-teste',
      ); // gera 00000001
      c.invalidate(acompanhamentoProvider(codigo));
      final a = await c.read(acompanhamentoProvider(codigo).future);

      expect(a.codigo, codigo);
      sub.close();
    });
  });
}
