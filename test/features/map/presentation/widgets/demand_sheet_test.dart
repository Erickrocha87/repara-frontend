// Widget tests for DemandSheet (ficha, AC-14) and DemandListSheet (AC-7).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:repara/app/theme/app_theme.dart';
import 'package:repara/app/theme/tokens.dart';
import 'package:repara/core/widgets/status_chip.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/data/mock/mock_repara_repository.dart';
import 'package:repara/features/demands/data/mock/mock_scenario.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/entities/coordenada.dart';
import 'package:repara/features/demands/domain/entities/demanda_detalhe.dart';
import 'package:repara/features/demands/domain/entities/demanda_proxima.dart';
import 'package:repara/features/demands/domain/entities/mudanca_status.dart';
import 'package:repara/features/demands/domain/entities/status_demanda.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/demands/domain/repositories/repara_repository.dart';
import 'package:repara/features/map/presentation/widgets/demand_sheet.dart';

import '../../../../helpers/test_screen.dart';

const _buraco = Categoria(
  id: 1,
  codigo: 'BURACO',
  nome: 'Buraco na Via',
  raioMatchingMetros: 50,
);
const _esgoto = Categoria(
  id: 2,
  codigo: 'ESGOTO',
  nome: 'Esgoto a Céu Aberto',
  raioMatchingMetros: 100,
);

final _agora = DateTime(2026, 11, 18, 12);

DemandaProxima _demanda({
  String id = 'd-1',
  Categoria categoria = _buraco,
  int relatos = 7,
  int idadeDias = 12,
  StatusDemanda status = StatusDemanda.emAndamento,
  String? protocolo = 'SMMU 2026/018734',
  List<MudancaStatus>? historico,
  bool semEndereco = false,
  double distancia = 100,
}) {
  final criadoEm = _agora.subtract(Duration(days: idadeDias));
  return DemandaProxima(
    id: id,
    categoria: categoria,
    tituloExibicao: 'Título',
    enderecoFormatado: semEndereco ? null : 'Local de demonstração',
    relatos: relatos,
    distanciaMetros: distancia,
    status: status,
    posicaoMapa: const Coordenada(latitude: -30.03, longitude: -51.23),
    criadoEm: criadoEm,
    numeroProtocolo: protocolo,
    historico:
        historico ??
        [
          MudancaStatus(statusNovo: StatusDemanda.aberta, alteradoEm: criadoEm),
          MudancaStatus(
            statusAnterior: StatusDemanda.aberta,
            statusNovo: StatusDemanda.emAndamento,
            alteradoEm: criadoEm.add(const Duration(days: 2)),
          ),
        ],
  );
}

class _MockRepository extends Mock implements ReparaRepository {}

/// Detalhe coerente com a demanda da lista (histórico e protocolo).
DemandaDetalhe _detalheDe(DemandaProxima d) => DemandaDetalhe(
  id: d.id,
  categoria: d.categoria,
  status: d.status,
  relatos: d.relatos,
  posicao: d.posicaoMapa,
  criadoEm: d.criadoEm,
  numeroProtocolo: d.numeroProtocolo,
  historico: d.historico,
);

/// Repositório cujo `demandaDetalhe` devolve [detalhe] (padrão: o da demanda
/// do próprio [sheet]).
ReparaRepository _repositorio(Widget sheet, DemandaDetalhe? detalhe) {
  final repo = _MockRepository();
  final alvo =
      detalhe ?? (sheet is DemandSheet ? _detalheDe(sheet.demanda) : null);
  when(() => repo.demandaDetalhe(any())).thenAnswer(
    (_) async => alvo ?? (throw StateError('sem detalhe para este teste')),
  );
  return repo;
}

Future<void> _pump(
  WidgetTester tester,
  Widget sheet, {
  Size size = kPhoneScreen,
  double textScale = 1.0,
  bool disableAnimations = false,
  DemandaDetalhe? detalhe,
  ReparaRepository? repositorio,
  bool aguardar = true,
}) async {
  useTestScreen(tester, size: size, textScale: textScale);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        reparaRepositoryProvider.overrideWithValue(
          repositorio ?? _repositorio(sheet, detalhe),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(disableAnimations: disableAnimations),
          child: child!,
        ),
        home: Scaffold(
          body: Align(alignment: Alignment.bottomCenter, child: sheet),
        ),
      ),
    ),
  );
  if (aguardar) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

