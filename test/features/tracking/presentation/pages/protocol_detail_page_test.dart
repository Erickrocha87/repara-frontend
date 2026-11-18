// Testes da tela 06, Acompanhamento (T17, AC-21, AC-24). O repositório é um
// fake que devolve acompanhamentos prontos (e conta chamadas), e a lista do
// mapa vem do mock; a navegação usa o `buildAppRouter` real para exercitar o
// shell (bottom nav) e "Ver no mapa".
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:repara/app/router/app_router.dart';
import 'package:repara/app/theme/app_theme.dart';
import 'package:repara/core/widgets/app_error_view.dart';
import 'package:repara/core/widgets/app_skeleton.dart';
import 'package:repara/core/widgets/demo_badge.dart';
import 'package:repara/core/widgets/status_chip.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/data/mock/fixtures.dart';
import 'package:repara/features/demands/data/mock/mock_repara_repository.dart';
import 'package:repara/features/demands/data/mock/mock_scenario.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/demands/domain/entities/demanda_semelhante.dart';
import 'package:repara/features/demands/domain/entities/status_demanda.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/demands/domain/repositories/repara_repository.dart';
import 'package:repara/features/map/presentation/pages/map_page.dart';
import 'package:repara/features/map/presentation/widgets/map_marker.dart';
import 'package:repara/features/report/domain/nova_ocorrencia_draft.dart';
import 'package:repara/features/report/domain/resultado_envio.dart';
import 'package:repara/features/tracking/application/meus_protocolos_controller.dart';
import 'package:repara/features/tracking/application/tracking_providers.dart';
import 'package:repara/features/tracking/domain/acompanhamento_demanda.dart';
import 'package:repara/features/tracking/presentation/pages/my_protocols_page.dart';
import 'package:repara/features/tracking/presentation/pages/protocol_detail_page.dart';
import 'package:repara/features/tracking/presentation/widgets/protocol_summary_card.dart';
import 'package:repara/features/tracking/presentation/widgets/protocol_timeline.dart';

import '../../../../helpers/map_overrides.dart';
import '../../../../helpers/test_screen.dart';

const _codigo = 'REP-DEMO-000001';
final _base = DateTime(2026, 11, 10, 9, 5);
final Categoria _buraco = kFixturesCategorias.first;

const _falhaRede = ReparaFailure.dadosIndisponiveis(
  message: 'Não foi possível carregar o acompanhamento agora.',
);

/// Acompanhamento pronto, na [etapa] dada. As datas sobem 1 dia por etapa e
/// as etapas depois de Aberta têm órgão.
AcompanhamentoDemanda _acompanhamento({
  EtapaAcompanhamento etapa = EtapaAcompanhamento.encaminhada,
  String demandaId = 'demo-dem-000001',
  int relatos = 3,
  int dias = 9,
  int fila = 4,
  StatusDemanda status = StatusDemanda.emAndamento,
}) {
  return AcompanhamentoDemanda(
    codigo: _codigo,
    demandaId: demandaId,
    categoria: _buraco,
    status: status,
    relatos: relatos,
    criadaEm: _base,
    diasEmAberto: dias,
    posicaoNaFila: fila,
    etapaAtual: etapa,
    timeline: [
      for (final e in EtapaAcompanhamento.values)
        if (e.index <= etapa.index)
          PassoAcompanhamento(
            etapa: e,
            alcancada: true,
            data: _base.add(Duration(days: e.index)),
            orgao: e == EtapaAcompanhamento.aberta ? null : 'Órgão ${e.name}',
          )
        else
          PassoAcompanhamento(etapa: e, alcancada: false),
    ],
  );
}

/// Repositório fake: responde `acompanhamento` pela fila [respostas] (a última
/// se repete; um objeto que não é [AcompanhamentoDemanda] é lançado), pode
/// segurar a resposta num portão e delega a lista do mapa ao mock.
class _FakeRepository implements ReparaRepository {
  _FakeRepository(this.respostas)
    : _mock = MockReparaRepository(
        scenario: MockScenario.success,
        defaultDelay: Duration.zero,
      );

