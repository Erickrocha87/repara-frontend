import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:repara/app/router/app_routes.dart';
import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';
import 'package:repara/core/widgets/primary_button.dart';
import 'package:repara/features/map/application/localizacao_perguntada_controller.dart';
import 'package:repara/features/map/application/map_origin_controller.dart';
import 'package:repara/features/map/application/map_origin_state.dart';
import 'package:repara/features/report/application/report_providers.dart';
import 'package:repara/features/report/data/location_service.dart';

/// Tela "Pedir localização" (design m12): logo depois de Entrar, em tela
/// cheia, sem abas.
///
/// No primeiro frame consulta a permissão SEM abrir o diálogo do SO (botões
/// desabilitados até a resposta, AC-3): concedida vai direto ao mapa; negada
/// permanentemente vai ao mapa já em "Sem localização"; ainda pedível mostra a
/// tela. Uma falha na consulta conta como "ainda pedível" (a tela aparece e a
/// falha é reportada, sem detalhes na UI).
///
/// "Permitir localização" é o único ponto desta tela que abre o diálogo do SO
/// (AC-4); "Agora não" e o voltar do sistema levam ao mapa em "Sem
/// localização" (recusou) sem ler a localização (AC-5). Sair desta tela marca
/// `localizacaoPerguntadaProvider`: ela não volta nesta execução.
///
/// Nenhuma coordenada passa por aqui: só o resultado da permissão.
class LocationPromptPage extends ConsumerStatefulWidget {
  const LocationPromptPage({super.key});

  static const permitirKey = Key('localizacao-permitir');
  static const agoraNaoKey = Key('localizacao-agora-nao');

  static const String titulo = 'Ver os problemas perto de você';
  static const String texto =
      'O Repara usa sua localização para abrir o mapa onde você está e marcar '
      'o lugar exato do problema.';
  static const String ajuda =
      'Usamos só enquanto o app está aberto. Não guardamos seu trajeto.';
  static const String permitirLabel = 'Permitir localização';
  static const String agoraNaoLabel = 'Agora não';

  @override
  ConsumerState<LocationPromptPage> createState() => _LocationPromptPageState();
}

class _LocationPromptPageState extends ConsumerState<LocationPromptPage> {
  /// Até a consulta sem diálogo responder, os botões ficam desabilitados.
  bool _consultando = true;

  /// Diálogo do SO aberto: "Permitir" mostra carregando e não aceita outro toque.
  bool _pedindo = false;

