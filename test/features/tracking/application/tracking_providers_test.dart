import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/data/mock/fixtures.dart';
import 'package:repara/features/demands/data/mock/mock_repara_repository.dart';
import 'package:repara/features/demands/data/mock/mock_scenario.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/demands/domain/entities/demanda_semelhante.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/demands/domain/repositories/repara_repository.dart';
import 'package:repara/features/report/domain/nova_ocorrencia_draft.dart';
import 'package:repara/features/report/domain/resultado_envio.dart';
import 'package:repara/features/tracking/application/tracking_providers.dart';
import 'package:repara/features/tracking/domain/acompanhamento_demanda.dart';

/// Repositório que só conta as consultas de acompanhamento (o resto não é
/// usado nestes testes).
class _RepositorioEspiao implements ReparaRepository {
  int chamadas = 0;

  @override
  Future<AcompanhamentoDemanda> acompanhamento(String codigo) {
    chamadas++;
    return Completer<AcompanhamentoDemanda>().future;
  }

  @override
  Future<List<Categoria>> categorias() => throw UnimplementedError();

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

  group('meusProtocolosProvider', () {
    test('começa vazio', () {
      expect(
        container(repo(MockScenario.success)).read(meusProtocolosProvider),
        isEmpty,
      );
    });

    test('mais recente primeiro', () {
      final c = container(repo(MockScenario.success));
      c.read(meusProtocolosProvider.notifier)
        ..adicionar('REP-DEMO-000001')
        ..adicionar('REP-DEMO-000002')
        ..adicionar('REP-DEMO-000003');
      expect(c.read(meusProtocolosProvider), [
        'REP-DEMO-000003',
        'REP-DEMO-000002',
        'REP-DEMO-000001',
      ]);
    });

    test('não duplica e mantém a posição original', () {
      final c = container(repo(MockScenario.success));
      c.read(meusProtocolosProvider.notifier)
        ..adicionar('REP-DEMO-000001')
        ..adicionar('REP-DEMO-000002')
        ..adicionar('REP-DEMO-000001');
      expect(c.read(meusProtocolosProvider), [
        'REP-DEMO-000002',
        'REP-DEMO-000001',
      ]);
    });

    test('ignora código vazio', () {
      final c = container(repo(MockScenario.success));
      c.read(meusProtocolosProvider.notifier).adicionar('');
      expect(c.read(meusProtocolosProvider), isEmpty);
    });

    test('a lista exposta é imutável', () {
      final c = container(repo(MockScenario.success));
      c.read(meusProtocolosProvider.notifier).adicionar('REP-DEMO-000001');
      expect(
        () => c.read(meusProtocolosProvider).add('x'),
        throwsUnsupportedError,
      );
    });
  });

  group('acompanhamentoProvider', () {
    test('devolve o acompanhamento do código registrado', () async {
      final r = repo(MockScenario.success);
      final envio = await r.registrarOcorrencia(draft());
      final c = container(r);

      final a = await c.read(
        acompanhamentoProvider(envio.codigoRastreio).future,
      );

      expect(a.codigo, envio.codigoRastreio);
      expect(a.etapaAtual, EtapaAcompanhamento.aberta);
    });

    test('código desconhecido vira erro ReparaFailure', () async {
      final c = container(repo(MockScenario.success));
      await expectLater(
        c.read(acompanhamentoProvider('REP-DEMO-424242').future),
        throwsA(isA<ReparaFailure>()),
      );
    });

    group('formato do código (validado antes do repositório)', () {
      const malformados = <String>[
        '',
        ' ',
        'REP-DEMO-000001 ',
        ' REP-DEMO-000001',
        'REP DEMO 000001',
        'REP-DEMO-000001\n',
        'rep-demo-000001',
        'REP-DEMO-000001/../x',
        'REP-DEMO-<script>',
        "REP-DEMO-1'; DROP TABLE",
        'REP-DEMO-%00',
        'REP-DEMO-ÁÉ',
        // 41 caracteres: um acima do máximo.
        'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA',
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

      test(
        'código de 40 caracteres e REP-DEMO-NNNNNN seguem ao repositório',
        () {
          final espiao = _RepositorioEspiao();
          final c = ProviderContainer(
            overrides: [reparaRepositoryProvider.overrideWithValue(espiao)],
          );
          addTearDown(c.dispose);

          c.listen(acompanhamentoProvider('A' * 40), (_, _) {});
          c.listen(acompanhamentoProvider('REP-DEMO-000001'), (_, _) {});

          expect(espiao.chamadas, 2);
        },
      );

      test('o código desconhecido do mock tem a mesma mensagem', () async {
        final c = container(repo(MockScenario.success));
        Object? erro;
        try {
          await c.read(acompanhamentoProvider('REP-DEMO-424242').future);
        } on Object catch (e) {
          erro = e;
        }
        expect(erro, kProtocoloNaoEncontrado);
      });
    });

    test('invalidar refaz a consulta (retry)', () async {
      final r = repo(MockScenario.success);
      final c = container(r);
      const codigo = 'REP-DEMO-000001';
      final sub = c.listen(acompanhamentoProvider(codigo), (_, _) {});
      await expectLater(
        c.read(acompanhamentoProvider(codigo).future),
        throwsA(isA<ReparaFailure>()),
      );

      await r.registrarOcorrencia(draft()); // gera REP-DEMO-000001
      c.invalidate(acompanhamentoProvider(codigo));
      final a = await c.read(acompanhamentoProvider(codigo).future);

      expect(a.codigo, codigo);
      sub.close();
    });
  });
}