DemandSheet _ficha(
  DemandaProxima d, {
  VoidCallback? onFechar,
  VoidCallback? onTambemVi,
  double? maxHeight,
}) => DemandSheet(
  demanda: d,
  agora: _agora,
  onFechar: onFechar ?? () {},
  onTambemVi: onTambemVi ?? () {},
  maxHeight: maxHeight,
);

/// Canto superior esquerdo da moldura (a `Material` da ficha), já com a
/// translação da entrada e do arrasto; o próprio `DemandSheet` não os reflete.
Offset _topoDaMoldura(WidgetTester tester) => tester.getTopLeft(
  find
      .descendant(of: find.byType(DemandSheet), matching: find.byType(Material))
      .first,
);

Finder _em(Key chave, String texto) =>
    find.descendant(of: find.byKey(chave), matching: find.text(texto));

void main() {
  group('conteúdo', () {
    testWidgets('categoria, endereço de demonstração e nota', (tester) async {
      await _pump(tester, _ficha(_demanda()));

      expect(find.text('Buraco na Via'), findsOneWidget);
      expect(find.text('Local de demonstração'), findsOneWidget);
      expect(find.text('Também vi este problema'), findsOneWidget);
      expect(find.text('As fotos enviadas não ficam públicas.'), findsOne);
    });

    testWidgets('moldura com raio 28 no topo', (tester) async {
      await _pump(tester, _ficha(_demanda()));

      final material = tester.widget<Material>(
        find
            .descendant(
              of: find.byType(DemandSheet),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(
        material.shape,
        const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(ReparaRadii.sheet),
          ),
        ),
      );
    });

    testWidgets('relatos e dias no plural', (tester) async {
      await _pump(tester, _ficha(_demanda(relatos: 7, idadeDias: 12)));

      expect(_em(DemandSheet.relatosKey, '7'), findsOneWidget);
      expect(_em(DemandSheet.relatosKey, 'relatos de cidadãos'), findsOne);
      expect(_em(DemandSheet.diasKey, '12 dias'), findsOneWidget);
      expect(_em(DemandSheet.diasKey, 'desde o primeiro relato'), findsOne);
    });

    testWidgets('relato e dia no singular', (tester) async {
      await _pump(tester, _ficha(_demanda(relatos: 1, idadeDias: 1)));

      expect(_em(DemandSheet.relatosKey, '1'), findsOneWidget);
      expect(_em(DemandSheet.relatosKey, 'relato de cidadão'), findsOneWidget);
      expect(_em(DemandSheet.diasKey, '1 dia'), findsOneWidget);
    });

    testWidgets('zero dias vira "Hoje"', (tester) async {
      await _pump(tester, _ficha(_demanda(idadeDias: 0)));

      expect(_em(DemandSheet.diasKey, 'Hoje'), findsOneWidget);
      expect(_em(DemandSheet.diasKey, 'primeiro relato'), findsOneWidget);
      expect(find.textContaining('0 dias'), findsNothing);
    });

    testWidgets('os dias vêm do relógio injetado', (tester) async {
      final d = _demanda(idadeDias: 12);
      await _pump(
        tester,
        DemandSheet(
          demanda: d,
          agora: _agora.add(const Duration(days: 3)),
          onFechar: () {},
          onTambemVi: () {},
        ),
      );

      expect(_em(DemandSheet.diasKey, '15 dias'), findsOneWidget);
    });
  });

  group('linha do tempo (dd MMM)', () {
    testWidgets('mais recente primeiro: pill com data e, abaixo, o '
        'estado anterior', (tester) async {
      // criadoEm = 6 nov; andamento = 8 nov.
      await _pump(tester, _ficha(_demanda()));

      final linha = find.byKey(DemandSheet.linhaDoTempoKey);
      expect(
        find.descendant(of: linha, matching: find.byType(StatusChip)),
        findsOneWidget,
      );
      expect(
        tester
            .widget<StatusChip>(
              find.descendant(of: linha, matching: find.byType(StatusChip)),
            )
            .status,
        StatusDemanda.emAndamento,
      );
      expect(_em(DemandSheet.linhaDoTempoKey, 'Em andamento'), findsOne);
      expect(_em(DemandSheet.linhaDoTempoKey, '08 nov'), findsOneWidget);
      expect(_em(DemandSheet.linhaDoTempoKey, 'Aberta'), findsOneWidget);
      expect(_em(DemandSheet.linhaDoTempoKey, '06 nov'), findsOneWidget);
      final topoAndamento = tester.getTopLeft(
        find.byKey(const ValueKey('demand-sheet-step-0')),
      );
      final topoAberta = tester.getTopLeft(
        find.byKey(const ValueKey('demand-sheet-step-1')),
      );
      expect(topoAndamento.dy, lessThan(topoAberta.dy));
    });

    testWidgets('só aberta: um passo', (tester) async {
      final d = _demanda(
        status: StatusDemanda.aberta,
        protocolo: null,
        historico: [
          MudancaStatus(
            statusNovo: StatusDemanda.aberta,
            alteradoEm: DateTime(2026, 11, 6),
          ),
        ],
      );
      await _pump(tester, _ficha(d));

      expect(find.byKey(const ValueKey('demand-sheet-step-0')), findsOne);
      expect(find.byKey(const ValueKey('demand-sheet-step-1')), findsNothing);
      expect(_em(DemandSheet.linhaDoTempoKey, '06 nov'), findsOneWidget);
    });

    testWidgets('sem histórico: status atual na data de criação', (
      tester,
    ) async {
      final d = _demanda(
        status: StatusDemanda.aberta,
        protocolo: null,
        idadeDias: 3,
        historico: const [],
      );
      await _pump(tester, _ficha(d));

      expect(find.byKey(const ValueKey('demand-sheet-step-0')), findsOne);
      expect(_em(DemandSheet.linhaDoTempoKey, 'Aberta'), findsOneWidget);
      expect(_em(DemandSheet.linhaDoTempoKey, '15 nov'), findsOneWidget);
    });

    testWidgets('as entradas vêm da mais recente para a mais antiga', (
      tester,
    ) async {
      final d = _demanda();
      final entradas = DemandSheet.entradasDaLinhaDoTempo(_detalheDe(d));
      expect(entradas.map((e) => e.statusNovo), [
        StatusDemanda.emAndamento,
        StatusDemanda.aberta,
      ]);
    });
  });

  group('protocolo da prefeitura', () {
    testWidgets('com número: mostra o número', (tester) async {
      await _pump(tester, _ficha(_demanda(protocolo: 'SMMU 2026/018734')));

      expect(
        _em(DemandSheet.protocoloKey, 'Protocolo da prefeitura'),
        findsOne,
      );
      expect(_em(DemandSheet.protocoloKey, 'SMMU 2026/018734'), findsOne);
      expect(find.text('Ainda não emitido'), findsNothing);
    });

    testWidgets('sem número: "Ainda não emitido"', (tester) async {
      await _pump(tester, _ficha(_demanda(protocolo: null)));

      expect(
        _em(DemandSheet.protocoloKey, 'Protocolo da prefeitura'),
        findsOne,
      );
      expect(_em(DemandSheet.protocoloKey, 'Ainda não emitido'), findsOne);
    });
  });

  group('local (Q2)', () {
    testWidgets('sem endereço: "Local aproximado · N m", sem inventar', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _pump(
        tester,
        _ficha(_demanda(semEndereco: true, distancia: 342.6)),
      );

      expect(find.text('Local aproximado · 343 m'), findsOneWidget);
      expect(find.text('Local de demonstração'), findsNothing);
      expect(
        find.bySemanticsLabel(
          'Demanda: Buraco na Via, Local aproximado · 343 m',
        ),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('com endereço: mostra o endereço', (tester) async {
      await _pump(tester, _ficha(_demanda(distancia: 342.6)));

      expect(find.text('Local de demonstração'), findsOneWidget);
      expect(find.textContaining('Local aproximado'), findsNothing);
    });
  });

  group('detalhe: loading, erro e sucesso (AC-17)', () {
    testWidgets('loading: indicador e nada de histórico nem protocolo', (
      tester,
    ) async {
      final gate = Completer<DemandaDetalhe>();
      final repo = _MockRepository();
      when(() => repo.demandaDetalhe('d-1')).thenAnswer((_) => gate.future);
      await _pump(
        tester,
        _ficha(_demanda()),
        repositorio: repo,
        aguardar: false,
      );
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byKey(DemandSheet.carregandoKey), findsOneWidget);
      expect(find.byKey(DemandSheet.linhaDoTempoKey), findsNothing);
      expect(find.byKey(DemandSheet.protocoloKey), findsNothing);
      // O que vem da lista já aparece.
      expect(find.text('Buraco na Via'), findsOneWidget);
      expect(find.byKey(DemandSheet.tambemViKey), findsOneWidget);
      verify(() => repo.demandaDetalhe('d-1')).called(1);

      gate.complete(_detalheDe(_demanda()));
      await tester.pumpAndSettle();
      expect(find.byKey(DemandSheet.carregandoKey), findsNothing);
      expect(find.byKey(DemandSheet.linhaDoTempoKey), findsOneWidget);
    });

    testWidgets('sucesso: histórico e protocolo vêm do detalhe', (
      tester,
    ) async {
      // A lista não sabe nada; o detalhe traz histórico e protocolo.
      final lista = _demanda(protocolo: null, historico: const []);
      final detalhe = DemandaDetalhe(
        id: 'd-1',
        categoria: _buraco,
        status: StatusDemanda.resolvida,
        relatos: 7,
        posicao: const Coordenada(latitude: -30.03, longitude: -51.23),
        criadoEm: DateTime(2026, 11, 1),
        numeroProtocolo: 'SMMU 2026/000123',
        historico: [
          MudancaStatus(
            statusNovo: StatusDemanda.aberta,
            alteradoEm: DateTime(2026, 11, 1),
          ),
          MudancaStatus(
            statusAnterior: StatusDemanda.aberta,
            statusNovo: StatusDemanda.resolvida,
            alteradoEm: DateTime(2026, 11, 9),
          ),
        ],
      );
      await _pump(tester, _ficha(lista), detalhe: detalhe);

      expect(_em(DemandSheet.protocoloKey, 'SMMU 2026/000123'), findsOne);
      expect(_em(DemandSheet.linhaDoTempoKey, 'Resolvida'), findsOneWidget);
      expect(_em(DemandSheet.linhaDoTempoKey, '09 nov'), findsOneWidget);
      expect(_em(DemandSheet.linhaDoTempoKey, 'Aberta'), findsOneWidget);
      expect(_em(DemandSheet.linhaDoTempoKey, '01 nov'), findsOneWidget);
    });

    testWidgets('sucesso sem protocolo: "Ainda não emitido"', (tester) async {
      await _pump(tester, _ficha(_demanda(protocolo: null)));

      expect(_em(DemandSheet.protocoloKey, 'Ainda não emitido'), findsOne);
    });

    testWidgets('status desconhecido (nulo) sem histórico: sem passos, sem '
        'falha', (tester) async {
      final detalhe = DemandaDetalhe(
        id: 'd-1',
        categoria: _buraco,
        relatos: 7,
        posicao: const Coordenada(latitude: -30.03, longitude: -51.23),
        criadoEm: DateTime(2026, 11, 1),
        historico: const [],
      );
      await _pump(tester, _ficha(_demanda()), detalhe: detalhe);

      expect(tester.takeException(), isNull);
      expect(find.byKey(DemandSheet.linhaDoTempoKey), findsOneWidget);
      expect(find.byKey(const ValueKey('demand-sheet-step-0')), findsNothing);
      expect(_em(DemandSheet.protocoloKey, 'Ainda não emitido'), findsOne);
    });

    testWidgets('erro: mensagem do app e "Tentar novamente" busca de novo', (
      tester,
    ) async {
      final repo = _MockRepository();
      var chamadas = 0;
      when(() => repo.demandaDetalhe('d-1')).thenAnswer((_) async {
        chamadas++;
        if (chamadas == 1) {
          throw const ReparaFailure.semConexao(
            message: 'Sem conexão. Verifique a internet e tente novamente.',
          );
        }
        return _detalheDe(_demanda());
      });
      await _pump(tester, _ficha(_demanda()), repositorio: repo);

      expect(find.byKey(DemandSheet.erroKey), findsOneWidget);
      expect(
        find.text('Sem conexão. Verifique a internet e tente novamente.'),
        findsOneWidget,
      );
      expect(find.byKey(DemandSheet.linhaDoTempoKey), findsNothing);
      expect(find.byKey(DemandSheet.indisponivelKey), findsNothing);

      await tester.ensureVisible(find.byKey(DemandSheet.tentarNovamenteKey));
      await tester.tap(find.byKey(DemandSheet.tentarNovamenteKey));
      await tester.pumpAndSettle();

      expect(chamadas, 2);
      expect(find.byKey(DemandSheet.erroKey), findsNothing);
      expect(find.byKey(DemandSheet.linhaDoTempoKey), findsOneWidget);
    });

    testWidgets('erro que não é ReparaFailure: texto genérico, sem expor a '
        'exceção', (tester) async {
      final repo = _MockRepository();
      when(() => repo.demandaDetalhe('d-1'))
          .thenAnswer((_) async => throw StateError('segredo interno'));
      await _pump(tester, _ficha(_demanda()), repositorio: repo);

      expect(find.text(DemandSheet.erroGenerico), findsOneWidget);
      expect(find.textContaining('segredo'), findsNothing);
      expect(find.byKey(DemandSheet.tentarNovamenteKey), findsOneWidget);
    });

    testWidgets('404: "Esta demanda não está mais disponível", sem retry', (
      tester,
    ) async {
      final repo = _MockRepository();
      when(() => repo.demandaDetalhe('d-1')).thenAnswer(
        (_) async => throw const ReparaFailure.naoEncontrado(
          message: 'texto do servidor que não deve aparecer',
        ),
      );
      await _pump(tester, _ficha(_demanda()), repositorio: repo);

      expect(
        find.text('Esta demanda não está mais disponível'),
        findsOneWidget,
      );
      expect(find.byKey(DemandSheet.indisponivelKey), findsOneWidget);
      expect(find.byKey(DemandSheet.tentarNovamenteKey), findsNothing);
      expect(find.textContaining('servidor'), findsNothing);
      expect(find.byKey(DemandSheet.linhaDoTempoKey), findsNothing);
    });

    testWidgets('com o mock: demanda das fixtures traz histórico e protocolo; '
        'id desconhecido vira 404; cenário error vira erro', (tester) async {
      final mock = MockReparaRepository(defaultDelay: Duration.zero);
      final conhecida = (await mock.demandasProximas(
        centro: const Coordenada(latitude: -30.0277, longitude: -51.2287),
      )).firstWhere((d) => d.numeroProtocolo != null);
      await _pump(tester, _ficha(conhecida), repositorio: mock);
      expect(
        _em(DemandSheet.protocoloKey, conhecida.numeroProtocolo!),
        findsOne,
      );
      expect(find.byKey(DemandSheet.linhaDoTempoKey), findsOneWidget);

      await _pump(
        tester,
        _ficha(_demanda(id: 'nao-existe')),
        repositorio: mock,
      );
      expect(find.byKey(DemandSheet.indisponivelKey), findsOneWidget);

      await _pump(
        tester,
        _ficha(conhecida),
        repositorio: MockReparaRepository(
          scenario: MockScenario.error,
          defaultDelay: Duration.zero,
        ),
      );
      expect(find.byKey(DemandSheet.erroKey), findsOneWidget);
      expect(find.byKey(DemandSheet.tentarNovamenteKey), findsOneWidget);
    });
  });

  group('ações', () {
    testWidgets('Fechar e "Também vi" chamam os callbacks', (tester) async {
      var fechou = 0;
      var tambemVi = 0;
      await _pump(
        tester,
        _ficha(
          _demanda(),
          onFechar: () => fechou++,
          onTambemVi: () => tambemVi++,
        ),
      );

      await tester.tap(find.byKey(DemandSheet.fecharKey));
      expect(fechou, 1);
      await tester.ensureVisible(find.byKey(DemandSheet.tambemViKey));
      await tester.tap(find.byKey(DemandSheet.tambemViKey));
      expect(tambemVi, 1);
    });

    testWidgets('arrastar o cabeçalho para baixo além do limite fecha', (
      tester,
    ) async {
      var fechou = 0;
      await _pump(tester, _ficha(_demanda(), onFechar: () => fechou++));

      await tester.drag(
        find.byKey(DemandSheet.arrastarKey),
        const Offset(0, 400),
      );
      await tester.pumpAndSettle();

      expect(fechou, 1);
    });

    testWidgets('arrasto curto não fecha e a ficha volta ao lugar', (
      tester,
    ) async {
      var fechou = 0;
      await _pump(tester, _ficha(_demanda(), onFechar: () => fechou++));
      final antes = _topoDaMoldura(tester);

      await tester.drag(
        find.byKey(DemandSheet.arrastarKey),
        const Offset(0, 20),
      );
      await tester.pumpAndSettle();

      expect(fechou, 0);
      expect(_topoDaMoldura(tester), antes);
    });

    testWidgets('arrastar para cima não fecha', (tester) async {
      var fechou = 0;
      await _pump(tester, _ficha(_demanda(), onFechar: () => fechou++));

      await tester.drag(
        find.byKey(DemandSheet.arrastarKey),
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();

      expect(fechou, 0);
    });
  });

  group('animação', () {
    testWidgets('com disableAnimations a ficha já nasce no lugar', (
      tester,
    ) async {
      useTestScreen(tester);
      final ficha = _ficha(_demanda());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            reparaRepositoryProvider.overrideWithValue(
              _repositorio(ficha, null),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: child!,
            ),
            home: Scaffold(
              body: Align(alignment: Alignment.bottomCenter, child: ficha),
            ),
          ),
        ),
      );

      // Sem pump extra: sem animação a ficha já ocupa o seu lugar.
      expect(_topoDaMoldura(tester).dy, lessThan(kPhoneScreen.height));
      expect(
        tester.getBottomLeft(find.byType(DemandSheet)).dy,
        kPhoneScreen.height,
      );
    });

    testWidgets('sem disableAnimations a ficha entra por baixo', (
      tester,
    ) async {
      useTestScreen(tester);
      final ficha = _ficha(_demanda());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            reparaRepositoryProvider.overrideWithValue(
              _repositorio(ficha, null),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: Align(alignment: Alignment.bottomCenter, child: ficha),
            ),
          ),
        ),
      );

      expect(
        _topoDaMoldura(tester).dy,
        greaterThanOrEqualTo(kPhoneScreen.height),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getBottomLeft(find.byType(DemandSheet)).dy,
        kPhoneScreen.height,
      );
    });
  });

  group('semântica', () {
    testWidgets('nomeia a ficha, os blocos, o protocolo e os botões', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _pump(tester, _ficha(_demanda()));

      expect(
        find.bySemanticsLabel('Demanda: Buraco na Via, Local de demonstração'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('7 relatos de cidadãos'), findsOneWidget);
      expect(
        find.bySemanticsLabel('12 dias desde o primeiro relato'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Protocolo da prefeitura: SMMU 2026/018734'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Em andamento, 08 nov'), findsOneWidget);
      expect(find.bySemanticsLabel('Aberta, 06 nov'), findsOneWidget);
      expect(
        tester
            .getSemantics(find.byKey(DemandSheet.fecharKey))
            .getSemanticsData()
            .tooltip,
        'Fechar',
      );
      semantics.dispose();
    });

    testWidgets('alvos de toque têm pelo menos 48 dp', (tester) async {
      await _pump(tester, _ficha(_demanda()));

      final fechar = tester.getSize(find.byKey(DemandSheet.fecharKey));
      expect(fechar.width, greaterThanOrEqualTo(48));
      expect(fechar.height, greaterThanOrEqualTo(48));
      final tambemVi = tester.getSize(find.byKey(DemandSheet.tambemViKey));
      expect(tambemVi.height, greaterThanOrEqualTo(48));
    });
  });

  group('360x640: sem overflow e com rolagem', () {
    for (final escala in [1.3, 2.0]) {
      testWidgets('ficha com texto x$escala', (tester) async {
        await _pump(
          tester,
          _ficha(_demanda(), maxHeight: 640 * 0.65),
          size: kSmallPhoneScreen,
          textScale: escala,
        );

        expect(tester.takeException(), isNull);
        final altura = tester.getSize(find.byType(DemandSheet)).height;
        expect(altura, lessThanOrEqualTo(640 * 0.65 + 0.01));

        // O fim do conteúdo (a nota) é alcançável pela rolagem.
        await tester.ensureVisible(find.text(DemandSheet.notaFotos));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text(DemandSheet.notaFotos), findsOneWidget);
      });
    }
  });

  group('DemandListSheet (modo lista)', () {
    final membros = [
      _demanda(id: 'a', relatos: 3, status: StatusDemanda.aberta),
      _demanda(id: 'b', categoria: _esgoto, relatos: 1),
    ];

    testWidgets('lista os membros com categoria, pill e relatos', (
      tester,
    ) async {
      await _pump(
        tester,
        DemandListSheet(membros: membros, onAbrir: (_) {}, onFechar: () {}),
      );

      expect(find.text('2 demandas nesta região'), findsOneWidget);
      expect(find.text('Buraco na Via'), findsOneWidget);
      expect(find.text('Esgoto a Céu Aberto'), findsOneWidget);
      expect(find.text('3 relatos'), findsOneWidget);
      expect(find.text('1 relato'), findsOneWidget);
      expect(find.byType(StatusChip), findsNWidgets(2));
      expect(
        tester
            .widgetList<StatusChip>(find.byType(StatusChip))
            .map((c) => c.status),
        [StatusDemanda.aberta, StatusDemanda.emAndamento],
      );
    });

    testWidgets('tocar num item chama onAbrir com o id', (tester) async {
      final abertos = <String>[];
      await _pump(
        tester,
        DemandListSheet(
          membros: membros,
          onAbrir: abertos.add,
          onFechar: () {},
        ),
      );

      await tester.tap(find.byKey(DemandListSheet.itemKey('b')));
      expect(abertos, ['b']);
    });

    testWidgets('Fechar e arrastar para baixo fecham', (tester) async {
      var fechou = 0;
      await _pump(
        tester,
        DemandListSheet(
          membros: membros,
          onAbrir: (_) {},
          onFechar: () => fechou++,
        ),
      );

      await tester.tap(find.byKey(DemandListSheet.fecharKey));
      expect(fechou, 1);
      await tester.drag(
        find.byKey(DemandListSheet.arrastarKey),
        const Offset(0, 400),
      );
      expect(fechou, 2);
    });

    testWidgets('semântica do item e alvo de 48 dp', (tester) async {
      final semantics = tester.ensureSemantics();
      await _pump(
        tester,
        DemandListSheet(membros: membros, onAbrir: (_) {}, onFechar: () {}),
      );

      expect(
        find.bySemanticsLabel(
          'Buraco na Via, Aberta, 3 relatos. Abrir detalhes',
        ),
        findsOneWidget,
      );
      final item = tester.getSize(find.byKey(DemandListSheet.itemKey('a')));
      expect(item.height, greaterThanOrEqualTo(48));
      semantics.dispose();
    });

    testWidgets('lista longa em 360x640 x2,0 rola sem overflow', (
      tester,
    ) async {
      final muitos = [
        for (var i = 0; i < 8; i++)
          _demanda(id: 'm$i', relatos: i + 1, status: StatusDemanda.aberta),
      ];
      await _pump(
        tester,
        DemandListSheet(
          membros: muitos,
          onAbrir: (_) {},
          onFechar: () {},
          maxHeight: 640 * 0.65,
        ),
        size: kSmallPhoneScreen,
        textScale: 2.0,
      );

      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.byKey(DemandListSheet.itemKey('m7')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
