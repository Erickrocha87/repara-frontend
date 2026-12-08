import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:repara/app/router/app_routes.dart';
import 'package:repara/app/theme/tokens.dart';
import 'package:repara/core/config/app_config_providers.dart';
import 'package:repara/core/widgets/flow_top_bar.dart';
import 'package:repara/core/widgets/primary_button.dart';
import 'package:repara/core/widgets/step_badge.dart';
import 'package:repara/core/widgets/step_progress.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/report/application/report_draft_state.dart';
import 'package:repara/features/report/application/report_providers.dart';
import 'package:repara/features/report/domain/nova_ocorrencia_draft.dart';
import 'package:repara/features/report/domain/validacao_foto.dart';
import 'package:repara/features/report/presentation/widgets/category_picker_sheet.dart';
import 'package:repara/features/report/presentation/widgets/details_category_card.dart';
import 'package:repara/features/report/presentation/widgets/details_location_card.dart';
import 'package:repara/features/report/presentation/widgets/details_photo_card.dart';
import 'package:repara/features/report/presentation/widgets/details_section_label.dart';

/// Corta a descrição digitada ou colada em [limiteDescricaoCaracteres].
final TextInputFormatter _limiteDescricao = TextInputFormatter.withFunction((
  antes,
  novo,
) {
  final texto = limitarDescricao(novo.text);
  if (texto == novo.text) return novo;
  return TextEditingValue(
    text: texto,
    selection: TextSelection.collapsed(
      offset: math.min(novo.selection.end, texto.length),
    ),
  );
});

/// Tela 03 do fluxo de registro: detalhes (etapa 2 de 3).
///
/// - Miniaturas das fotos do rascunho (1 a 5, AC-18) com remover e adicionar.
///   "Adicionar" volta à captura (6ª foto: aviso, sem navegar). Remover a
///   última foto limpa a foto E a localização e volta à captura, que lê o GPS
///   de novo (a foto nova pode ser de outro lugar); categoria e descrição
///   ficam no rascunho. Já o "voltar" preserva tudo, inclusive a localização
///   (AC-15).
/// - Categoria: a sugestão é MOCK rotulado (a primeira de `categorias()` com
///   "confiança 87%"; não existe classificador). "Alterar" abre a
///   lista. Sem aviso de borrar rostos/placas (R-1 descartado).
/// - Descrição obrigatória, de até 2000 caracteres (contador "N/2000"; texto
///   colado além disso é cortado) e local com
///   coordenadas formatadas (A-6). O card de local vem antes da descrição para
///   "Ajustar pino" aparecer sem rolar em telas comuns (390x844). O local é
///   sempre a posição atual do aparelho, também para fotos da galeria
///   (ADR-003), e a tela diz isso.
/// - "Continuar" (verde) só habilita com categoria e descrição não vazia
///   (trim) e faz um único `push` para a etapa seguinte.
/// - Guarda: sem fotos ou sem localização no rascunho (ex.: link direto), troca
///   a tela pela captura. Foto e coordenadas nunca são logadas.
class DetailsPage extends ConsumerStatefulWidget {
  const DetailsPage({super.key});

  static const descriptionKey = Key('details-description');
  static const continueKey = Key('details-continue');
  static const localHintKey = Key('details-local-hint');
  static const counterKey = Key('details-description-counter');

  /// Esclarece de onde vem o local (vale também para fotos da galeria).
  static const localHint = 'Sua posição agora, mesmo para fotos da galeria.';

  /// Ajuda da descrição; não promete detecção de duplicidade.
  static const descriptionHelp = 'Diga o que vê e onde, em poucas palavras.';

  /// Por que "Continuar" está desabilitado, conforme o que falta.
  static const reasonBoth =
      'Escolha a categoria e descreva o problema para '
      'continuar';
  static const reasonCategory = 'Escolha a categoria para continuar';
  static const reasonDescription = 'Descreva o problema para continuar';

  @override
  ConsumerState<DetailsPage> createState() => _DetailsPageState();
}