  /// Já saiu para o mapa (evita navegar duas vezes).
  bool _saiu = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_consultar());
    });
  }

  Future<void> _consultar() async {
    PermissaoLocalizacao? permissao;
    try {
      permissao = await ref.read(locationServiceProvider).permissao();
    } on Object catch (error, stackTrace) {
      // Sem resposta: trata como "ainda pedível" e mostra a tela.
      _reportar(error, stackTrace, 'while checking location permission');
    }
    if (!mounted || _saiu) return;
    switch (permissao) {
      case PermissaoLocalizacao.concedida:
        _irAoMapa();
      case PermissaoLocalizacao.negadaPermanente:
        _irAoMapa(
          semLocalizacao: MapMotivoSemLocalizacao.permissaoNegadaPermanente,
        );
      case PermissaoLocalizacao.negada || null:
        setState(() => _consultando = false);
    }
  }

  Future<void> _permitir() async {
    if (_pedindo || _consultando || _saiu) return;
    setState(() => _pedindo = true);
    MapMotivoSemLocalizacao? motivo;
    try {
      final resultado = await ref
          .read(locationServiceProvider)
          .pedirPermissao();
      motivo = switch (resultado) {
        // A leitura do mapa trata o serviço desligado (AC-4).
        PermissaoLocalizacao.concedida => null,
        PermissaoLocalizacao.negada => MapMotivoSemLocalizacao.permissaoNegada,
        PermissaoLocalizacao.negadaPermanente =>
          MapMotivoSemLocalizacao.permissaoNegadaPermanente,
      };
    } on Object catch (error, stackTrace) {
      _reportar(error, stackTrace, 'while requesting location permission');
      motivo = MapMotivoSemLocalizacao.indisponivel;
    }
    if (!mounted || _saiu) return;
    _irAoMapa(semLocalizacao: motivo);
  }

  void _agoraNao() {
    if (_pedindo || _saiu) return;
    // Sem leitura: só marca "recusou" (AC-5).
    ref.read(mapOriginControllerProvider.notifier).recusar();
    _irAoMapa();
  }

  void _irAoMapa({MapMotivoSemLocalizacao? semLocalizacao}) {
    _saiu = true;
    if (semLocalizacao != null) {
      ref
          .read(mapOriginControllerProvider.notifier)
          .semLocalizacao(semLocalizacao);
    }
    ref.read(localizacaoPerguntadaProvider.notifier).marcar();
    context.go(AppRoutes.map);
  }

  void _reportar(Object error, StackTrace stackTrace, String contexto) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        library: 'repara map',
        context: ErrorDescription(contexto),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final habilitado = !_consultando && !_saiu;
    return PopScope(
      canPop: false,
      // Voltar do sistema equivale a "Agora não" (AC-5).
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_consultando) _agoraNao();
      },
      child: Scaffold(
        backgroundColor: ReparaColors.surface,
        body: SafeArea(
          minimum: const EdgeInsets.only(bottom: ReparaSpacing.xl),
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: ReparaSpacing.xl),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: ReparaSpacing.xl),
                      child: Center(child: _Halo()),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            LocationPromptPage.titulo,
                            style: textTheme.displayLarge,
                          ),
                        ),
                        const SizedBox(height: ReparaSpacing.md),
                        Text(
                          LocationPromptPage.texto,
                          style: ReparaTypography.body.copyWith(
                            color: ReparaColors.inkMuted,
                          ),
                        ),
                        const SizedBox(height: ReparaSpacing.md),
                        Row(
                          children: [
                            const ExcludeSemantics(
                              child: Icon(
                                Icons.lock_outline,
                                size: ReparaSizes.iconXs,
                                color: ReparaColors.inkFaint,
                              ),
                            ),
                            const SizedBox(width: ReparaSpacing.xs),
                            Expanded(
                              child: Text(
                                LocationPromptPage.ajuda,
                                style: ReparaTypography.bodySmall.copyWith(
                                  color: ReparaColors.inkFaint,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: ReparaSpacing.xl),
                        PrimaryButton(
                          key: LocationPromptPage.permitirKey,
                          label: LocationPromptPage.permitirLabel,
                          icon: Icons.my_location,
                          variant: PrimaryButtonVariant.flow,
                          expand: true,
                          isLoading: _pedindo,
                          onPressed: habilitado
                              ? () => unawaited(_permitir())
                              : null,
                        ),
                        const SizedBox(height: ReparaSpacing.sm),
                        TextButton(
                          key: LocationPromptPage.agoraNaoKey,
                          onPressed: habilitado && !_pedindo ? _agoraNao : null,
                          style: TextButton.styleFrom(
                            minimumSize: const Size.fromHeight(
                              ReparaSizes.primaryButtonHeight,
                            ),
                            foregroundColor: ReparaColors.ink,
                            textStyle: ReparaTypography.title,
                          ),
                          child: const Text(LocationPromptPage.agoraNaoLabel),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Halo azul com o ícone de localização (design m12). Decorativo.
class _Halo extends StatelessWidget {
  const _Halo();

  static const double _externo = 200;
  static const double _interno = 128;
  static const double _centro = 72;
  static const double _icone = 36;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: _externo,
        child: Stack(
          alignment: Alignment.center,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: ReparaColors.userLocation.withValues(alpha: 0.07),
              ),
              child: const SizedBox.square(dimension: _externo),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: ReparaColors.userLocation.withValues(alpha: 0.12),
              ),
              child: const SizedBox.square(dimension: _interno),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: ReparaColors.surface,
                boxShadow: [
                  BoxShadow(
                    color: ReparaColors.ink.withValues(alpha: 0.35),
                    offset: const Offset(0, 10),
                    blurRadius: 24,
                    spreadRadius: -8,
                  ),
                ],
              ),
              child: const SizedBox.square(
                dimension: _centro,
                child: Icon(
                  Icons.my_location,
                  size: _icone,
                  color: ReparaColors.userLocation,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
