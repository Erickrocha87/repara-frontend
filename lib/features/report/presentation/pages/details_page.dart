import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:repara/app/router/app_routes.dart';
import 'package:repara/app/theme/tokens.dart';
import 'package:repara/core/widgets/flow_top_bar.dart';
import 'package:repara/core/widgets/primary_button.dart';
import 'package:repara/core/widgets/step_badge.dart';
import 'package:repara/core/widgets/step_progress.dart';
import 'package:repara/features/demands/application/demands_providers.dart';
import 'package:repara/features/demands/domain/entities/categoria.dart';
import 'package:repara/features/demands/domain/failures/repara_failure.dart';
import 'package:repara/features/report/application/report_draft_state.dart';
import 'package:repara/features/report/application/report_providers.dart';
import 'package:repara/features/report/presentation/widgets/category_picker_sheet.dart';
import 'package:repara/features/report/presentation/widgets/details_category_card.dart';
import 'package:repara/features/report/presentation/widgets/details_location_card.dart';
import 'package:repara/features/report/presentation/widgets/details_photo_card.dart';
import 'package:repara/features/report/presentation/widgets/details_section_label.dart';

/// Tela 03 do fluxo de registro: detalhes (etapa 2 de 3).
///
/// - Foto do rascunho com "Refazer foto": limpa a foto E a localização e volta
///   à captura, que lê o GPS de novo (a foto nova pode ser de outro lugar);
///   categoria e descrição ficam no rascunho. Já o "voltar" preserva tudo,
///   inclusive a localização (AC-15).
/// - Categoria: a sugestão é MOCK rotulado (a primeira de `categorias()` com
///   "confiança 87%" e `DemoBadge`; não existe classificador). "Alterar" abre a
///   lista. Sem aviso de borrar rostos/placas (R-1 descartado).
/// - Descrição obrigatória (sem limite: o domínio não define um) e local com
///   coordenadas formatadas (A-6). O card de local vem antes da descrição para
///   "Ajustar pino" aparecer sem rolar em telas comuns (390x844). O local é
///   sempre a posição atual do aparelho, também para fotos da galeria
///   (ADR-003), e a tela diz isso.
/// - "Continuar" (verde) só habilita com categoria e descrição não vazia
///   (trim) e faz um único `push` para a etapa seguinte.
/// - Guarda: sem foto ou sem localização no rascunho (ex.: link direto), troca
///   a tela pela captura. Foto e coordenadas nunca são logadas.
class DetailsPage extends ConsumerStatefulWidget {
  const DetailsPage({super.key});

  static const descriptionKey = Key('details-description');
  static const continueKey = Key('details-continue');
  static const localHintKey = Key('details-local-hint');

  /// Esclarece de onde vem o local (vale também para fotos da galeria).
  static const localHint =
      'Local: sua posição atual, mesmo em fotos da galeria. Se não for aqui, '
      'use Ajustar pino.';

  /// Ajuda da descrição; não promete detecção de duplicidade.
  static const descriptionHelp =
      'Descreva o que você vê e onde, em poucas palavras.';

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
  /// foto" fica travado de propósito: a tela está saindo e não volta a ser
  /// usada (a próxima Detalhes é uma instância nova).
  bool _busy = false;

  /// O usuário trocou a categoria em "Alterar" (some o rótulo de sugestão).
  /// Vive só nesta instância: reabrir Detalhes volta a rotular como sugerida a
  /// categoria igual à sugestão (limitação conhecida, sem campo no rascunho).
  bool _userChose = false;

  /// Rascunho sem foto/localização: a tela foi trocada pela captura.
  late final bool _redirecting;

  /// Congela o rascunho enquanto "Refazer foto" fecha a tela, para ela não
  /// piscar vazia (foto e localização já foram limpas) durante a animação de
  /// saída.
  ///
  /// Frágil: depende de ser atribuído ANTES de `limparFoto()` e nunca é
  /// zerado (a tela some logo depois). Se a saída deixar de ser imediata, esta
  /// tela passaria a mostrar dado velho; `_redoPhoto` é o único ponto que o
  /// atribui.
  ReportDraftState? _frozen;

  @override
  void initState() {
    super.initState();
    final draft = ref.read(reportDraftControllerProvider);
    _description = TextEditingController(text: draft.descricao);
    _redirecting = draft.foto == null || !draft.temLocalizacao;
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

  void _redoPhoto() {
    if (_busy) {
      return;
    }
    // Foto e localização são limpas (a foto nova pode ser de outro lugar; a
    // captura relê o GPS); categoria e descrição continuam no rascunho.
    _frozen = ref.read(reportDraftControllerProvider);
    ref.read(reportDraftControllerProvider.notifier).limparFoto();
    _back();
    _busy = true;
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

  @override
  Widget build(BuildContext context) {
    final watched = ref.watch(reportDraftControllerProvider);
    if (_redirecting) {
      return const Scaffold(backgroundColor: ReparaColors.surface);
    }
    final draft = _frozen ?? watched;
    final foto = draft.foto;
    final coordenada = draft.coordenada;
    if (foto == null || coordenada == null) {
      // Rascunho esvaziado com a tela ainda na pilha (ex.: concluir o fluxo
      // limpa o rascunho enquanto esta tela está abaixo): não renderiza nada
      // em vez de quebrar. Hoje nenhum caminho chega aqui ("Refazer foto" usa
      // `_frozen`), mas o teste de nulidade também promove os tipos sem `!`.
      return const Scaffold(backgroundColor: ReparaColors.surface);
    }

    final categorias = ref.watch(categoriasProvider);
    final lista = categorias.value;
    final sugestao = lista == null || lista.isEmpty ? null : lista.first;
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
      backgroundColor: ReparaColors.surface,
      body: SafeArea(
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
            const Divider(),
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
                    DetailsPhotoCard(foto: foto, onRedo: _redoPhoto),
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
                      onAjustarPino: () =>
                          unawaited(_push(AppRoutes.reportAdjustPin)),
                    ),
                    const SizedBox(height: ReparaSpacing.xs),
                    Text(
                      DetailsPage.localHint,
                      key: DetailsPage.localHintKey,
                      style: textTheme.labelSmall?.copyWith(
                        color: ReparaColors.inkMuted,
                      ),
                    ),
                    const SizedBox(height: ReparaSpacing.lg),
                    TextField(
                      key: DetailsPage.descriptionKey,
                      controller: _description,
                      onChanged: ref
                          .read(reportDraftControllerProvider.notifier)
                          .definirDescricao,
                      keyboardType: TextInputType.multiline,
                      textCapitalization: TextCapitalization.sentences,
                      minLines: 3,
                      maxLines: 6,
                      decoration: const InputDecoration(
                        labelText: 'Descrição',
                        hintText:
                            'Ex.: buraco fundo na faixa da direita, perto do '
                            'ponto de ônibus',
                        floatingLabelBehavior: FloatingLabelBehavior.always,
                      ),
                    ),
                    const SizedBox(height: ReparaSpacing.xs),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: ReparaSpacing.xxs),
                          child: Icon(
                            Icons.info_outline,
                            size: ReparaSpacing.md,
                            color: ReparaColors.inkMuted,
                          ),
                        ),
                        const SizedBox(width: ReparaSpacing.xs),
                        Expanded(
                          child: Text(
                            DetailsPage.descriptionHelp,
                            style: textTheme.labelSmall?.copyWith(
                              color: ReparaColors.inkMuted,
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