class _DetailsPageState extends ConsumerState<DetailsPage> {
  late final TextEditingController _description;

  /// Bloqueia novos toques enquanto uma navegação ou o seletor está em curso.
  ///
  /// Frágil por natureza: é estado local, só destravado quando o `await` de
  /// `_push`/`_changeCategory` termina com a tela ainda montada. Em "Refazer
  /// foto" (remover a última) fica travado de propósito: a tela está saindo e
  /// não volta a ser usada (a próxima Detalhes é uma instância nova).
  bool _busy = false;

  /// O usuário trocou a categoria em "Alterar" (some o rótulo de sugestão).
  /// Vive só nesta instância: reabrir Detalhes volta a rotular como sugerida a
  /// categoria igual à sugestão (limitação conhecida, sem campo no rascunho).
  bool _userChose = false;

  /// Rascunho sem foto/localização: a tela foi trocada pela captura.
  late final bool _redirecting;

  /// Congela o rascunho enquanto a remoção da última foto fecha a tela, para
  /// ela não piscar vazia (fotos e localização já foram limpas) durante a
  /// animação de saída.
  ///
  /// Frágil: depende de ser atribuído ANTES de `removerFoto()` e nunca é
  /// zerado (a tela some logo depois). Se a saída deixar de ser imediata, esta
  /// tela passaria a mostrar dado velho; `_removePhoto` é o único ponto que o
  /// atribui.
  ReportDraftState? _frozen;