  final List<Object> respostas;
  final MockReparaRepository _mock;
  Completer<void>? portao;
  int chamadas = 0;

  @override
  Future<AcompanhamentoDemanda> acompanhamento(String codigo) async {
    final indice = chamadas < respostas.length
        ? chamadas
        : respostas.length - 1;
    chamadas++;
    await portao?.future;
    final resposta = respostas[indice];
    if (resposta is AcompanhamentoDemanda) return resposta;
    throw resposta;
  }

  @override
  Future<List<DemandaProxima>> demandasProximas({
    required Coordenada centro,
    double raioMetros = 2000,
  }) => _mock.demandasProximas(centro: centro, raioMetros: raioMetros);

  @override
  Future<List<Categoria>> categorias() => throw UnimplementedError();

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

class _Seeded extends MeusProtocolosController {
  _Seeded(this._seed);

  final List<String> _seed;

  @override
  List<String> build() => _seed;
}

Future<GoRouter> _open(
  WidgetTester tester, {
  required ReparaRepository repo,
  String location = '/protocolos/$_codigo',
  Size size = kPhoneScreen,
  double textScale = 1.0,
  List<String> codigos = const [_codigo],
  List<Override> extra = const <Override>[],
}) async {
  useTestScreen(tester, size: size, textScale: textScale);
  final router = buildAppRouter(initialLocation: location);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        // Sem rede nem plugin de localização (AC-20): tiles e GPS falsos.
        ...overridesDoMapa(),
        reparaRepositoryProvider.overrideWithValue(repo),
        meusProtocolosProvider.overrideWith(() => _Seeded(codigos)),
        ...extra,
      ],
      child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

/// Mocka o canal de plataforma; devolve os textos gravados no clipboard.
List<String> _mockClipboard(WidgetTester tester, {bool falhar = false}) {
  final copiados = <String>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'Clipboard.setData') {
        if (falhar) {
          throw PlatformException(code: 'clipboard');
        }
        final args = call.arguments as Map<Object?, Object?>;
        copiados.add(args['text']! as String);
      }
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
  return copiados;
}

final _copiar = find.byKey(ProtocolDetailPage.copyKey);
final _verNoMapa = find.byKey(ProtocolDetailPage.mapKey);
final _passoFinder = ProtocolTimeline.stepKey;

Finder _selos(Finder dentro) =>
    find.descendant(of: dentro, matching: find.byType(DemoBadge));

void _expectMinTouchTarget(WidgetTester tester, Finder finder) {
  final size = tester.getSize(finder);
  expect(size.width, greaterThanOrEqualTo(48), reason: '$finder largura');
  expect(size.height, greaterThanOrEqualTo(48), reason: '$finder altura');
}

