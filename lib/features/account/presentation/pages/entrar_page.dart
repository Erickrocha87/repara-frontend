import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:repara/app/router/app_routes.dart';
import 'package:repara/app/theme/tokens.dart';
import 'package:repara/app/theme/typography.dart';
import 'package:repara/core/config/app_config_providers.dart';
import 'package:repara/features/account/application/account_providers.dart';
import 'package:repara/features/account/application/conta_controller.dart';
import 'package:repara/features/account/application/conta_providers.dart';
import 'package:repara/features/account/presentation/widgets/google_button.dart';
import 'package:repara/features/map/presentation/widgets/demand_marker.dart';
import 'package:repara/features/tracking/presentation/widgets/espera_builder.dart';

/// Tela "Entrar" (design m01): a primeira tela ao abrir o app.
///
/// Só o acesso anônimo funciona: "Continuar sem conta" marca a sessão como
/// "passou pela entrada" (`AcessoController`) e vai com `go` à tela "Pedir
/// localização" (que segue ao mapa), então o voltar do sistema no mapa não
/// retorna a esta tela. "Continuar com o Google"
/// aparece como no design, mas NÃO há fluxo de login (sem pacote, sem contrato
/// de autenticação): tocar mostra o aviso [googleUnavailable] e não muda o
/// estado. Nada é pedido, guardado nem enviado.
class EntrarPage extends ConsumerStatefulWidget {
  const EntrarPage({super.key});

  static const googleKey = Key('entrar-google');
  static const anonymousKey = Key('entrar-sem-conta');
  static const googleNoticeKey = Key('entrar-google-aviso');
  static const googleEsperaKey = Key('entrar-google-espera');
  static const heroKey = Key('entrar-hero');

