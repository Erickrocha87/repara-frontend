// Testes da aba Meus protocolos (AC-27, AC-28): lista paginada do repositório,
// estados, "Consultar código" e a bottom nav.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:repara/app/router/app_router.dart';
import 'package:repara/app/theme/app_theme.dart';
import 'package:repara/core/formatting/codigo_protocolo.dart';
import 'package:repara/core/widgets/app_error_view.dart';
import 'package:repara/core/widgets/app_skeleton.dart';
import 'package:repara/core/widgets/primary_button.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/data/mock/fixtures.dart';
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
import 'package:repara/features/report/application/report_providers.dart';
import 'package:repara/features/report/application/report_submission_state.dart';
import 'package:repara/features/report/domain/nova_ocorrencia_draft.dart';
import 'package:repara/features/report/domain/resultado_envio.dart';
import 'package:repara/features/report/presentation/pages/capture_page.dart';
import 'package:repara/features/tracking/application/espera_requisicao.dart';
import 'package:repara/features/tracking/domain/acompanhamento_demanda.dart';
import 'package:repara/features/tracking/domain/linha_do_tempo.dart';
import 'package:repara/features/tracking/domain/ocorrencia_resumo.dart';
import 'package:repara/features/tracking/presentation/pages/my_protocols_page.dart';
import 'package:repara/features/tracking/presentation/pages/protocol_detail_page.dart';

import '../../../../helpers/map_overrides.dart';
import '../../../../helpers/test_screen.dart';

const _novo = '00000002';
const _antigo = '00000001';

final Categoria _buraco = kFixturesCategorias.first;

OcorrenciaResumo _item(
  String codigo, {
  StatusOcorrencia so = StatusOcorrencia.novaDemanda,
  StatusDemanda? sd = StatusDemanda.aberta,
}) => OcorrenciaResumo(
  codigo: codigo,
  statusOcorrencia: so,
  statusDemanda: sd,
  categoria: _buraco,
  criadoEm: DateTime(2026, 11, 10, 9, 5),
  atualizadoEm: DateTime(2026, 11, 12, 9, 5),
);

PaginaOcorrencias _pagina(List<OcorrenciaResumo> itens, {String? proximo}) =>
    PaginaOcorrencias(itens: itens, proximoCursor: proximo);

/// Repositório fake: `minhasOcorrencias` responde pelo [roteiro] e o
/// `acompanhamento` registra os códigos consultados.
class _Repo implements ReparaRepository {
  _Repo(this.roteiro);

  final Future<PaginaOcorrencias> Function(int chamada, String? cursor) roteiro;
  final List<String?> cursores = [];
  final List<String> consultas = [];

  /// Quando definido, decide o resultado de cada consulta de código (pelo
  /// número da chamada, a partir de 0); senão a consulta sempre dá certo.
  Object? Function(int chamada)? falhaDaConsulta;

  @override
  Future<PaginaOcorrencias> minhasOcorrencias({String? cursor}) {
    final chamada = cursores.length;
    cursores.add(cursor);
    return roteiro(chamada, cursor);
  }

  @override
  Future<AcompanhamentoDemanda> acompanhamento(String codigo) async {
    final chamada = consultas.length;
    consultas.add(codigo);
    final falha = falhaDaConsulta?.call(chamada);
    if (falha != null) throw falha;
    return AcompanhamentoDemanda(
      codigo: codigo,
      statusOcorrencia: StatusOcorrencia.novaDemanda,
      statusDemanda: StatusDemanda.aberta,
      categoria: _buraco,
      criadoEm: DateTime(2026, 11, 10),
      atualizadoEm: DateTime(2026, 11, 11),
      minha: true,
      linhaDoTempo: const [
        EventoLinhaDoTempo(tipo: TipoEventoLinhaDoTempo.recebida),
      ],
    );
  }

  @override
  Future<List<Categoria>> categorias() => throw UnimplementedError();

  @override
  Future<DemandaDetalhe> demandaDetalhe(String id) =>
      throw UnimplementedError();

