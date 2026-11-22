import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/demands/data/mock/demo_layout.dart';
import 'package:repara/features/demands/data/mock/fixtures.dart';
import 'package:repara/features/demands/domain/entities/status_demanda.dart';

void main() {
  final todas = [...kFixturesDemandas, kFixtureDemandaForaDoRaio];

  group('historicoDemonstracao', () {
    final criado = DateTime.utc(2026, 10, 1);

    test('ABERTA: uma entrada null → ABERTA na criação', () {
      final h = historicoDemonstracao(StatusDemanda.aberta, criado);
      expect(h, hasLength(1));
      expect(h.single.statusAnterior, isNull);
      expect(h.single.statusNovo, StatusDemanda.aberta);
      expect(h.single.alteradoEm, criado);
    });

    test('EM_ANDAMENTO: null → ABERTA e ABERTA → EM_ANDAMENTO', () {
      final h = historicoDemonstracao(StatusDemanda.emAndamento, criado);
      expect(
        [for (final m in h) (m.statusAnterior, m.statusNovo)],
        [
          (null, StatusDemanda.aberta),
          (StatusDemanda.aberta, StatusDemanda.emAndamento),
        ],
      );
    });

    test('RESOLVIDA: inclui a transição terminal EM_ANDAMENTO → RESOLVIDA', () {
      final h = historicoDemonstracao(StatusDemanda.resolvida, criado);
      expect(
        [for (final m in h) (m.statusAnterior, m.statusNovo)],
        [
          (null, StatusDemanda.aberta),
          (StatusDemanda.aberta, StatusDemanda.emAndamento),
          (StatusDemanda.emAndamento, StatusDemanda.resolvida),
        ],
      );
    });

    test('REJEITADA: inclui a transição terminal ABERTA → REJEITADA', () {
      final h = historicoDemonstracao(StatusDemanda.rejeitada, criado);
      expect(
        [for (final m in h) (m.statusAnterior, m.statusNovo)],
        [
          (null, StatusDemanda.aberta),
          (StatusDemanda.aberta, StatusDemanda.rejeitada),
        ],
      );
    });

    test('datas crescem e a lista é imutável', () {
      final h = historicoDemonstracao(StatusDemanda.resolvida, criado);
      for (var i = 1; i < h.length; i++) {
        expect(h[i].alteradoEm.isAfter(h[i - 1].alteradoEm), isTrue);
      }
      expect(() => h.add(h.first), throwsUnsupportedError);
    });
  });

  group('fixtures de demonstração', () {
    test('histórico coerente: encadeado e termina no status da demanda', () {
      for (final d in todas) {
        expect(d.historico, isNotEmpty, reason: d.id);
        expect(d.historico.first.statusAnterior, isNull, reason: d.id);
        expect(d.historico.first.alteradoEm, d.criadoEm, reason: d.id);
        expect(d.historico.last.statusNovo, d.status, reason: d.id);
        for (var i = 1; i < d.historico.length; i++) {
          expect(
            d.historico[i].statusAnterior,
            d.historico[i - 1].statusNovo,
            reason: d.id,
          );
        }
      }
    });

    test('nenhuma mudança de status no futuro da referência', () {
      for (final d in todas) {
        expect(
          d.historico.last.alteradoEm.isAfter(kFixturesReferencia),
          isFalse,
          reason: d.id,
        );
      }
    });

    test('protocolo só em EM_ANDAMENTO e RESOLVIDA, e às vezes ausente', () {
      for (final d in todas) {
        final pode =
            d.status == StatusDemanda.emAndamento ||
            d.status == StatusDemanda.resolvida;
        if (!pode) expect(d.numeroProtocolo, isNull, reason: d.id);
      }
      final comProtocolo = todas.where((d) => d.numeroProtocolo != null);
      expect(comProtocolo, isNotEmpty);
      expect(
        todas.any(
          (d) =>
              d.status == StatusDemanda.emAndamento &&
              d.numeroProtocolo == null,
        ),
        isTrue,
      );
    });

    test('mistura de status e as 4 categorias entre as 12 da região', () {
      final status = kFixturesDemandas.map((d) => d.status).toSet();
      expect(status, StatusDemanda.values.toSet());
      expect(kFixturesDemandas.map((d) => d.categoria.codigo).toSet(), {
        'BURACO',
        'ESGOTO',
        'POSTE_CAIDO',
        'DEJETO',
      });
    });
  });

  group('demandasDemonstracaoAoRedor — datas', () {
    const centro = kFixturesCentro;

    test('sem agora mantém as datas das fixtures', () {
      for (final d in demandasDemonstracaoAoRedor(centro, 2000)) {
        final f = kFixturesDemandas.firstWhere((x) => x.id == d.id);
        expect(d.criadoEm, f.criadoEm);
        expect(d.historico, f.historico);
        expect(d.numeroProtocolo, f.numeroProtocolo);
      }
    });

    test('com agora reancora criadoEm e histórico preservando intervalos', () {
      final agora = DateTime(2027, 3, 5, 9);
      for (final d in demandasDemonstracaoAoRedor(centro, 2000, agora: agora)) {
        final f = kFixturesDemandas.firstWhere((x) => x.id == d.id);
        expect(
          agora.difference(d.criadoEm),
          kFixturesReferencia.difference(f.criadoEm),
          reason: d.id,
        );
        expect(d.historico, hasLength(f.historico.length));
        for (var i = 0; i < d.historico.length; i++) {
          expect(d.historico[i].statusNovo, f.historico[i].statusNovo);
          expect(
            d.historico[i].alteradoEm.difference(d.criadoEm),
            f.historico[i].alteradoEm.difference(f.criadoEm),
            reason: d.id,
          );
        }
        expect(d.criadoEm.isAfter(agora), isFalse);
      }
    });

    test('é determinística para o mesmo agora', () {
      final agora = DateTime(2027, 3, 5, 9);
      final a = demandasDemonstracaoAoRedor(centro, 2000, agora: agora);
      expect(
        a,
        equals(demandasDemonstracaoAoRedor(centro, 2000, agora: agora)),
      );
    });
  });
}
