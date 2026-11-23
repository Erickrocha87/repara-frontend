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
import 'package:repara/core/formatting/codigo_protocolo.dart';
import 'package:repara/core/widgets/app_error_view.dart';
import 'package:repara/core/widgets/app_skeleton.dart';
import 'package:repara/core/widgets/status_chip.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/data/mock/fixtures.dart';
import 'package:repara/features/demands/data/mock/mock_repara_repository.dart';
import 'package:repara/features/demands/data/mock/mock_scenario.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_detalhe.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/demands/domain/entities/demanda_semelhante.dart';
import 'package:repara/features/demands/domain/entities/status_demanda.dart';
import 'package:repara/features/demands/domain/entities/status_ocorrencia.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/demands/domain/repositories/repara_repository.dart';
import 'package:repara/features/map/presentation/pages/map_page.dart';
import 'package:repara/features/map/presentation/widgets/demand_marker.dart';
import 'package:repara/features/map/presentation/widgets/demand_sheet.dart';
import 'package:repara/features/report/domain/nova_ocorrencia_draft.dart';
import 'package:repara/features/report/domain/resultado_envio.dart';
import 'package:repara/features/tracking/domain/acompanhamento_demanda.dart';
import 'package:repara/features/tracking/domain/etapas_acompanhamento.dart';
import 'package:repara/features/tracking/domain/linha_do_tempo.dart';
import 'package:repara/features/tracking/domain/ocorrencia_resumo.dart';
import 'package:repara/features/tracking/presentation/etapa_textos.dart';
import 'package:repara/features/tracking/presentation/pages/my_protocols_page.dart';
import 'package:repara/features/tracking/presentation/pages/protocol_detail_page.dart';
import 'package:repara/features/tracking/presentation/widgets/protocol_summary_card.dart';
import 'package:repara/features/tracking/presentation/widgets/protocol_timeline.dart';

import '../../../../helpers/map_overrides.dart';
import '../../../../helpers/map_pins.dart';
import '../../../../helpers/test_screen.dart';

const _codigo = '00000001';
final _base = DateTime(2026, 11, 10, 9, 5);
final Categoria _buraco = kFixturesCategorias.first;

const _falhaRede = ReparaFailure.dadosIndisponiveis(
  message: 'Não foi possível carregar o acompanhamento agora.',
);