  @override
  Future<List<DemandaProxima>> demandasProximas({
    required Coordenada centro,
    double raioMetros = 2000,
  }) async => const <DemandaProxima>[];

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

_Repo _com(List<OcorrenciaResumo> itens, {String? proximo}) =>
    _Repo((_, _) async => _pagina(itens, proximo: proximo));

Future<ProviderContainer> _open(
  WidgetTester tester, {
  required ReparaRepository repo,
  Size size = kPhoneScreen,
  double textScale = 1.0,
  DateTime Function()? clock,
  // Com uma espera de 429 na tela há um timer periódico (contagem): o
  // `pumpAndSettle` não termina, então esses testes avançam com `pump`.
  bool settle = true,
}) async {
  useTestScreen(tester, size: size, textScale: textScale);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        // Sem rede nem plugin de localização (AC-20): tiles e GPS falsos.
        ...overridesDoMapa(),
        reparaRepositoryProvider.overrideWithValue(repo),
        if (clock != null) trackingClockProvider.overrideWithValue(clock),
      ],
      child: MaterialApp.router(
        theme: AppTheme.light,
        routerConfig: buildAppRouter(initialLocation: AppRoutes.protocolos),
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await _avancar(tester);
  }
  return ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
}

/// Avança alguns quadros (sem `pumpAndSettle`).
Future<void> _avancar(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

const _limite30s = ReparaFailure.limiteExcedido(
  message: 'Muitas tentativas seguidas.',
  retryAfter: Duration(seconds: 30),
);

void _expectMinTouchTarget(WidgetTester tester, Finder finder) {
  final size = tester.getSize(finder);
  expect(size.width, greaterThanOrEqualTo(48), reason: '$finder largura');
  expect(size.height, greaterThanOrEqualTo(48), reason: '$finder altura');
}

final _campo = find.byKey(MyProtocolsPage.lookupFieldKey);
final _consultar = find.byKey(MyProtocolsPage.lookupButtonKey);

void main() {
  group('vazio', () {
    testWidgets('explica de onde vêm os registros e mantém a consulta por '
        'código', (tester) async {
      await _open(tester, repo: _com(const []));

      expect(find.byType(MyProtocolsPage), findsOneWidget);
      expect(find.text('Nenhum protocolo ainda'), findsOneWidget);
      expect(find.textContaining('neste aparelho'), findsOneWidget);
      expect(find.byKey(MyProtocolsPage.registerKey), findsOneWidget);
      expect(_campo, findsOneWidget);
      expect(_consultar, findsOneWidget);
      // É uma aba: a bottom nav está presente.
      expect(find.byType(NavigationBar), findsOneWidget);
    });

    testWidgets('"Registrar ocorrência" abre a captura em tela cheia', (
      tester,
    ) async {
      await _open(tester, repo: _com(const []));

      await tester.ensureVisible(find.byKey(MyProtocolsPage.registerKey));
      await tester.tap(find.byKey(MyProtocolsPage.registerKey));
      await tester.pumpAndSettle();

      expect(find.byType(CapturePage), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
    });

    testWidgets('"Registrar ocorrência" reinicia o rascunho e o envio velhos', (
      tester,
    ) async {
      final container = await _open(tester, repo: _com(const []));
      // Sobras de um registro anterior: rascunho com texto e um envio que
      // falhou (rascunho incompleto), ou seja, estado diferente de ocioso.
      container
          .read(reportDraftControllerProvider.notifier)
          .definirDescricao('sobra de um registro anterior');
      await container
          .read(reportSubmissionControllerProvider.notifier)
          .carregarSemelhantes();
      expect(
        container.read(reportDraftControllerProvider).descricao,
        'sobra de um registro anterior',
      );
      expect(
        container.read(reportSubmissionControllerProvider),
        isA<FalhaEnvio>(),
      );

      await tester.ensureVisible(find.byKey(MyProtocolsPage.registerKey));
      await tester.tap(find.byKey(MyProtocolsPage.registerKey));
      await tester.pumpAndSettle();

      expect(find.byType(CapturePage), findsOneWidget);
      final draft = container.read(reportDraftControllerProvider);
      expect(draft.descricao, isEmpty);
      expect(draft.fotos, isEmpty);
      expect(draft.categoria, isNull);
      expect(
        container.read(reportSubmissionControllerProvider),
        isA<EnvioOcioso>(),
      );
    });

    testWidgets('sem overflow em 360x640 com texto 1.3x', (tester) async {
      await _open(
        tester,
        repo: _com(const []),
        size: kSmallPhoneScreen,
        textScale: 1.3,
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Nenhum protocolo ainda'), findsOneWidget);
    });
  });

  group('carregando e erro', () {
    testWidgets('carregando: skeleton com semântica, depois a lista', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final portao = Completer<PaginaOcorrencias>();
      useTestScreen(tester);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...overridesDoMapa(),
            reparaRepositoryProvider.overrideWithValue(
              _Repo((_, _) => portao.future),
            ),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light,
            routerConfig: buildAppRouter(initialLocation: AppRoutes.protocolos),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.byKey(MyProtocolsPage.loadingKey), findsOneWidget);
      expect(find.byType(AppSkeleton), findsWidgets);
      expect(
        find.bySemanticsLabel(MyProtocolsPage.loadingLabel),
        findsOneWidget,
      );
      expect(find.text('Nenhum protocolo ainda'), findsNothing);

      portao.complete(_pagina([_item(_antigo)]));
      await tester.pumpAndSettle();
      expect(find.byKey(MyProtocolsPage.loadingKey), findsNothing);
      expect(find.text(formatarCodigo(_antigo)), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('erro mostra mensagem curada e "Tentar novamente" refaz o '
        'pedido', (tester) async {
      final repo = _Repo(
        (n, _) async => n == 0
            ? throw const ReparaFailure.dadosIndisponiveis(
                message: 'Seus registros agora não carregam.',
              )
            : _pagina([_item(_antigo)]),
      );
      await _open(tester, repo: repo);

      expect(find.byType(AppErrorView), findsOneWidget);
      expect(find.text('Seus registros agora não carregam.'), findsOneWidget);
      expect(_campo, findsOneWidget, reason: 'a consulta por código continua');

      await tester.tap(find.text('Tentar novamente'));
      await tester.pumpAndSettle();

      expect(repo.cursores, [null, null]);
      expect(find.byType(AppErrorView), findsNothing);
      expect(find.text(formatarCodigo(_antigo)), findsOneWidget);
    });

    testWidgets('exceção inesperada não vaza texto cru', (tester) async {
      await _open(
        tester,
        repo: _Repo((_, _) async => throw StateError('segredo-interno-123')),
      );

      expect(find.text(MyProtocolsPage.genericError), findsOneWidget);
      expect(find.textContaining('segredo-interno'), findsNothing);
    });

    testWidgets('modo real sem a rota pronta: erro tipado, nada de códigos '
        'locais como se fossem reais', (tester) async {
      final repo = _Repo(
        (_, _) async => throw const ReparaFailure.dadosIndisponiveis(
          message: 'Seus registros ainda não estão disponíveis nesta versão.',
        ),
      );
      await _open(tester, repo: repo);

      expect(
        find.text('Seus registros ainda não estão disponíveis nesta versão.'),
        findsOneWidget,
      );
      expect(find.text(formatarCodigo('7K2MQ9XT')), findsNothing);
    });
  });

  group('lista', () {
    testWidgets('mostra os registros na ordem do servidor, com categoria e '
        'etapa', (tester) async {
      await _open(
        tester,
        repo: _com([
          _item(_novo, so: StatusOcorrencia.recebida, sd: null),
          _item(_antigo, sd: StatusDemanda.resolvida),
        ]),
      );

      expect(find.text('Nenhum protocolo ainda'), findsNothing);
      expect(find.text(formatarCodigo(_novo)), findsOneWidget);
      expect(find.text(formatarCodigo(_antigo)), findsOneWidget);
      expect(
        tester.getTopLeft(find.text(formatarCodigo(_novo))).dy,
        lessThan(tester.getTopLeft(find.text(formatarCodigo(_antigo))).dy),
      );
      expect(find.textContaining('${_buraco.nome} · Recebido'), findsOneWidget);
      expect(
        find.textContaining('${_buraco.nome} · Resolvida'),
        findsOneWidget,
      );
      expect(find.textContaining('Encaminhada'), findsNothing);
      expect(find.byType(NavigationBar), findsOneWidget);
      // Última página: sem "Carregar mais".
      expect(find.byKey(MyProtocolsPage.loadMoreKey), findsNothing);
    });

    testWidgets('tocar num registro abre o acompanhamento em tela cheia', (
      tester,
    ) async {
      await _open(tester, repo: _com([_item(_novo), _item(_antigo)]));

      await tester.tap(find.byKey(MyProtocolsPage.itemKey(_antigo)));
      await tester.pumpAndSettle();

      expect(find.byType(ProtocolDetailPage), findsOneWidget);
      expect(
        tester
            .widget<ProtocolDetailPage>(find.byType(ProtocolDetailPage))
            .codigo,
        _antigo,
      );
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.byType(MapPage), findsNothing);
    });

    testWidgets('cada item é um botão de pelo menos 48 dp, lido '
        'caractere a caractere, com categoria e situação', (tester) async {
      final semantics = tester.ensureSemantics();
      await _open(tester, repo: _com([_item(_novo)]));

      final item = find.byKey(MyProtocolsPage.itemKey(_novo));
      _expectMinTouchTarget(tester, item);
      final data = tester.getSemantics(item).getSemanticsData();
      expect(data.label, contains('R P R traço 0 0 0 0 traço 0 0 0 '));
      expect(data.label, contains(_buraco.nome));
      expect(data.label, contains('situação: Demanda aberta'));
      expect(data.flagsCollection.isButton, isTrue);
      semantics.dispose();
    });

    testWidgets('sem overflow em 360x640 com texto 1.3x e vários registros', (
      tester,
    ) async {
      await _open(
        tester,
        repo: _com([for (var i = 9; i >= 1; i--) _item('0000000$i')]),
        size: kSmallPhoneScreen,
        textScale: 1.3,
      );

      expect(tester.takeException(), isNull);
      expect(find.byKey(MyProtocolsPage.lookupFieldKey), findsOneWidget);
    });
  });

  group('paginação', () {
    testWidgets('"Carregar mais" pede a próxima página com o cursor opaco e '
        'some na última', (tester) async {
      final repo = _Repo(
        (n, _) async => n == 0
            ? _pagina([_item(_novo)], proximo: 'cursor-1')
            : _pagina([_item(_antigo)]),
      );
      await _open(tester, repo: repo);

      expect(find.byKey(MyProtocolsPage.loadMoreKey), findsOneWidget);
      await tester.ensureVisible(find.byKey(MyProtocolsPage.loadMoreKey));
      await tester.tap(find.byKey(MyProtocolsPage.loadMoreKey));
      await tester.pumpAndSettle();

      expect(repo.cursores, [null, 'cursor-1']);
      expect(find.text(formatarCodigo(_novo)), findsOneWidget);
      expect(find.text(formatarCodigo(_antigo)), findsOneWidget);
      expect(find.byKey(MyProtocolsPage.loadMoreKey), findsNothing);
    });

    testWidgets('carregando mais mostra o indicador e mantém a lista', (
      tester,
    ) async {
      final segunda = Completer<PaginaOcorrencias>();
      final repo = _Repo(
        (n, _) => n == 0
            ? Future.value(_pagina([_item(_novo)], proximo: 'cursor-1'))
            : segunda.future,
      );
      await _open(tester, repo: repo);

      await tester.ensureVisible(find.byKey(MyProtocolsPage.loadMoreKey));
      await tester.tap(find.byKey(MyProtocolsPage.loadMoreKey));
      await tester.pump();

      expect(find.byKey(MyProtocolsPage.loadingMoreKey), findsOneWidget);
      expect(find.byKey(MyProtocolsPage.loadMoreKey), findsNothing);
      expect(find.text(formatarCodigo(_novo)), findsOneWidget);

      segunda.complete(_pagina([_item(_antigo)]));
      await tester.pumpAndSettle();
      expect(find.byKey(MyProtocolsPage.loadingMoreKey), findsNothing);
    });

    testWidgets('erro ao carregar mais mantém a lista e oferece tentar de '
        'novo', (tester) async {
      final repo = _Repo((n, _) async {
        if (n == 0) return _pagina([_item(_novo)], proximo: 'cursor-1');
        if (n == 1) {
          throw const ReparaFailure.semConexao(message: 'Sem conexão.');
        }
        return _pagina([_item(_antigo)]);
      });
      await _open(tester, repo: repo);

      await tester.ensureVisible(find.byKey(MyProtocolsPage.loadMoreKey));
      await tester.tap(find.byKey(MyProtocolsPage.loadMoreKey));
      await tester.pumpAndSettle();

      expect(find.byKey(MyProtocolsPage.loadMoreErrorKey), findsOneWidget);
      expect(find.textContaining('Sem conexão.'), findsOneWidget);
      expect(find.text(formatarCodigo(_novo)), findsOneWidget);
      expect(find.byType(AppErrorView), findsNothing);

      await tester.ensureVisible(find.byKey(MyProtocolsPage.loadMoreKey));
      await tester.tap(find.text('Tentar novamente'));
      await tester.pumpAndSettle();

      expect(find.byKey(MyProtocolsPage.loadMoreErrorKey), findsNothing);
      expect(find.text(formatarCodigo(_antigo)), findsOneWidget);
      expect(repo.cursores, [null, 'cursor-1', 'cursor-1']);
    });

    testWidgets('rolar até o fim carrega a próxima página sozinho', (
      tester,
    ) async {
      final repo = _Repo(
        (n, _) async => n == 0
            ? _pagina([
                for (var i = 12; i >= 1; i--)
                  _item('0000000${i.toRadixString(16).toUpperCase()}'),
              ], proximo: 'cursor-1')
            : _pagina([_item('ZZZZZZZZ')]),
      );
      await _open(tester, repo: repo);
      expect(repo.cursores, [null]);

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -3000));
      await tester.pumpAndSettle();

      expect(repo.cursores, [null, 'cursor-1']);
    });

    testWidgets('puxar para baixo atualiza a primeira página', (tester) async {
      final repo = _Repo(
        (n, _) async => _pagina([_item(n == 0 ? _antigo : _novo)]),
      );
      await _open(tester, repo: repo);
      expect(find.text(formatarCodigo(_antigo)), findsOneWidget);

      await tester.fling(
        find.byType(CustomScrollView),
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();

      expect(repo.cursores, [null, null]);
      expect(find.text(formatarCodigo(_novo)), findsOneWidget);
      expect(find.text(formatarCodigo(_antigo)), findsNothing);
    });
  });

  group('Consultar código', () {
    testWidgets('código inválido mostra o aviso e não abre nem consulta', (
      tester,
    ) async {
      final repo = _com(const []);
      await _open(tester, repo: repo);

      await tester.enterText(_campo, 'REP-DEMO-1');
      await tester.ensureVisible(_consultar);
      await tester.tap(_consultar);
      await tester.pumpAndSettle();

      expect(find.text(MyProtocolsPage.lookupInvalid), findsOneWidget);
      expect(find.byType(ProtocolDetailPage), findsNothing);
      expect(repo.consultas, isEmpty);
    });

    testWidgets('campo vazio também é inválido', (tester) async {
      await _open(tester, repo: _com(const []));

      await tester.ensureVisible(_consultar);
      await tester.tap(_consultar);
      await tester.pumpAndSettle();

      expect(find.text(MyProtocolsPage.lookupInvalid), findsOneWidget);
      expect(find.byType(ProtocolDetailPage), findsNothing);
    });

    testWidgets('digitar de novo limpa o aviso', (tester) async {
      await _open(tester, repo: _com(const []));
      await tester.enterText(_campo, 'x');
      await tester.ensureVisible(_consultar);
      await tester.tap(_consultar);
      await tester.pump();
      expect(find.text(MyProtocolsPage.lookupInvalid), findsOneWidget);

      await tester.enterText(_campo, 'xy');
      await tester.pump();

      expect(find.text(MyProtocolsPage.lookupInvalid), findsNothing);
    });

    testWidgets('forma de exibição abre o acompanhamento na forma canônica', (
      tester,
    ) async {
      final repo = _com(const []);
      await _open(tester, repo: repo);

      await tester.enterText(_campo, ' rpr-7k2m-q9xt ');
      await tester.ensureVisible(_consultar);
      await tester.tap(_consultar);
      await tester.pumpAndSettle();

      expect(find.byType(ProtocolDetailPage), findsOneWidget);
      expect(
        tester
            .widget<ProtocolDetailPage>(find.byType(ProtocolDetailPage))
            .codigo,
        '7K2MQ9XT',
      );
      expect(repo.consultas, ['7K2MQ9XT']);
    });

    testWidgets('enviar pelo teclado também consulta', (tester) async {
      final repo = _com(const []);
      await _open(tester, repo: repo);

      await tester.enterText(_campo, '7K2MQ9XT');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();

      expect(repo.consultas, ['7K2MQ9XT']);
    });

    testWidgets('desabilitado enquanto o acompanhamento está aberto e '
        'habilitado ao voltar', (tester) async {
      final repo = _com(const []);
      await _open(tester, repo: repo);

      await tester.enterText(_campo, '7K2MQ9XT');
      await tester.ensureVisible(_consultar);
      await tester.tap(_consultar);
      await tester.pumpAndSettle();
      expect(find.byType(ProtocolDetailPage), findsOneWidget);

      // A página de baixo segue montada: o botão está desabilitado.
      final botao = tester.widget<PrimaryButton>(
        find.byKey(MyProtocolsPage.lookupButtonKey, skipOffstage: false),
      );
      expect(botao.onPressed, isNull);
      expect(botao.isLoading, isTrue);

      await tester.tap(find.byTooltip('Voltar'));
      await tester.pumpAndSettle();

      expect(find.byType(MyProtocolsPage), findsOneWidget);
      final depois = tester.widget<PrimaryButton>(_consultar);
      expect(depois.onPressed, isNotNull);
      expect(depois.isLoading, isFalse);
    });

    testWidgets('campo e botão são acessíveis (48 dp) e sem overflow em '
        '360x640 com texto 1.3x', (tester) async {
      await _open(
        tester,
        repo: _com(const []),
        size: kSmallPhoneScreen,
        textScale: 1.3,
      );

      await tester.ensureVisible(_consultar);
      _expectMinTouchTarget(tester, _consultar);
      expect(tester.takeException(), isNull);
    });
  });

  group('Consultar código: evitar o bloqueio do servidor', () {
    const naoEncontrado = ReparaFailure.naoEncontrado(
      message: 'Protocolo não encontrado.',
    );
    final aviso = find.byKey(MyProtocolsPage.lookupWarningKey);

    Future<void> consultaEVolta(WidgetTester tester, String codigo) async {
      await tester.enterText(_campo, codigo);
      await tester.ensureVisible(_consultar);
      await tester.tap(_consultar);
      await tester.pumpAndSettle();
      expect(find.byType(ProtocolDetailPage), findsOneWidget);
      await tester.tap(find.byTooltip('Voltar'));
      await tester.pumpAndSettle();
    }

    testWidgets('avisa depois de 3 códigos seguidos não encontrados, não '
        'antes', (tester) async {
      final repo = _com(const [])..falhaDaConsulta = (_) => naoEncontrado;
      await _open(tester, repo: repo);

      await consultaEVolta(tester, '00000001');
      await consultaEVolta(tester, '00000002');
      expect(aviso, findsNothing, reason: 'só 2 falhas');

      await consultaEVolta(tester, '00000003');

      expect(aviso, findsOneWidget);
      expect(find.text(MyProtocolsPage.lookupWarning), findsOneWidget);
      expect(
        tester.widget<PrimaryButton>(_consultar).onPressed,
        isNotNull,
        reason: 'o aviso não bloqueia a consulta',
      );
    });

    testWidgets('uma consulta bem-sucedida zera a contagem e some o aviso', (
      tester,
    ) async {
      final repo = _com(const [])
        ..falhaDaConsulta = (n) => n < 3 ? naoEncontrado : null;
      await _open(tester, repo: repo);

      await consultaEVolta(tester, '00000001');
      await consultaEVolta(tester, '00000002');
      await consultaEVolta(tester, '00000003');
      expect(aviso, findsOneWidget);

      await consultaEVolta(tester, '00000004');
      expect(aviso, findsNothing);

      // A contagem recomeçou: duas falhas novas ainda não avisam.
      repo.falhaDaConsulta = (_) => naoEncontrado;
      await consultaEVolta(tester, '00000005');
      await consultaEVolta(tester, '00000006');
      expect(aviso, findsNothing);
    });

    testWidgets('falha de rede não conta para o aviso', (tester) async {
      final repo = _com(const [])
        ..falhaDaConsulta = (_) =>
            const ReparaFailure.semConexao(message: 'Sem conexão.');
      await _open(tester, repo: repo);

      for (var i = 1; i <= 4; i++) {
        await consultaEVolta(tester, '0000000$i');
      }

      expect(aviso, findsNothing);
    });

    testWidgets('429 desabilita "Consultar" e mostra a espera até o '
        'retryAfter', (tester) async {
      var agora = DateTime(2026, 11, 20, 12);
      final repo = _com(const [])..falhaDaConsulta = (_) => _limite30s;
      await _open(tester, repo: repo, clock: () => agora, settle: false);

      await tester.enterText(_campo, '00000001');
      await tester.ensureVisible(_consultar);
      await tester.tap(_consultar);
      await _avancar(tester);
      await tester.tap(find.byTooltip('Voltar'));
      await _avancar(tester);

      expect(find.byType(MyProtocolsPage), findsOneWidget);
      expect(tester.widget<PrimaryButton>(_consultar).onPressed, isNull);
      expect(
        tester.widget<Text>(find.byKey(MyProtocolsPage.lookupWaitKey)).data,
        'Aguarde 30 s para tentar de novo.',
      );
      expect(repo.consultas, ['00000001']);

      // Enter no teclado também não consulta durante a espera.
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await _avancar(tester);
      expect(repo.consultas, hasLength(1));

      // Passada a espera, volta a habilitar.
      agora = agora.add(const Duration(seconds: 31));
      await tester.pump(const Duration(seconds: 1));

      expect(tester.widget<PrimaryButton>(_consultar).onPressed, isNotNull);
      expect(find.byKey(MyProtocolsPage.lookupWaitKey), findsNothing);
    });
  });

  group('429 na lista: sem "Tentar novamente" durante a espera', () {
    testWidgets('primeira página: sem o botão e com a espera; depois dela o '
        'botão volta e refaz o pedido', (tester) async {
      var agora = DateTime(2026, 11, 20, 12);
      final repo = _Repo(
        (n, _) async => n == 0 ? throw _limite30s : _pagina([_item(_antigo)]),
      );
      await _open(tester, repo: repo, clock: () => agora, settle: false);

      expect(find.byType(AppErrorView), findsOneWidget);
      expect(find.textContaining('Aguarde 30 s'), findsOneWidget);
      expect(find.text('Tentar novamente'), findsNothing);

      // Puxar para baixo também não refaz o pedido durante a espera.
      await tester.fling(
        find.byType(CustomScrollView),
        const Offset(0, 400),
        1000,
      );
      await _avancar(tester);
      expect(repo.cursores, [null]);

      agora = agora.add(const Duration(seconds: 31));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Tentar novamente'), findsOneWidget);
      expect(find.textContaining('Aguarde'), findsNothing);

      await tester.tap(find.text('Tentar novamente'));
      await tester.pumpAndSettle();

      expect(repo.cursores, [null, null]);
      expect(find.text(formatarCodigo(_antigo)), findsOneWidget);
    });

    testWidgets('carregar mais: botão desabilitado com a espera e liberado '
        'depois dela', (tester) async {
      var agora = DateTime(2026, 11, 20, 12);
      final repo = _Repo((n, _) async {
        if (n == 0) return _pagina([_novo].map(_item).toList(), proximo: 'c1');
        if (n == 1) throw _limite30s;
        return _pagina([_item(_antigo)]);
      });
      await _open(tester, repo: repo, clock: () => agora);

      await tester.ensureVisible(find.byKey(MyProtocolsPage.loadMoreKey));
      await tester.tap(find.byKey(MyProtocolsPage.loadMoreKey));
      await _avancar(tester);

      expect(find.byKey(MyProtocolsPage.loadMoreErrorKey), findsOneWidget);
      expect(find.byKey(MyProtocolsPage.loadMoreWaitKey), findsOneWidget);
      expect(find.textContaining('Aguarde 30 s'), findsOneWidget);
      final botao = find.byKey(MyProtocolsPage.loadMoreKey);
      expect(tester.widget<PrimaryButton>(botao).onPressed, isNull);
      expect(find.text('Tentar novamente'), findsOneWidget);
      expect(repo.cursores, [null, 'c1']);

      agora = agora.add(const Duration(seconds: 31));
      await tester.pump(const Duration(seconds: 1));

      expect(tester.widget<PrimaryButton>(botao).onPressed, isNotNull);
      expect(find.byKey(MyProtocolsPage.loadMoreWaitKey), findsNothing);

      await tester.ensureVisible(botao);
      await tester.tap(botao);
      await tester.pumpAndSettle();
      expect(repo.cursores, [null, 'c1', 'c1']);
      expect(find.text(formatarCodigo(_antigo)), findsOneWidget);
    });
  });
}