  @override
  void initState() {
    super.initState();
    final draft = ref.read(reportDraftControllerProvider);
    _description = TextEditingController(text: draft.descricao);
    _redirecting = !draft.temFoto || !draft.temLocalizacao;
    if (_redirecting) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          context.pushReplacement(AppRoutes.reportCapture);
        }
      });
    }
  }

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  /// Volta à captura, que está logo abaixo na pilha (push/pop entre etapas).
  void _back() {
    if (_busy) {
      return;
    }
    if (context.canPop()) {
      context.pop();
    } else {
      context.pushReplacement(AppRoutes.reportCapture);
    }
  }

  void _removePhoto(int indice) {
    if (_busy) {
      return;
    }
    final atual = ref.read(reportDraftControllerProvider);
    if (atual.fotos.length > 1) {
      ref.read(reportDraftControllerProvider.notifier).removerFoto(indice);
      return;
    }
    // Última foto: fotos e localização são limpas (a foto nova pode ser de
    // outro lugar; a captura relê o GPS); categoria e descrição continuam no
    // rascunho.
    _frozen = atual;
    ref.read(reportDraftControllerProvider.notifier).removerFoto(indice);
    _back();
    _busy = true;
  }

  /// Volta à captura para acrescentar outra foto; com 5 fotos só avisa.
  void _addPhoto() {
    if (_busy) {
      return;
    }
    if (ref.read(reportDraftControllerProvider).fotos.length >=
        maxFotosPorOcorrencia) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(FalhaValidacaoFoto.limiteDeFotos.mensagem)),
        );
      return;
    }
    _back();
  }

  Future<void> _push(String route) async {
    if (_busy) {
      return;
    }
    setState(() => _busy = true);
    await context.push<void>(route);
    if (mounted) {
      setState(() => _busy = false);
    }
  }

  Future<void> _changeCategory(Categoria? atual) async {
    if (_busy) {
      return;
    }
    setState(() => _busy = true);
    final escolhida = await showCategoryPickerSheet(
      context,
      selecionada: atual,
    );
    if (!mounted) {
      return;
    }
    if (escolhida != null) {
      _userChose = true;
      ref
          .read(reportDraftControllerProvider.notifier)
          .definirCategoria(escolhida);
    }
    setState(() => _busy = false);
  }

  void _continue(Categoria categoria) {
    // Fixa a categoria exibida (inclusive a sugerida) no rascunho.
    ref
        .read(reportDraftControllerProvider.notifier)
        .definirCategoria(categoria);
    unawaited(_push(AppRoutes.reportSimilar));
  }

  String? _reason({required bool missingCategory, required bool missingText}) {
    if (missingCategory && missingText) {
      return DetailsPage.reasonBoth;
    }
    if (missingCategory) {
      return DetailsPage.reasonCategory;
    }
    if (missingText) {
      return DetailsPage.reasonDescription;
    }
    return null;
  }

  /// Campo da descrição, sem rótulo flutuante: o rótulo "Descrição" fica acima
  /// e o contador, na linha da dica.
  Widget _campoDescricao() {
    return TextField(
      key: DetailsPage.descriptionKey,
      controller: _description,
      onChanged: ref
          .read(reportDraftControllerProvider.notifier)
          .definirDescricao,
      keyboardType: TextInputType.multiline,
      textCapitalization: TextCapitalization.sentences,
      minLines: 3,
      maxLines: 6,
      inputFormatters: [_limiteDescricao],
      decoration: const InputDecoration(
        hintText:
            'Ex.: buraco fundo na faixa da direita, perto do ponto de '
            'ônibus',
        filled: true,
        fillColor: ReparaColors.surface,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final watched = ref.watch(reportDraftControllerProvider);
    if (_redirecting) {
      return const Scaffold(backgroundColor: ReparaColors.surface);
    }
    final draft = _frozen ?? watched;
    final fotos = draft.fotos;
    final coordenada = draft.coordenada;
    if (fotos.isEmpty || coordenada == null) {
      // Rascunho esvaziado com a tela ainda na pilha (ex.: concluir o fluxo
      // limpa o rascunho enquanto esta tela está abaixo): não renderiza nada
      // em vez de quebrar. Hoje nenhum caminho chega aqui (remover a última
      // foto usa `_frozen`), mas o teste de nulidade também promove os tipos
      // sem `!`.
      return const Scaffold(backgroundColor: ReparaColors.surface);
    }

    final categorias = ref.watch(categoriasProvider);
    final lista = categorias.value;
    // A sugestão (mock) só existe no modo mock: com a API real não há
    // classificador, então a categoria só vale se o usuário a escolheu.
    final mockMode = ref.watch(appConfigProvider).mockMode;
    final sugestao = !mockMode || lista == null || lista.isEmpty
        ? null
        : lista.first;
    final categoria = draft.categoria ?? sugestao;
    final missingText = draft.descricao.trim().isEmpty;
    final missingCategory = categoria == null;
    final reason = _reason(
      missingCategory: missingCategory,
      missingText: missingText,
    );
    final selected = categoria;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      // Cartões brancos sobre o fundo `canvas`; o cabeçalho e o rodapé ficam
      // brancos.
      backgroundColor: ReparaColors.canvas,
      body: SafeArea(
        child: Column(
          children: [
            ColoredBox(
              color: ReparaColors.surface,
              child: Column(
                children: [
                  FlowTopBar(
                    onBack: _back,
                    title: 'Nova ocorrência',
                    trailing: const StepBadge(
                      current: 2,
                      total: 3,
                      tone: StepBadgeTone.light,
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(
                      ReparaSpacing.lg,
                      ReparaSpacing.xxs,
                      ReparaSpacing.lg,
                      ReparaSpacing.sm,
                    ),
                    child: StepProgress(current: 2),
                  ),
                  const Divider(height: ReparaSizes.hairline),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(
                  ReparaSpacing.lg,
                  ReparaSpacing.md,
                  ReparaSpacing.lg,
                  ReparaSpacing.md,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DetailsPhotoCard(
                      fotos: fotos,
                      onRemove: _removePhoto,
                      onAdd: _addPhoto,
                    ),
                    const SizedBox(height: ReparaSpacing.lg),
                    const DetailsSectionLabel('Categoria'),
                    const SizedBox(height: ReparaSpacing.xs),
                    if (selected != null)
                      DetailsCategoryCard(
                        categoria: selected,
                        sugerida: !_userChose && selected == sugestao,
                        onAlterar: () => unawaited(_changeCategory(selected)),
                      )
                    else if (categorias.isLoading)
                      const DetailsCategoryPlaceholder(
                        message: 'Carregando categorias…',
                        loading: true,
                      )
                    else if (categorias.hasError)
                      DetailsCategoryPlaceholder(
                        message: categorias.error is ReparaFailure
                            ? (categorias.error! as ReparaFailure).message
                            : 'Não foi possível carregar as categorias.',
                        onRetry: () => ref.invalidate(categoriasProvider),
                      )
                    else if (lista != null && lista.isNotEmpty)
                      DetailsCategoryPlaceholder(
                        message: 'Escolha a categoria do problema.',
                        onChoose: () => unawaited(_changeCategory(null)),
                      )
                    else
                      const DetailsCategoryPlaceholder(
                        message: 'Nenhuma categoria disponível no momento.',
                      ),
                    const SizedBox(height: ReparaSpacing.lg),
                    const DetailsSectionLabel('Local'),
                    const SizedBox(height: ReparaSpacing.xs),
                    DetailsLocationCard(
                      coordenada: coordenada,
                      origem: draft.origemLocalizacao,
                      precisaoMetros: draft.precisaoMetros,
                      dica: DetailsPage.localHint,
                      dicaKey: DetailsPage.localHintKey,
                      onAjustarPino: () =>
                          unawaited(_push(AppRoutes.reportAdjustPin)),
                    ),
                    const SizedBox(height: ReparaSpacing.lg),
                    // O rótulo visível entra no nó do campo: o leitor de tela
                    // anuncia "Descrição" no próprio campo de texto.
                    MergeSemantics(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Descrição',
                            style: detailsSectionLabelStyle(context),
                          ),
                          const SizedBox(height: ReparaSpacing.xs),
                          _campoDescricao(),
                        ],
                      ),
                    ),
                    const SizedBox(height: ReparaSpacing.xs),
                    Row(
                      children: [
                        const Icon(
                          Icons.info_outline,
                          size: ReparaSizes.iconXs,
                          color: ReparaColors.inkMuted,
                        ),
                        const SizedBox(width: ReparaSpacing.xs),
                        Expanded(
                          child: Text(
                            DetailsPage.descriptionHelp,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.labelSmall?.copyWith(
                              color: ReparaColors.inkMuted,
                            ),
                          ),
                        ),
                        const SizedBox(width: ReparaSpacing.xs),
                        // Lido como "N de 2000 caracteres"; só anuncia sozinho
                        // perto do limite, para não falar a cada tecla.
                        Semantics(
                          key: DetailsPage.counterKey,
                          label:
                              '${draft.descricao.length} de '
                              '$limiteDescricaoCaracteres caracteres',
                          liveRegion:
                              draft.descricao.length >=
                              limiteDescricaoCaracteres * 0.9,
                          excludeSemantics: true,
                          child: Text(
                            '${draft.descricao.length}/'
                            '$limiteDescricaoCaracteres',
                            style: textTheme.labelSmall?.copyWith(
                              color: ReparaColors.inkMuted,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            DecoratedBox(
              decoration: const BoxDecoration(
                color: ReparaColors.surface,
                border: Border(
                  top: BorderSide(
                    color: ReparaColors.border,
                    width: ReparaSizes.hairline,
                  ),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  ReparaSpacing.lg,
                  ReparaSpacing.sm,
                  ReparaSpacing.lg,
                  ReparaSpacing.sm,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (reason != null) ...[
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          reason,
                          textAlign: TextAlign.center,
                          style: textTheme.labelSmall?.copyWith(
                            color: ReparaColors.inkMuted,
                          ),
                        ),
                      ),
                      const SizedBox(height: ReparaSpacing.xs),
                    ],
                    PrimaryButton(
                      key: DetailsPage.continueKey,
                      label: 'Continuar',
                      variant: PrimaryButtonVariant.flow,
                      expand: true,
                      onPressed: reason == null && !_busy && selected != null
                          ? () => _continue(selected)
                          : null,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