void main() {
  group('conteúdo', () {
    testWidgets('mostra título, código, card da demanda, métricas e timeline', (
      tester,
    ) async {
      await _open(tester, repo: _FakeRepository([_acompanhamento()]));

      expect(find.byType(ProtocolDetailPage), findsOneWidget);
      expect(find.text('Acompanhamento'), findsOneWidget);
      expect(find.byKey(ProtocolDetailPage.codeKey), findsOneWidget);
      expect(find.text(_codigo), findsOneWidget);
      expect(find.text(_buraco.nome), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ProtocolSummaryCard),
          matching: find.byType(StatusChip),
        ),
        findsOneWidget,
      );
      expect(find.text('Encaminhada'), findsWidgets);
      for (final etapa in EtapaAcompanhamento.values) {
        expect(find.byKey(_passoFinder(etapa)), findsOneWidget);
      }
      expect(find.text('Aberta'), findsOneWidget);
      expect(find.text('Confirmada'), findsOneWidget);
      expect(find.text('Resolvida'), findsOneWidget);
      expect(find.text('Ver no mapa'), findsOneWidget);
      // Tela cheia: sem a bottom nav.
      expect(find.byType(NavigationBar), findsNothing);
    });

    testWidgets('métricas: relatos, dias em aberto e #N na fila', (
      tester,
    ) async {
      await _open(
        tester,
        repo: _FakeRepository([_acompanhamento(relatos: 3, dias: 9, fila: 4)]),
      );

      Finder em(Key k, String texto) =>
          find.descendant(of: find.byKey(k), matching: find.text(texto));
      expect(em(ProtocolSummaryCard.relatosKey, '3'), findsOneWidget);
      expect(em(ProtocolSummaryCard.relatosKey, 'relatos'), findsOneWidget);
      expect(em(ProtocolSummaryCard.diasKey, '9'), findsOneWidget);
      expect(em(ProtocolSummaryCard.diasKey, 'dias em aberto'), findsOneWidget);
      expect(em(ProtocolSummaryCard.queueKey, '#4'), findsOneWidget);
      expect(em(ProtocolSummaryCard.queueKey, 'na fila'), findsOneWidget);
    });

    testWidgets('singular: 1 relato e 1 dia em aberto', (tester) async {
      await _open(
        tester,
        repo: _FakeRepository([
          _acompanhamento(
            etapa: EtapaAcompanhamento.confirmada,
            relatos: 1,
            dias: 1,
            status: StatusDemanda.aberta,
          ),
        ]),
      );

      expect(find.text('relato'), findsOneWidget);
      expect(find.text('dia em aberto'), findsOneWidget);
    });

    testWidgets('os dias em aberto vêm do relógio injetado no repositório', (
      tester,
    ) async {
      // Mock real: registra no "dia 0" e abre o acompanhamento 12 dias depois.
      var agora = DateTime(2026, 11, 1, 10);
      final repo = MockReparaRepository(
        defaultDelay: Duration.zero,
        agora: () => agora,
      );
      final envio = await repo.registrarOcorrencia(
        NovaOcorrenciaDraft(
          categoria: _buraco,
          localizacao: const Coordenada(latitude: -23.5, longitude: -46.6),
          descricao: 'texto livre',
          criadoEm: agora,
        ),
      );
      agora = DateTime(2026, 11, 13, 10);

      await _open(
        tester,
        repo: repo,
        location: '/protocolos/${envio.codigoRastreio}',
        codigos: [envio.codigoRastreio],
      );

      expect(
        find.descendant(
          of: find.byKey(ProtocolSummaryCard.diasKey),
          matching: find.text('12'),
        ),
        findsOneWidget,
      );
      expect(find.text(envio.codigoRastreio), findsOneWidget);
    });
  });

  group('selo Demonstração (R-2)', () {
    testWidgets('fila, Confirmada, órgão e datas levam o selo', (tester) async {
      await _open(tester, repo: _FakeRepository([_acompanhamento()]));

      expect(_selos(find.byKey(ProtocolSummaryCard.queueKey)), findsOneWidget);
      // Confirmada (inventada) e Encaminhada (órgão e data) levam selo; a
      // Aberta é a ocorrência do usuário e não leva; a Resolvida pendente
      // também não.
      for (final etapa in [
        EtapaAcompanhamento.confirmada,
        EtapaAcompanhamento.encaminhada,
      ]) {
        expect(
          _selos(find.byKey(_passoFinder(etapa))),
          findsOneWidget,
          reason: etapa.name,
        );
      }
      expect(
        _selos(find.byKey(_passoFinder(EtapaAcompanhamento.aberta))),
        findsNothing,
      );
      expect(
        _selos(find.byKey(_passoFinder(EtapaAcompanhamento.resolvida))),
        findsNothing,
      );
      // O órgão está no mesmo passo do selo.
      expect(
        find.descendant(
          of: find.byKey(_passoFinder(EtapaAcompanhamento.encaminhada)),
          matching: find.text('Órgão encaminhada'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('Confirmada leva selo mesmo ainda pendente (etapa Aberta)', (
      tester,
    ) async {
      await _open(
        tester,
        repo: _FakeRepository([
          _acompanhamento(
            etapa: EtapaAcompanhamento.aberta,
            dias: 0,
            status: StatusDemanda.aberta,
          ),
        ]),
      );

      expect(
        _selos(find.byKey(_passoFinder(EtapaAcompanhamento.confirmada))),
        findsOneWidget,
      );
      expect(
        _selos(find.byKey(_passoFinder(EtapaAcompanhamento.aberta))),
        findsNothing,
      );
      expect(
        _selos(find.byKey(_passoFinder(EtapaAcompanhamento.encaminhada))),
        findsNothing,
      );
    });

    testWidgets('Resolvida (com órgão) leva selo', (tester) async {
      await _open(
        tester,
        repo: _FakeRepository([
          _acompanhamento(
            etapa: EtapaAcompanhamento.resolvida,
            status: StatusDemanda.resolvida,
            dias: 31,
          ),
        ]),
      );

      expect(
        _selos(find.byKey(_passoFinder(EtapaAcompanhamento.resolvida))),
        findsOneWidget,
      );
    });

    testWidgets('o chip de status do card leva o selo (o status do '
        'acompanhamento é de demonstração)', (tester) async {
      await _open(tester, repo: _FakeRepository([_acompanhamento()]));

      // Chip e selo no mesmo grupo (o `Wrap` quebra a linha se faltar largura).
      final grupo = find.byKey(ProtocolSummaryCard.statusKey);
      expect(
        find.descendant(of: grupo, matching: find.byType(StatusChip)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: grupo, matching: find.byType(DemoBadge)),
        findsOneWidget,
      );
    });

    testWidgets('fila escondida (e seu selo) quando a etapa é resolvida', (
      tester,
    ) async {
      await _open(
        tester,
        repo: _FakeRepository([
          _acompanhamento(
            etapa: EtapaAcompanhamento.resolvida,
            status: StatusDemanda.resolvida,
            dias: 31,
          ),
        ]),
      );

      expect(find.byKey(ProtocolSummaryCard.queueKey), findsNothing);
      expect(find.text('na fila'), findsNothing);
      expect(find.textContaining('#4'), findsNothing);
      // Resto das métricas segue.
      expect(find.byKey(ProtocolSummaryCard.relatosKey), findsOneWidget);
      expect(find.byKey(ProtocolSummaryCard.diasKey), findsOneWidget);
    });
  });

  group('timeline', () {
    for (final atual in EtapaAcompanhamento.values) {
      testWidgets('etapa atual ${atual.name}: concluídas, atual e pendentes '
          'na semântica', (tester) async {
        final semantics = tester.ensureSemantics();
        await _open(
          tester,
          repo: _FakeRepository([_acompanhamento(etapa: atual)]),
        );

        for (final etapa in EtapaAcompanhamento.values) {
          final label = tester
              .getSemantics(find.byKey(_passoFinder(etapa)))
              .label;
          final nome = rotuloEtapa(etapa);
          if (etapa.index > atual.index) {
            expect(label, contains('$nome, pendente'), reason: etapa.name);
            expect(label, isNot(contains(' em ')));
          } else if (etapa == atual) {
            expect(label, contains('$nome, etapa atual'), reason: etapa.name);
            expect(label, contains('em 1'), reason: 'data');
          } else {
            expect(label, contains('$nome, concluída'), reason: etapa.name);
          }
          // Selo (e seu rótulo semântico) só em Confirmada e nas etapas com
          // órgão; a Aberta não.
          if (etapa == EtapaAcompanhamento.aberta) {
            expect(
              label,
              isNot(contains('dados de demonstração')),
              reason: etapa.name,
            );
          } else if (etapa.index <= atual.index ||
              etapa == EtapaAcompanhamento.confirmada) {
            expect(
              label,
              contains('dados de demonstração'),
              reason: etapa.name,
            );
          }
        }
        // Etapas depois da atual mostram o texto de pendente.
        expect(
          find.text(ProtocolTimeline.pendingText),
          findsNWidgets(EtapaAcompanhamento.values.length - 1 - atual.index),
        );
        semantics.dispose();
      });
    }

    testWidgets('mostra data formatada e órgão de cada etapa alcançada', (
      tester,
    ) async {
      await _open(tester, repo: _FakeRepository([_acompanhamento()]));

      expect(find.text('10/11/2026 às 09:05'), findsOneWidget);
      expect(find.text('11/11/2026 às 09:05'), findsOneWidget);
      expect(find.text('12/11/2026 às 09:05'), findsOneWidget);
      expect(find.text('Órgão confirmada'), findsOneWidget);
      expect(find.text('Órgão encaminhada'), findsOneWidget);
    });
  });

  group('estados', () {
    testWidgets('carregando: skeleton com semântica, depois o conteúdo', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final repo = _FakeRepository([_acompanhamento()])
        ..portao = Completer<void>();
      useTestScreen(tester);
      final router = buildAppRouter(initialLocation: '/protocolos/$_codigo');
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            reparaRepositoryProvider.overrideWithValue(repo),
            meusProtocolosProvider.overrideWith(() => _Seeded(const [])),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light,
            routerConfig: router,
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.byKey(ProtocolDetailPage.loadingKey), findsOneWidget);
      expect(find.byType(AppSkeleton), findsWidgets);
      expect(
        find.bySemanticsLabel(ProtocolDetailPage.loadingLabel),
        findsOneWidget,
      );
      expect(find.byKey(ProtocolDetailPage.copyKey), findsNothing);
      // O voltar já está disponível durante o carregamento.
      expect(find.byTooltip('Voltar'), findsOneWidget);

      repo.portao?.complete();
      await tester.pumpAndSettle();
      expect(find.byKey(ProtocolDetailPage.loadingKey), findsNothing);
      expect(find.byKey(ProtocolDetailPage.copyKey), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('erro mostra mensagem curada e "Tentar novamente" refaz a '
        'consulta', (tester) async {
      final repo = _FakeRepository([_falhaRede, _acompanhamento()]);
      await _open(tester, repo: repo);

      expect(find.byType(AppErrorView), findsOneWidget);
      expect(find.text(_falhaRede.message), findsOneWidget);
      expect(find.byKey(ProtocolDetailPage.copyKey), findsNothing);
      expect(repo.chamadas, 1);

      await tester.tap(find.text('Tentar novamente'));
      await tester.pumpAndSettle();

      expect(repo.chamadas, 2);
      expect(find.byType(AppErrorView), findsNothing);
      expect(find.byKey(ProtocolDetailPage.copyKey), findsOneWidget);
    });

    testWidgets('exceção inesperada não vaza texto cru', (tester) async {
      final repo = _FakeRepository([StateError('segredo-interno-123')]);
      await _open(tester, repo: repo);

      expect(find.byType(AppErrorView), findsOneWidget);
      expect(find.text(ProtocolDetailPage.genericError), findsOneWidget);
      expect(find.textContaining('segredo-interno'), findsNothing);
      expect(find.textContaining('StateError'), findsNothing);
    });

    testWidgets('código desconhecido vira erro curado', (tester) async {
      await _open(
        tester,
        repo: MockReparaRepository(defaultDelay: Duration.zero),
        location: '/protocolos/REP-DEMO-424242',
        codigos: const [],
      );

      expect(find.byType(AppErrorView), findsOneWidget);
      expect(
        find.textContaining('Não encontramos um protocolo com este código'),
        findsOneWidget,
      );
      expect(find.text('Tentar novamente'), findsOneWidget);
      expect(find.byKey(ProtocolDetailPage.copyKey), findsNothing);
    });
  });

  group('código malformado na rota', () {
    testWidgets('mostra o mesmo erro curado de "desconhecido", sem consultar o '
        'repositório nem ecoar a entrada', (tester) async {
      final repo = _FakeRepository([_acompanhamento()]);
      await _open(
        tester,
        repo: repo,
        location: '/protocolos/REP%20DEMO%3Cscript%3Ealert',
        codigos: const [],
      );

      expect(find.byType(AppErrorView), findsOneWidget);
      expect(
        find.textContaining('Não encontramos um protocolo com este código'),
        findsOneWidget,
      );
      expect(find.textContaining('script'), findsNothing);
      expect(find.textContaining('alert'), findsNothing);
      expect(find.byKey(ProtocolDetailPage.copyKey), findsNothing);
      expect(repo.chamadas, 0);
    });
  });

  group('copiar código', () {
    testWidgets('copia, mostra "Código copiado" por 2,2 s e volta', (
      tester,
    ) async {
      final copiados = _mockClipboard(tester);
      await _open(tester, repo: _FakeRepository([_acompanhamento()]));

      expect(find.text('Copiar código'), findsOneWidget);
      expect(copiados, isEmpty);

      await tester.tap(_copiar);
      await tester.pump();
      expect(copiados, [_codigo]);
      expect(find.text('Código copiado'), findsOneWidget);
      expect(find.text('Copiar código'), findsNothing);

      await tester.pump(const Duration(milliseconds: 2100));
      expect(find.text('Código copiado'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.text('Copiar código'), findsOneWidget);
      expect(find.text('Código copiado'), findsNothing);
    });

    testWidgets('tem tooltip e alvo de pelo menos 48 dp', (tester) async {
      await _open(tester, repo: _FakeRepository([_acompanhamento()]));

      expect(find.byTooltip(ProtocolDetailPage.copyTooltip), findsOneWidget);
      _expectMinTouchTarget(tester, _copiar);
    });

    testWidgets('falha do clipboard mostra aviso curado, sem "copiado"', (
      tester,
    ) async {
      _mockClipboard(tester, falhar: true);
      await _open(tester, repo: _FakeRepository([_acompanhamento()]));

      await tester.tap(_copiar);
      await tester.pump();

      expect(find.text('Código copiado'), findsNothing);
      expect(find.text('Copiar código'), findsOneWidget);
      expect(
        find.text('Não foi possível copiar. Anote o código acima.'),
        findsOneWidget,
      );
    });

    testWidgets('desmontar a tela cancela o timer (sem timers pendentes)', (
      tester,
    ) async {
      _mockClipboard(tester);
      await _open(tester, repo: _FakeRepository([_acompanhamento()]));

      await tester.tap(_copiar);
      await tester.pump();
      expect(find.text('Código copiado'), findsOneWidget);

      // Falha com "A Timer is still pending" se o dispose não cancelar.
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    });
  });

  group('Ver no mapa', () {
    Future<GoRouter> abrirPeloMapa(
      WidgetTester tester, {
      required String demandaId,
    }) async {
      final router = await _open(
        tester,
        repo: _FakeRepository([_acompanhamento(demandaId: demandaId)]),
        location: '/',
      );
      router.push(AppRoutes.protocolo(_codigo)).ignore();
      await tester.pumpAndSettle();
      expect(find.byType(ProtocolDetailPage), findsOneWidget);
      return router;
    }

    bool selecionado(WidgetTester tester, String id) => tester
        .widget<MapMarker>(
          find.byWidgetPredicate(
            (w) => w is MapMarker && w.demand.id == id,
            skipOffstage: false,
          ),
        )
        .selected;

    testWidgets('abre a aba Mapa com a demanda selecionada', (tester) async {
      await abrirPeloMapa(tester, demandaId: 'd-003');
      expect(selecionado(tester, 'd-003'), isFalse);

      await tester.ensureVisible(_verNoMapa);
      await tester.tap(_verNoMapa);
      await tester.pumpAndSettle();

      expect(find.byType(ProtocolDetailPage), findsNothing);
      expect(find.byType(MapPage), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(selecionado(tester, 'd-003'), isTrue);
      expect(selecionado(tester, 'd-001'), isFalse);
    });

    testWidgets('demanda fora da lista do mapa: só abre o mapa, sem '
        'selecionar nada', (tester) async {
      await abrirPeloMapa(tester, demandaId: 'demo-dem-000001');

      await tester.ensureVisible(_verNoMapa);
      await tester.tap(_verNoMapa);
      await tester.pumpAndSettle();

      expect(find.byType(MapPage), findsOneWidget);
      final marcadores = tester.widgetList<MapMarker>(find.byType(MapMarker));
      expect(marcadores, isNotEmpty);
      expect(marcadores.any((m) => m.selected), isFalse);
    });
  });

  group('navegação', () {
    testWidgets('voltar do detalhe aberto pela lista retorna à lista com a '
        'nav', (tester) async {
      await _open(
        tester,
        repo: _FakeRepository([_acompanhamento()]),
        location: AppRoutes.protocolos,
      );
      expect(find.byType(NavigationBar), findsOneWidget);

      await tester.tap(find.text(_codigo));
      await tester.pumpAndSettle();
      expect(find.byType(ProtocolDetailPage), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);

      await tester.tap(find.byTooltip('Voltar'));
      await tester.pumpAndSettle();
      expect(find.byType(ProtocolDetailPage), findsNothing);
      expect(find.byType(MyProtocolsPage), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);
    });
  });

  group('acessibilidade e layout (AC-24)', () {
    testWidgets('alvos de toque têm pelo menos 48 dp', (tester) async {
      await _open(tester, repo: _FakeRepository([_acompanhamento()]));

      _expectMinTouchTarget(tester, find.byTooltip('Voltar'));
      _expectMinTouchTarget(tester, _copiar);
      await tester.ensureVisible(_verNoMapa);
      _expectMinTouchTarget(tester, _verNoMapa);
    });

    testWidgets('o código é lido caractere a caractere', (tester) async {
      final semantics = tester.ensureSemantics();
      await _open(tester, repo: _FakeRepository([_acompanhamento()]));

      final label = tester
          .getSemantics(find.byKey(ProtocolDetailPage.codeKey))
          .label;
      expect(label, startsWith('Código do protocolo: R E P traço D E M O'));
      semantics.dispose();
    });

    testWidgets('o título é um cabeçalho', (tester) async {
      final semantics = tester.ensureSemantics();
      await _open(tester, repo: _FakeRepository([_acompanhamento()]));

      final data = tester
          .getSemantics(find.text('Acompanhamento'))
          .getSemanticsData();
      expect(data.label, 'Acompanhamento');
      expect(data.flagsCollection.isHeader, isTrue);
      semantics.dispose();
    });

    for (final etapa in [
      EtapaAcompanhamento.aberta,
      EtapaAcompanhamento.resolvida,
    ]) {
      testWidgets('sem overflow em 360x640 com texto 1.3x (${etapa.name}, '
          'copiado)', (tester) async {
        _mockClipboard(tester);
        await _open(
          tester,
          repo: _FakeRepository([_acompanhamento(etapa: etapa)]),
          size: kSmallPhoneScreen,
          textScale: 1.3,
        );

        await tester.tap(_copiar);
        await tester.pump();
        expect(find.text('Código copiado'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Rola até o fim: nada estoura e o botão final fica alcançável.
        await tester.ensureVisible(_verNoMapa);
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(_verNoMapa, findsOneWidget);
        await tester.pump(const Duration(milliseconds: 2300));
      });
    }

    testWidgets('sem overflow no carregamento e no erro em 360x640 com '
        'texto 1.3x', (tester) async {
      final repo = _FakeRepository([_falhaRede, _acompanhamento()])
        ..portao = Completer<void>();
      await _open(tester, repo: repo, size: kSmallPhoneScreen, textScale: 1.3);
      expect(tester.takeException(), isNull);
      expect(find.byKey(ProtocolDetailPage.loadingKey), findsOneWidget);

      repo.portao?.complete();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(AppErrorView), findsOneWidget);
    });
  });
}