  static const String wordmark = 'Repara';
  static const String headline = 'Viu um problema na rua? Avise a prefeitura.';
  static const String subtitle =
      'Registre com foto e localização e acompanhe até a solução.';
  static const String googleLabel = GoogleButton.label;
  static const String anonymousLabel = 'Continuar sem conta';
  static const String help =
      'Sem conta, nenhum dado pessoal é pedido. Criar conta ainda não está '
      'disponível nesta versão de demonstração.';
  // Textos do modo real (sem a palavra "demonstração").
  static const String helpReal = 'Sem conta, nenhum dado pessoal é pedido.';
  static const String googleUnavailableReal =
      'Entrar com Google está indisponível nesta versão.';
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
    // "Pedir localização" (m12) decide se vai direto ao mapa (AC-3).
    context.go(AppRoutes.localizacao);
  }

  void _google() {
    final vincular = ref.read(googleDisponivelProvider)
        ? ref.read(vincularGoogleProvider)
        : null;
    if (vincular == null) {
      // Sem fluxo de login (modo demonstração, sem client id ou sem adapter):
      // só informa. Não altera o acesso da sessão.
      setState(() => _avisoGoogle = true);
      return;
    }
    unawaited(vincular());
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final real = !ref.watch(appConfigProvider).mockMode;
    final vinculo = ref.watch(vinculoGoogleControllerProvider);
    // Vínculo concluído: a pessoa passou pela entrada, como em "sem conta".
    ref.listen(vinculoGoogleControllerProvider, (_, atual) {
      if (atual is VinculoGoogleSucesso) _continuarSemConta();
    });
    final falhaGoogle = vinculo is VinculoGoogleFalhou ? vinculo.falha : null;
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
                    EsperaBuilder(
                      ate: ref.watch(vinculoGoogleEsperaProvider),
                      builder: (context, restante) => Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          GoogleButton(
                            key: EntrarPage.googleKey,
                            onPressed: restante == null ? _google : null,
                            emAndamento: vinculo is VinculoGoogleEmAndamento,
                          ),
                          if (restante != null) ...[
                            const SizedBox(height: ReparaSpacing.sm),
                            Semantics(
                              liveRegion: true,
                              child: Text(
                                textoEspera(restante),
                                key: EntrarPage.googleEsperaKey,
                                textAlign: TextAlign.center,
                                style: ReparaTypography.bodySmall.copyWith(
                                  color: ReparaColors.inkMuted,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (_avisoGoogle || falhaGoogle != null) ...[
                      const SizedBox(height: ReparaSpacing.sm),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          falhaGoogle != null
                              ? falhaGoogle.message
                              : (real
                                    ? EntrarPage.googleUnavailableReal
                                    : EntrarPage.googleUnavailable),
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
                      real ? EntrarPage.helpReal : EntrarPage.help,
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

/// Faixa decorativa no topo (design: recorte do mapa com ruas, avenida, pinos
/// de demanda e fade para branco só na base). Fora da semântica e dos toques:
/// não informa nada.
class _EntrarHero extends StatelessWidget {
  const _EntrarHero();

  /// Fração da altura da tela ocupada pela faixa, limitada a
  /// [_alturaMin]..[_alturaMax] para celulares pequenos e grandes.
  static const double _fracaoAltura = 0.4;
  static const double _alturaMin = 240;
  static const double _alturaMax = 340;

  /// Mínimo em paisagem: com a tela baixa, o mínimo de retrato faria a faixa
  /// ocupar ~60% da altura e empurrar o conteúdo para fora.
  static const double _alturaMinPaisagem = 160;

  /// Pinos na zona do fade aparecem esmaecidos, como no design: o "4" de leve
  /// e o da borda direita mais forte.
  static const double _opacidadeNoFade = 0.6;
  static const double _opacidadeNaBorda = 0.4;

  static const List<
    ({String codigo, int relatos, double x, double y, double opacidade})
  >
  _pinos = [
    (codigo: 'BURACO', relatos: 7, x: 0.24, y: 0.42, opacidade: 1),
    (codigo: 'POSTE_CAIDO', relatos: 2, x: 0.7, y: 0.28, opacidade: 1),
    (codigo: 'ESGOTO', relatos: 4, x: 0.5, y: 0.8, opacidade: _opacidadeNoFade),
    (
      codigo: 'DEJETO',
      relatos: 1,
      x: 0.94,
      y: 0.86,
      opacidade: _opacidadeNaBorda,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final tela = MediaQuery.sizeOf(context);
    final minimo = tela.width > tela.height ? _alturaMinPaisagem : _alturaMin;
    final altura = (tela.height * _fracaoAltura).clamp(minimo, _alturaMax);
    return ExcludeSemantics(
      child: IgnorePointer(
        child: SizedBox(
          key: EntrarPage.heroKey,
          height: altura,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Desenho estático: isolado para não repintar ao rolar.
              const RepaintBoundary(
                child: CustomPaint(painter: _MapaHeroPainter()),
              ),
              for (final pino in _pinos)
                Align(
                  alignment: Alignment(pino.x * 2 - 1, pino.y * 2 - 1),
                  child: Opacity(
                    opacity: pino.opacidade,
                    child: DemandMarker(
                      codigoCategoria: pino.codigo,
                      // Rótulo descartado de propósito: a faixa está em
                      // ExcludeSemantics (pino só decorativo).
                      nomeCategoria: pino.codigo,
                      relatos: pino.relatos,
                      onTap: _semAcao,
                    ),
                  ),
                ),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      ReparaColors.surface.withValues(alpha: 0),
                      ReparaColors.surface,
                    ],
                    // Imagem nítida; só os ~30% finais esmaecem para branco
                    // (o pino "4" fica parcialmente esmaecido, como no design).
                    stops: const [0.7, 1],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static void _semAcao() {}
}

/// Recorte de mapa ilustrado (estático) da faixa de entrada: quadras, um
/// parque, ruas brancas levemente inclinadas e a avenida arterial em diagonal
/// com o rótulo "Av. Ipiranga". Coordenadas em frações da área pintada.
class _MapaHeroPainter extends CustomPainter {
  const _MapaHeroPainter();

  static const String _rotuloAvenida = 'Av. Ipiranga';

  /// Quadra um pouco mais escura que o fundo (derivada do traço forte).
  static final Color _quadra = Color.alphaBlend(
    ReparaColors.borderStrong.withValues(alpha: 0.55),
    ReparaColors.mapCanvas,
  );

  /// Verde suave do parque, derivado do verde da marca.
  static final Color _parque = Color.alphaBlend(
    ReparaColors.brandPrimary.withValues(alpha: 0.1),
    ReparaColors.mapBlockAlt,
  );

  /// Areia da avenida arterial, derivada do âmbar da marca.
  static final Color _avenida = Color.alphaBlend(
    ReparaColors.accentAmber.withValues(alpha: 0.22),
    ReparaColors.mapBlock,
  );
  static final Color _avenidaBorda = Color.alphaBlend(
    ReparaColors.accentAmber.withValues(alpha: 0.4),
    ReparaColors.mapCanvas,
  );

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    Offset p(double x, double y) => Offset(x * w, y * h);
    Rect r(double l, double t, double rt, double b) =>
        Rect.fromLTRB(l * w, t * h, rt * w, b * h);
    const raio = Radius.circular(ReparaRadii.sm);

    canvas
      ..clipRect(Offset.zero & size)
      ..drawColor(ReparaColors.mapCanvas, BlendMode.src);

    // Quadras mais escuras e o parque (canto superior esquerdo).
    final quadra = Paint()..color = _quadra;
    for (final q in [
      r(0.66, 0.05, 0.86, 0.2),
      r(0.4, 0.42, 0.56, 0.62),
      r(0.78, 0.36, 0.95, 0.55),
      r(0.0, 0.78, 0.14, 0.95),
    ]) {
      canvas.drawRRect(RRect.fromRectAndRadius(q, raio), quadra);
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(r(0.04, 0.12, 0.22, 0.34), raio),
      Paint()..color = _parque,
    );

    // Ruas brancas: verticais levemente inclinadas e uma horizontal.
    final rua = Paint()
      ..color = ReparaColors.mapRoad
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.butt;
    for (final (x0, x1) in [
      (0.17, 0.15),
      (0.36, 0.34),
      (0.6, 0.58),
      (0.75, 0.73),
      (0.97, 0.95),
    ]) {
      canvas.drawLine(p(x0, -0.05), p(x1, 1.05), rua);
    }
    canvas.drawLine(p(-0.05, 0.38), p(1.05, 0.22), rua);

    // Avenida arterial em diagonal (sobe para a direita) com borda.
    final inicio = p(-0.05, 0.8);
    final fim = p(1.05, 0.56);
    canvas
      ..drawLine(
        inicio,
        fim,
        Paint()
          ..color = _avenidaBorda
          ..strokeWidth = 22,
      )
      ..drawLine(
        inicio,
        fim,
        Paint()
          ..color = _avenida
          ..strokeWidth = 18,
      );

    // Rótulo ao longo da avenida, à direita do centro.
    final rotulo = TextPainter(
      text: TextSpan(
        text: _rotuloAvenida,
        style: ReparaTypography.bodySmall.copyWith(
          color: ReparaColors.inkFaint,
          fontSize: 9,
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final angulo = (fim - inicio).direction;
    final centro = inicio + (fim - inicio) * 0.76;
    canvas
      ..save()
      ..translate(centro.dx, centro.dy)
      ..rotate(angulo);
    rotulo.paint(canvas, Offset(-rotulo.width / 2, -rotulo.height / 2));
    canvas.restore();
    rotulo.dispose();
  }

  @override
  bool shouldRepaint(_MapaHeroPainter oldDelegate) => false;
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
