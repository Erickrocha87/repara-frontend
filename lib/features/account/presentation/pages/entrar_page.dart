import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:repara/app/router/app_routes.dart';
import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';
import 'package:repara/features/account/application/account_providers.dart';
import 'package:repara/features/account/presentation/widgets/google_button.dart';
import 'package:repara/features/map/presentation/widgets/category_icon.dart';

/// Tela "Entrar" (design m01): a primeira tela ao abrir o app.
///
/// Só o acesso anônimo funciona: "Continuar sem conta" marca a sessão como
/// "passou pela entrada" (`AcessoController`) e vai ao mapa com `go`, então o
/// voltar do sistema no mapa não retorna a esta tela. "Continuar com o Google"
/// aparece como no design, mas NÃO há fluxo de login (sem pacote, sem contrato
/// de autenticação): tocar mostra o aviso [googleUnavailable] e não muda o
/// estado. Nada é pedido, guardado nem enviado.
class EntrarPage extends ConsumerStatefulWidget {
  const EntrarPage({super.key});

  static const googleKey = Key('entrar-google');
  static const anonymousKey = Key('entrar-sem-conta');
  static const googleNoticeKey = Key('entrar-google-aviso');

  static const String wordmark = 'Repara';
  static const String headline = 'Viu um problema na rua? Avise a prefeitura.';
  static const String subtitle =
      'Registre com foto e localização e acompanhe até a solução.';
  static const String googleLabel = GoogleButton.label;
  static const String anonymousLabel = 'Continuar sem conta';
  static const String help =
      'Sem conta, nenhum dado pessoal é pedido. Criar conta ainda não está '
      'disponível nesta versão de demonstração.';
  static const String googleUnavailable =
      'Entrar com Google ainda não está disponível nesta versão de '
      'demonstração.';

  @override
  ConsumerState<EntrarPage> createState() => _EntrarPageState();
}

class _EntrarPageState extends ConsumerState<EntrarPage> {
  bool _avisoGoogle = false;

  void _continuarSemConta() {
    ref.read(acessoControllerProvider.notifier).continuarSemEntrar();
    context.go(AppRoutes.map);
  }

  void _google() {
    // Sem fluxo de login: só informa. Não altera o acesso da sessão.
    setState(() => _avisoGoogle = true);
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: ReparaColors.surface,
      body: CustomScrollView(
        slivers: [
          const SliverToBoxAdapter(child: _EntrarHero()),
          SliverFillRemaining(
            hasScrollBody: false,
            child: SafeArea(
              top: false,
              minimum: const EdgeInsets.only(bottom: ReparaSpacing.xl),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: ReparaSpacing.xl,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const _Marca(),
                        const SizedBox(width: ReparaSpacing.sm),
                        Expanded(
                          child: Text(
                            EntrarPage.wordmark,
                            style: textTheme.titleLarge,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: ReparaSpacing.sm),
                    Semantics(
                      header: true,
                      child: Text(
                        EntrarPage.headline,
                        style: textTheme.displayLarge,
                      ),
                    ),
                    const SizedBox(height: ReparaSpacing.sm),
                    Text(
                      EntrarPage.subtitle,
                      style: ReparaTypography.body.copyWith(
                        color: ReparaColors.inkMuted,
                      ),
                    ),
                    const SizedBox(height: ReparaSpacing.xl),
                    const Spacer(),
                    GoogleButton(key: EntrarPage.googleKey, onPressed: _google),
                    if (_avisoGoogle) ...[
                      const SizedBox(height: ReparaSpacing.sm),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          EntrarPage.googleUnavailable,
                          key: EntrarPage.googleNoticeKey,
                          textAlign: TextAlign.center,
                          style: ReparaTypography.bodySmall.copyWith(
                            color: ReparaColors.error,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: ReparaSpacing.sm),
                    // OutlinedButton (e não PrimaryButton, que usa LayoutBuilder):
                    // o SliverFillRemaining mede dimensões intrínsecas.
                    OutlinedButton(
                      key: EntrarPage.anonymousKey,
                      onPressed: _continuarSemConta,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(
                          ReparaSizes.primaryButtonHeight,
                        ),
                        foregroundColor: ReparaColors.brandInk,
                        side: const BorderSide(
                          color: ReparaColors.brandPrimary,
                          width: ReparaSizes.outlineButtonBorderWidth,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            ReparaRadii.button,
                          ),
                        ),
                        textStyle: ReparaTypography.title,
                      ),
                      child: const Text(EntrarPage.anonymousLabel),
                    ),
                    const SizedBox(height: ReparaSpacing.sm),
                    Text(
                      EntrarPage.help,
                      textAlign: TextAlign.center,
                      style: ReparaTypography.bodySmall.copyWith(
                        color: ReparaColors.inkFaint,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Faixa decorativa no topo (design: recorte do mapa com pinos e fade para
/// branco). Fora da semântica: não informa nada.
class _EntrarHero extends StatelessWidget {
  const _EntrarHero();

  static const double _altura = 200;

  static const List<({String codigo, double x, double y})> _pinos = [
    (codigo: 'BURACO', x: 0.22, y: 0.45),
    (codigo: 'POSTE_CAIDO', x: 0.7, y: 0.3),
    (codigo: 'ESGOTO', x: 0.5, y: 0.7),
    (codigo: 'DEJETO', x: 0.86, y: 0.62),
  ];

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        height: _altura,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: ReparaColors.mapCanvas),
            for (final pino in _pinos)
              Align(
                alignment: Alignment(pino.x * 2 - 1, pino.y * 2 - 1),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: categoriaEstilo(pino.codigo).tint,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: ReparaColors.surface,
                      width: ReparaSizes.focusRingWidth,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(ReparaSpacing.xs),
                    child: CategoriaGlyph(codigo: pino.codigo, size: 20),
                  ),
                ),
              ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x00FFFFFF), ReparaColors.surface],
                  stops: [0.35, 1],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Selo da marca (design: quadrado verde com pino). Decorativo.
class _Marca extends StatelessWidget {
  const _Marca();

  @override
  Widget build(BuildContext context) {
    return const ExcludeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: ReparaColors.brandPrimary,
          borderRadius: BorderRadius.all(Radius.circular(ReparaRadii.md)),
        ),
        child: SizedBox.square(
          dimension: 34,
          child: Icon(
            Icons.location_on_outlined,
            size: 18,
            color: ReparaColors.onBrand,
          ),
        ),
      ),
    );
  }
}
