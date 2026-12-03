import 'package:flutter_test/flutter_test.dart';
import 'package:repara/features/demands/domain/entities/status_demanda.dart';
import 'package:repara/features/demands/domain/entities/status_ocorrencia.dart';
import 'package:repara/features/tracking/domain/etapas_acompanhamento.dart';
import 'package:repara/features/tracking/domain/linha_do_tempo.dart';

void main() {
  final criado = DateTime.utc(2026, 11, 1, 10);
  final atualizado = DateTime.utc(2026, 11, 20, 8);

  EventoLinhaDoTempo ev(TipoEventoLinhaDoTempo tipo, DateTime? em) =>
      EventoLinhaDoTempo(tipo: tipo, em: em);

  List<PassoAcompanhamento> passos({
    required StatusOcorrencia so,
    StatusDemanda? sd,
    List<EventoLinhaDoTempo> eventos = const [],
  }) => derivarPassos(
    statusOcorrencia: so,
    statusDemanda: sd,
    linhaDoTempo: eventos,
    criadoEm: criado,
    atualizadoEm: atualizado,
  );

  group('conversões de rede', () {
    test('TipoEventoLinhaDoTempo.deCodigo tolera valores desconhecidos', () {
      expect(
        TipoEventoLinhaDoTempo.deCodigo('RECEBIDA'),
        TipoEventoLinhaDoTempo.recebida,
      );
      expect(
        TipoEventoLinhaDoTempo.deCodigo('EM_ANDAMENTO'),
        TipoEventoLinhaDoTempo.emAndamento,
      );
      expect(
        TipoEventoLinhaDoTempo.deCodigo('NOVO_STATUS'),
        TipoEventoLinhaDoTempo.desconhecido,
      );
      expect(
        TipoEventoLinhaDoTempo.deCodigo(null),
        TipoEventoLinhaDoTempo.desconhecido,
      );
    });

    test('statusDemandaDeCodigo: null e status desconhecido (fallback '
        'deliberado) viram null', () {
      expect(statusDemandaDeCodigo('REJEITADA'), StatusDemanda.rejeitada);
      expect(statusDemandaDeCodigo('RESOLVIDA'), StatusDemanda.resolvida);
      expect(statusDemandaDeCodigo(null), isNull);
      expect(statusDemandaDeCodigo('ARQUIVADA'), isNull);
    });
  });

  group('etapaAtual', () {
    const tabela = <(StatusOcorrencia, StatusDemanda?, TipoEtapa)>[
      (StatusOcorrencia.recebida, null, TipoEtapa.recebido),
      (StatusOcorrencia.desconhecido, null, TipoEtapa.recebido),
      (StatusOcorrencia.processando, null, TipoEtapa.emAnalise),
      (StatusOcorrencia.emRevisao, null, TipoEtapa.emAnalise),
      (StatusOcorrencia.novaDemanda, null, TipoEtapa.demandaAberta),
      (StatusOcorrencia.associada, null, TipoEtapa.somadoADemanda),
      (
        StatusOcorrencia.novaDemanda,
        StatusDemanda.aberta,
        TipoEtapa.demandaAberta,
      ),
      (
        StatusOcorrencia.associada,
        StatusDemanda.aberta,
        TipoEtapa.somadoADemanda,
      ),
      (
        StatusOcorrencia.novaDemanda,
        StatusDemanda.emAndamento,
        TipoEtapa.emAndamento,
      ),
      (
        StatusOcorrencia.associada,
        StatusDemanda.resolvida,
        TipoEtapa.resolvida,
      ),
      (
        StatusOcorrencia.novaDemanda,
        StatusDemanda.rejeitada,
        TipoEtapa.rejeitada,
      ),
      // Status da demanda prevalece mesmo com a ocorrência desconhecida.
      (
        StatusOcorrencia.desconhecido,
        StatusDemanda.resolvida,
        TipoEtapa.resolvida,
      ),
    ];
    for (final (so, sd, esperada) in tabela) {
      test('${so.name} + ${sd?.name} => ${esperada.name}', () {
        expect(etapaAtual(so, sd), esperada);
      });
    }
  });

  group('derivarPassos', () {
    test('recebida: só Recebido alcançado, com a data do evento RECEBIDA', () {
      final recebida = DateTime.utc(2026, 11, 1, 10, 0, 5);
      final p = passos(
        so: StatusOcorrencia.recebida,
        eventos: [ev(TipoEventoLinhaDoTempo.recebida, recebida)],
      );

      expect(p.map((e) => e.tipo), [
        TipoEtapa.recebido,
        TipoEtapa.emAnalise,
        TipoEtapa.demandaAberta,
        TipoEtapa.emAndamento,
        TipoEtapa.resolvida,
      ]);
      expect(p.map((e) => e.alcancada), [true, false, false, false, false]);
      expect(p.first.atual, isTrue);
      expect(p.first.data, recebida);
      expect(p.skip(1).every((e) => e.data == null), isTrue);
    });

    test('sem evento RECEBIDA usa criadoEm', () {
      final p = passos(so: StatusOcorrencia.recebida);
      expect(p.first.data, criado);
    });

    test('processando: Em análise é a atual, sem data', () {
      final p = passos(so: StatusOcorrencia.processando);
      expect(p[1].tipo, TipoEtapa.emAnalise);
      expect(p[1].atual, isTrue);
      expect(p[1].alcancada, isTrue);
      expect(p[1].data, isNull);
      expect(p[2].alcancada, isFalse);
    });

    test('em revisão fica em Em análise (sem saída no backend)', () {
      final p = passos(so: StatusOcorrencia.emRevisao);
      expect(p.where((e) => e.atual).single.tipo, TipoEtapa.emAnalise);
    });

    test('nova demanda: Demanda aberta usa o evento ABERTA', () {
      final aberta = DateTime.utc(2026, 11, 2);
      final p = passos(
        so: StatusOcorrencia.novaDemanda,
        sd: StatusDemanda.aberta,
        eventos: [
          ev(TipoEventoLinhaDoTempo.recebida, criado),
          ev(TipoEventoLinhaDoTempo.aberta, aberta),
        ],
      );
      expect(p[2].tipo, TipoEtapa.demandaAberta);
      expect(p[2].atual, isTrue);
      expect(p[2].data, aberta);
      expect(p[1].alcancada, isTrue, reason: 'Em análise já passou');
      expect(p[3].alcancada, isFalse);
    });

    test('associada: a etapa se chama Somado a uma demanda', () {
      final p = passos(so: StatusOcorrencia.associada);
      expect(p[2].tipo, TipoEtapa.somadoADemanda);
      expect(p[2].atual, isTrue);
    });

    test('sem evento ABERTA a Demanda aberta fica sem data', () {
      final p = passos(
        so: StatusOcorrencia.novaDemanda,
        sd: StatusDemanda.aberta,
        eventos: [ev(TipoEventoLinhaDoTempo.recebida, criado)],
      );
      expect(p[2].alcancada, isTrue);
      expect(p[2].data, isNull, reason: 'não cai em atualizadoEm');
    });

    test('evento de demanda anterior ao RECEBIDA não vira data de etapa', () {
      final antiga = criado.subtract(const Duration(days: 10));
      final p = passos(
        so: StatusOcorrencia.associada,
        sd: StatusDemanda.aberta,
        eventos: [
          ev(TipoEventoLinhaDoTempo.aberta, antiga),
          ev(TipoEventoLinhaDoTempo.recebida, criado),
        ],
      );
      expect(p[0].data, criado);
      expect(p[2].data, isNull, reason: 'ABERTA antiga é ignorado');
    });

    test('em andamento: etapa 4 atual com a data do evento', () {
      final andamento = DateTime.utc(2026, 11, 8);
      final p = passos(
        so: StatusOcorrencia.novaDemanda,
        sd: StatusDemanda.emAndamento,
        eventos: [
          ev(TipoEventoLinhaDoTempo.recebida, criado),
          ev(TipoEventoLinhaDoTempo.aberta, DateTime.utc(2026, 11, 2)),
          ev(TipoEventoLinhaDoTempo.emAndamento, andamento),
        ],
      );
      expect(p[3].tipo, TipoEtapa.emAndamento);
      expect(p[3].atual, isTrue);
      expect(p[3].data, andamento);
      expect(p[4].alcancada, isFalse);
    });

    test('resolvida: todas alcançadas e a última é a atual', () {
      final fim = DateTime.utc(2026, 11, 15);
      final p = passos(
        so: StatusOcorrencia.novaDemanda,
        sd: StatusDemanda.resolvida,
        eventos: [
          ev(TipoEventoLinhaDoTempo.recebida, criado),
          ev(TipoEventoLinhaDoTempo.resolvida, fim),
        ],
      );
      expect(p.every((e) => e.alcancada), isTrue);
      expect(p.last.tipo, TipoEtapa.resolvida);
      expect(p.last.atual, isTrue);
      expect(p.last.data, fim);
    });

    test('rejeitada sem andamento: a etapa Em andamento não aparece', () {
      final fim = DateTime.utc(2026, 11, 5);
      final p = passos(
        so: StatusOcorrencia.novaDemanda,
        sd: StatusDemanda.rejeitada,
        eventos: [
          ev(TipoEventoLinhaDoTempo.recebida, criado),
          ev(TipoEventoLinhaDoTempo.rejeitada, fim),
        ],
      );
      expect(p.map((e) => e.tipo), [
        TipoEtapa.recebido,
        TipoEtapa.emAnalise,
        TipoEtapa.demandaAberta,
        TipoEtapa.rejeitada,
      ]);
      expect(p.last.atual, isTrue);
      expect(p.last.data, fim);
    });

    test('rejeitada que esteve em andamento mantém a etapa', () {
      final p = passos(
        so: StatusOcorrencia.novaDemanda,
        sd: StatusDemanda.rejeitada,
        eventos: [
          ev(TipoEventoLinhaDoTempo.recebida, criado),
          ev(TipoEventoLinhaDoTempo.emAndamento, DateTime.utc(2026, 11, 3)),
          ev(TipoEventoLinhaDoTempo.rejeitada, DateTime.utc(2026, 11, 5)),
        ],
      );
      expect(p.map((e) => e.tipo), contains(TipoEtapa.emAndamento));
      expect(p.last.tipo, TipoEtapa.rejeitada);
    });

    test('eventos fora de ordem, com data nula e desconhecidos: tolerados', () {
      final andamento = DateTime.utc(2026, 11, 8);
      final p = passos(
        so: StatusOcorrencia.novaDemanda,
        sd: StatusDemanda.emAndamento,
        eventos: [
          ev(TipoEventoLinhaDoTempo.emAndamento, null),
          ev(TipoEventoLinhaDoTempo.desconhecido, DateTime.utc(2026, 11, 4)),
          ev(TipoEventoLinhaDoTempo.emAndamento, andamento),
          ev(TipoEventoLinhaDoTempo.recebida, criado),
        ],
      );
      // A data nula fica por último: vale o evento com data.
      expect(p[3].data, andamento);
    });

    test('só evento com data nula: a etapa fica sem data, sem falhar', () {
      final p = passos(
        so: StatusOcorrencia.novaDemanda,
        sd: StatusDemanda.emAndamento,
        eventos: [ev(TipoEventoLinhaDoTempo.emAndamento, null)],
      );
      expect(p[3].atual, isTrue);
      expect(p[3].data, isNull);
    });

    group('reabertura pelo painel (status repetido na linha do tempo)', () {
      final aberta = DateTime.utc(2026, 11, 2);
      final andamento1 = DateTime.utc(2026, 11, 3);
      final resolvida1 = DateTime.utc(2026, 11, 5);
      final reaberta = DateTime.utc(2026, 11, 7);
      final andamento2 = DateTime.utc(2026, 11, 8);
      final resolvida2 = DateTime.utc(2026, 11, 10);

      test('resolvida de novo: a etapa final usa o último encerramento', () {
        final p = passos(
          so: StatusOcorrencia.novaDemanda,
          sd: StatusDemanda.resolvida,
          eventos: [
            ev(TipoEventoLinhaDoTempo.recebida, criado),
            ev(TipoEventoLinhaDoTempo.aberta, aberta),
            ev(TipoEventoLinhaDoTempo.emAndamento, andamento1),
            ev(TipoEventoLinhaDoTempo.resolvida, resolvida1),
            ev(TipoEventoLinhaDoTempo.aberta, reaberta),
            ev(TipoEventoLinhaDoTempo.emAndamento, andamento2),
            ev(TipoEventoLinhaDoTempo.resolvida, resolvida2),
          ],
        );
        expect(p[2].data, aberta);
        expect(p[3].data, andamento2);
        expect(p.last.tipo, TipoEtapa.resolvida);
        expect(p.last.data, resolvida2);
      });

      test('reaberta e aberta agora: a etapa final não fica alcançada', () {
        final p = passos(
          so: StatusOcorrencia.novaDemanda,
          sd: StatusDemanda.aberta,
          eventos: [
            ev(TipoEventoLinhaDoTempo.recebida, criado),
            ev(TipoEventoLinhaDoTempo.aberta, aberta),
            ev(TipoEventoLinhaDoTempo.resolvida, resolvida1),
            ev(TipoEventoLinhaDoTempo.aberta, reaberta),
          ],
        );
        expect(p[2].atual, isTrue);
        // Demanda aberta mantém a primeira abertura, não a reabertura.
        expect(p[2].data, aberta);
        expect(p[3].alcancada, isFalse);
        expect(p[3].data, isNull);
        expect(p.last.alcancada, isFalse);
        expect(p.last.data, isNull);
      });

      test('linha do tempo fora de ordem: o ciclo é calculado já ordenado', () {
        final p = passos(
          so: StatusOcorrencia.novaDemanda,
          sd: StatusDemanda.resolvida,
          eventos: [
            ev(TipoEventoLinhaDoTempo.resolvida, resolvida2),
            ev(TipoEventoLinhaDoTempo.aberta, reaberta),
            ev(TipoEventoLinhaDoTempo.recebida, criado),
            ev(TipoEventoLinhaDoTempo.resolvida, resolvida1),
            ev(TipoEventoLinhaDoTempo.emAndamento, andamento2),
            ev(TipoEventoLinhaDoTempo.aberta, aberta),
            ev(TipoEventoLinhaDoTempo.emAndamento, andamento1),
          ],
        );
        expect(p[3].data, andamento2);
        expect(p.last.data, resolvida2);
      });

      test('rejeitada antes, resolvida agora: etapa final Resolvida', () {
        final p = passos(
          so: StatusOcorrencia.novaDemanda,
          sd: StatusDemanda.resolvida,
          eventos: [
            ev(TipoEventoLinhaDoTempo.recebida, criado),
            ev(TipoEventoLinhaDoTempo.aberta, aberta),
            ev(TipoEventoLinhaDoTempo.rejeitada, resolvida1),
            ev(TipoEventoLinhaDoTempo.aberta, reaberta),
            ev(TipoEventoLinhaDoTempo.resolvida, resolvida2),
          ],
        );
        expect(p.last.tipo, TipoEtapa.resolvida);
        expect(p.last.data, resolvida2);
      });

      test('reaberta direto em andamento: data da reabertura', () {
        final p = passos(
          so: StatusOcorrencia.novaDemanda,
          sd: StatusDemanda.emAndamento,
          eventos: [
            ev(TipoEventoLinhaDoTempo.recebida, criado),
            ev(TipoEventoLinhaDoTempo.aberta, aberta),
            ev(TipoEventoLinhaDoTempo.emAndamento, andamento1),
            ev(TipoEventoLinhaDoTempo.rejeitada, resolvida1),
            ev(TipoEventoLinhaDoTempo.emAndamento, andamento2),
          ],
        );
        expect(p[3].atual, isTrue);
        expect(p[3].data, andamento2);
        expect(p.last.tipo, TipoEtapa.resolvida);
        expect(p.last.data, isNull);
      });

      test(
        'rejeitada de novo sem andamento no ciclo atual: Em andamento some',
        () {
          final rejeitada2 = DateTime.utc(2026, 11, 9);
          final p = passos(
            so: StatusOcorrencia.novaDemanda,
            sd: StatusDemanda.rejeitada,
            eventos: [
              ev(TipoEventoLinhaDoTempo.recebida, criado),
              ev(TipoEventoLinhaDoTempo.aberta, aberta),
              ev(TipoEventoLinhaDoTempo.emAndamento, andamento1),
              ev(TipoEventoLinhaDoTempo.rejeitada, resolvida1),
              ev(TipoEventoLinhaDoTempo.aberta, reaberta),
              ev(TipoEventoLinhaDoTempo.rejeitada, rejeitada2),
            ],
          );
          expect(p.map((e) => e.tipo), isNot(contains(TipoEtapa.emAndamento)));
          expect(p.last.tipo, TipoEtapa.rejeitada);
          expect(p.last.data, rejeitada2);
        },
      );
    });

    test('a lista de passos é imutável', () {
      final p = passos(so: StatusOcorrencia.recebida);
      expect(() => p.add(p.first), throwsUnsupportedError);
    });
  });
}