/// Acompanhamento pronto com os status dados. O evento de cada mudança cai 1
/// dia depois do anterior, a partir de [_base].
AcompanhamentoDemanda _acompanhamento({
  StatusOcorrencia so = StatusOcorrencia.novaDemanda,
  StatusDemanda? sd = StatusDemanda.emAndamento,
  String? demandaId = 'demo-dem-000001',
  String? numeroProtocolo,
  bool minha = true,
}) {
  return AcompanhamentoDemanda(
    codigo: _codigo,
    demandaId: demandaId,
    categoria: _buraco,
    statusOcorrencia: so,
    statusDemanda: sd,
    numeroProtocolo: numeroProtocolo,
    criadoEm: _base,
    atualizadoEm: _base.add(const Duration(days: 9)),
    minha: minha,
    linhaDoTempo: [
      EventoLinhaDoTempo(tipo: TipoEventoLinhaDoTempo.recebida, em: _base),
      if (sd != null)
        EventoLinhaDoTempo(
          tipo: TipoEventoLinhaDoTempo.aberta,
          em: _base.add(const Duration(days: 1)),
        ),
      if (sd == StatusDemanda.emAndamento)
        EventoLinhaDoTempo(
          tipo: TipoEventoLinhaDoTempo.emAndamento,
          em: _base.add(const Duration(days: 2)),
        ),
      if (sd == StatusDemanda.resolvida)
        EventoLinhaDoTempo(
          tipo: TipoEventoLinhaDoTempo.resolvida,
          em: _base.add(const Duration(days: 3)),
        ),
      if (sd == StatusDemanda.rejeitada)
        EventoLinhaDoTempo(
          tipo: TipoEventoLinhaDoTempo.rejeitada,
          em: _base.add(const Duration(days: 3)),
        ),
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

  /// Itens de "Meus protocolos" (uma única página).
  List<OcorrenciaResumo> minhas = const [];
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
  Future<PaginaOcorrencias> minhasOcorrencias({String? cursor}) async =>
      PaginaOcorrencias(itens: minhas);

  @override
  Future<List<DemandaProxima>> demandasProximas({
    required Coordenada centro,
    double raioMetros = 2000,
  }) => _mock.demandasProximas(centro: centro, raioMetros: raioMetros);

  @override
  Future<List<Categoria>> categorias() => throw UnimplementedError();

  @override
  Future<DemandaDetalhe> demandaDetalhe(String id) =>
      throw UnimplementedError();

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

Future<GoRouter> _open(
  WidgetTester tester, {
  required ReparaRepository repo,
  String location = '/protocolos/$_codigo',
  Size size = kPhoneScreen,
  double textScale = 1.0,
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

void _expectMinTouchTarget(WidgetTester tester, Finder finder) {
  final size = tester.getSize(finder);
  expect(size.width, greaterThanOrEqualTo(48), reason: '$finder largura');
  expect(size.height, greaterThanOrEqualTo(48), reason: '$finder altura');
}

void main() {
  group('conteúdo', () {
    testWidgets('mostra título, código, card do registro e timeline', (
      tester,
    ) async {
      await _open(tester, repo: _FakeRepository([_acompanhamento()]));

      expect(find.byType(ProtocolDetailPage), findsOneWidget);
      expect(find.text('Acompanhamento'), findsOneWidget);
      expect(find.byKey(ProtocolDetailPage.codeKey), findsOneWidget);
      expect(find.text(formatarCodigo(_codigo)), findsOneWidget);
      expect(find.text(_buraco.nome), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ProtocolSummaryCard),
          matching: find.byType(StatusChip),
        ),
        findsOneWidget,
      );
      expect(find.text('Em andamento'), findsWidgets);
      expect(find.text('Ver no mapa'), findsOneWidget);
      // Tela cheia: sem a bottom nav.
      expect(find.byType(NavigationBar), findsNothing);
    });

    testWidgets('sem fila, órgão, relatos, dias em aberto nem "Encaminhada"', (
      tester,
    ) async {
      await _open(tester, repo: _FakeRepository([_acompanhamento()]));

      expect(find.textContaining('na fila'), findsNothing);
      expect(find.textContaining('relato'), findsNothing);
      expect(find.textContaining('dias em aberto'), findsNothing);
      expect(find.textContaining('rgão'), findsNothing);
      expect(find.text('Encaminhada'), findsNothing);
      expect(find.text('Confirmada'), findsNothing);
    });

    testWidgets('com o mock real, o acompanhamento do envio aparece', (
      tester,
    ) async {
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
        chaveIdempotencia: 'chave-teste',
      );
      agora = DateTime(2026, 11, 13, 10);

      await _open(
        tester,
        repo: repo,
        location: '/protocolos/${envio.codigoRastreio}',
      );

      expect(find.text(formatarCodigo(envio.codigoRastreio)), findsOneWidget);
      // 12 dias depois: demanda em andamento.
      expect(find.byKey(_passoFinder(TipoEtapa.emAndamento)), findsOneWidget);
    });
  });

  group('card do registro', () {
    testWidgets('mostra frase da situação, datas e número do protocolo', (
      tester,
    ) async {
      await _open(
        tester,
        repo: _FakeRepository([_acompanhamento(numeroProtocolo: '2026/12345')]),
      );

      expect(
        tester.widget<Text>(find.byKey(ProtocolSummaryCard.situationKey)).data,
        'A demanda deste registro está em andamento.',
      );
      expect(find.byKey(ProtocolSummaryCard.numberKey), findsOneWidget);
      expect(find.text('2026/12345'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(ProtocolSummaryCard.createdKey),
          matching: find.text('10/11/2026 às 09:05'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(ProtocolSummaryCard.updatedKey),
          matching: find.text('19/11/2026 às 09:05'),
        ),
        findsOneWidget,
      );
      expect(find.byKey(ProtocolSummaryCard.mineKey), findsOneWidget);
    });

    testWidgets('numeroProtocolo ausente: a linha não aparece', (tester) async {
      await _open(tester, repo: _FakeRepository([_acompanhamento()]));
      expect(find.byKey(ProtocolSummaryCard.numberKey), findsNothing);
    });

    testWidgets('registro que não é meu: sem a nota "é seu"', (tester) async {
      await _open(
        tester,
        repo: _FakeRepository([_acompanhamento(minha: false)]),
      );
      expect(find.byKey(ProtocolSummaryCard.mineKey), findsNothing);
    });

    testWidgets('sem demanda ainda: sem chip de status', (tester) async {
      await _open(
        tester,
        repo: _FakeRepository([
          _acompanhamento(so: StatusOcorrencia.recebida, sd: null),
        ]),
      );

      expect(find.byKey(ProtocolSummaryCard.statusKey), findsNothing);
      expect(
        tester.widget<Text>(find.byKey(ProtocolSummaryCard.situationKey)).data,
        contains('Recebemos seu registro'),
      );
    });

    testWidgets('o chip de status tem a chave de status do card', (
      tester,
    ) async {
      await _open(tester, repo: _FakeRepository([_acompanhamento()]));

      expect(
        tester.widget(find.byKey(ProtocolSummaryCard.statusKey)),
        isA<StatusChip>(),
      );
    });

    testWidgets('RESOLVIDA tem texto próprio do app', (tester) async {
      await _open(
        tester,
        repo: _FakeRepository([_acompanhamento(sd: StatusDemanda.resolvida)]),
      );
      expect(
        tester.widget<Text>(find.byKey(ProtocolSummaryCard.situationKey)).data,
        'A demanda deste registro foi resolvida.',
      );
      expect(find.text('Resolvida'), findsWidgets);
    });

    testWidgets('REJEITADA tem texto próprio do app', (tester) async {
      await _open(
        tester,
        repo: _FakeRepository([_acompanhamento(sd: StatusDemanda.rejeitada)]),
      );
      expect(
        tester.widget<Text>(find.byKey(ProtocolSummaryCard.situationKey)).data,
        'A demanda deste registro foi rejeitada.',
      );
      expect(find.text('Rejeitada'), findsWidgets);
    });
  });

  group('timeline', () {
    // Combinação de status -> (etapas exibidas, etapa atual).
    final casos =
        <
          ({
            String nome,
            StatusOcorrencia so,
            StatusDemanda? sd,
            List<TipoEtapa> etapas,
            TipoEtapa atual,
          })
        >[
          (
            nome: 'recebida',
            so: StatusOcorrencia.recebida,
            sd: null,
            etapas: [
              TipoEtapa.recebido,
              TipoEtapa.emAnalise,
              TipoEtapa.demandaAberta,
              TipoEtapa.emAndamento,
              TipoEtapa.resolvida,
            ],
            atual: TipoEtapa.recebido,
          ),
          (
            nome: 'processando',
            so: StatusOcorrencia.processando,
            sd: null,
            etapas: [
              TipoEtapa.recebido,
              TipoEtapa.emAnalise,
              TipoEtapa.demandaAberta,
              TipoEtapa.emAndamento,
              TipoEtapa.resolvida,
            ],
            atual: TipoEtapa.emAnalise,
          ),
          (
            nome: 'associada',
            so: StatusOcorrencia.associada,
            sd: StatusDemanda.aberta,
            etapas: [
              TipoEtapa.recebido,
              TipoEtapa.emAnalise,
              TipoEtapa.somadoADemanda,
              TipoEtapa.emAndamento,
              TipoEtapa.resolvida,
            ],
            atual: TipoEtapa.somadoADemanda,
          ),
          (
            nome: 'nova demanda em andamento',
            so: StatusOcorrencia.novaDemanda,
            sd: StatusDemanda.emAndamento,
            etapas: [
              TipoEtapa.recebido,
              TipoEtapa.emAnalise,
              TipoEtapa.demandaAberta,
              TipoEtapa.emAndamento,
              TipoEtapa.resolvida,
            ],
            atual: TipoEtapa.emAndamento,
          ),
          (
            nome: 'resolvida',
            so: StatusOcorrencia.novaDemanda,
            sd: StatusDemanda.resolvida,
            etapas: [
              TipoEtapa.recebido,
              TipoEtapa.emAnalise,
              TipoEtapa.demandaAberta,
              TipoEtapa.emAndamento,
              TipoEtapa.resolvida,
            ],
            atual: TipoEtapa.resolvida,
          ),
          (
            nome: 'rejeitada',
            so: StatusOcorrencia.novaDemanda,
            sd: StatusDemanda.rejeitada,
            etapas: [
              TipoEtapa.recebido,
              TipoEtapa.emAnalise,
              TipoEtapa.demandaAberta,
              TipoEtapa.rejeitada,
            ],
            atual: TipoEtapa.rejeitada,
          ),
        ];

    for (final caso in casos) {
      testWidgets('${caso.nome}: etapas, atual, concluídas e pendentes na '
          'semântica', (tester) async {
        final semantics = tester.ensureSemantics();
        await _open(
          tester,
          repo: _FakeRepository([_acompanhamento(so: caso.so, sd: caso.sd)]),
        );

        for (final etapa in TipoEtapa.values) {
          expect(
            find.byKey(_passoFinder(etapa)),
            caso.etapas.contains(etapa) ? findsOneWidget : findsNothing,
            reason: etapa.name,
          );
        }
        final indiceAtual = caso.etapas.indexOf(caso.atual);
        for (final (i, etapa) in caso.etapas.indexed) {
          final label = tester
              .getSemantics(find.byKey(_passoFinder(etapa)))
              .label;
          final nome = rotuloEtapa(etapa);
          if (i > indiceAtual) {
            expect(label, contains('$nome, pendente'), reason: etapa.name);
          } else if (i == indiceAtual) {
            expect(label, contains('$nome, etapa atual'), reason: etapa.name);
          } else {
            expect(label, contains('$nome, concluída'), reason: etapa.name);
          }
        }
        expect(
          find.text(ProtocolTimeline.pendingText),
          findsNWidgets(caso.etapas.length - 1 - indiceAtual),
        );
        expect(find.text('Encaminhada'), findsNothing);
        semantics.dispose();
      });
    }

    testWidgets('mostra a data formatada de cada etapa com evento', (
      tester,
    ) async {
      await _open(tester, repo: _FakeRepository([_acompanhamento()]));

      // Recebido (dia 10), Demanda aberta (dia 11) e Em andamento (dia 12).
      expect(find.text('10/11/2026 às 09:05'), findsWidgets);
      expect(find.text('11/11/2026 às 09:05'), findsOneWidget);
      expect(find.text('12/11/2026 às 09:05'), findsOneWidget);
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
          overrides: [reparaRepositoryProvider.overrideWithValue(repo)],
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
        location: '/protocolos/7K2MQ9XT',
      );

      expect(find.byType(AppErrorView), findsOneWidget);
      expect(
        find.textContaining('Não encontramos um protocolo com este código'),
        findsOneWidget,
      );
      // Repetir só aceleraria o bloqueio do servidor: sem "Tentar novamente".
      expect(find.text('Tentar novamente'), findsNothing);
      expect(find.byKey(ProtocolDetailPage.copyKey), findsNothing);
    });

    testWidgets('limite de requisições (429) mostra a espera e não oferece '
        'repetir', (tester) async {
      final repo = _FakeRepository([
        const ReparaFailure.limiteExcedido(
          message: 'Muitas tentativas. Aguarde 30 s.',
          retryAfter: Duration(seconds: 30),
        ),
      ]);
      await _open(tester, repo: repo);

      expect(find.text('Muitas tentativas. Aguarde 30 s.'), findsOneWidget);
      expect(find.text('Tentar novamente'), findsNothing);
      expect(repo.chamadas, 1);
    });

    testWidgets('sem demandaId não há "Ver no mapa" (consulta real)', (
      tester,
    ) async {
      await _open(
        tester,
        repo: _FakeRepository([_acompanhamento(demandaId: null)]),
      );

      expect(find.byKey(ProtocolDetailPage.copyKey), findsOneWidget);
      expect(_verNoMapa, findsNothing);
      expect(find.text('Ver no mapa'), findsNothing);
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
        .widget<DemandMarker>(pinoDaDemanda(id, skipOffstage: false))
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
      expect(selecionado(tester, 'd-002'), isFalse);
    });

    testWidgets('abre a ficha da demanda sobre o mapa e fechar a limpa', (
      tester,
    ) async {
      await abrirPeloMapa(tester, demandaId: 'd-003');
      expect(find.byType(DemandSheet), findsNothing);

      await tester.ensureVisible(_verNoMapa);
      await tester.tap(_verNoMapa);
      await tester.pumpAndSettle();

      expect(find.byType(DemandSheet), findsOneWidget);
      expect(find.byKey(MapPage.scrimKey), findsOneWidget);
      expect(
        tester.widget<DemandSheet>(find.byType(DemandSheet)).demanda.id,
        'd-003',
      );
      expect(selecionado(tester, 'd-003'), isTrue);

      await tester.tap(find.byKey(DemandSheet.fecharKey));
      await tester.pumpAndSettle();

      expect(find.byType(DemandSheet), findsNothing);
      expect(selecionado(tester, 'd-003'), isFalse);
    });

    testWidgets('demanda fora da lista do mapa: só abre o mapa, sem '
        'selecionar nada', (tester) async {
      await abrirPeloMapa(tester, demandaId: 'demo-dem-000001');

      await tester.ensureVisible(_verNoMapa);
      await tester.tap(_verNoMapa);
      await tester.pumpAndSettle();

      expect(find.byType(MapPage), findsOneWidget);
      final marcadores = pinosNoMapa(tester);
      expect(marcadores, isNotEmpty);
      expect(marcadores.any((m) => m.marker.selected), isFalse);
      expect(find.byType(DemandSheet), findsNothing);
    });
  });

  group('navegação', () {
    testWidgets('voltar do detalhe aberto pela lista retorna à lista com a '
        'nav', (tester) async {
      final repo = _FakeRepository([_acompanhamento()])
        ..minhas = [
          OcorrenciaResumo(
            codigo: _codigo,
            statusOcorrencia: StatusOcorrencia.novaDemanda,
            statusDemanda: StatusDemanda.aberta,
            categoria: _buraco,
            criadoEm: _base,
            atualizadoEm: _base,
          ),
        ];
      await _open(tester, repo: repo, location: AppRoutes.protocolos);
      expect(find.byType(NavigationBar), findsOneWidget);

      await tester.tap(find.text(formatarCodigo(_codigo)));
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
      expect(
        label,
        startsWith('Código do protocolo: R P R traço 0 0 0 0 traço 0 0 0 1'),
      );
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

    for (final sd in [StatusDemanda.aberta, StatusDemanda.resolvida]) {
      testWidgets('sem overflow em 360x640 com texto 1.3x (${sd.name}, '
          'copiado)', (tester) async {
        _mockClipboard(tester);
        await _open(
          tester,
          repo: _FakeRepository([_acompanhamento(sd: sd)]),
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
