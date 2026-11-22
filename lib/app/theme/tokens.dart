import 'package:flutter/material.dart';

/// Core color tokens for the Repara app.
///
/// Values come from the reference prototype (spec decision A-8, AC-25). Tokens
/// with no prototype counterpart keep their previous values, noted on each
/// token. Intentional additions, kept from Phase 0, are the
/// `statusOpen*`/`statusResolved*`/`statusRejected*` colors, [captureDivider],
/// [scrim] and the [errorDark]/[onErrorDark] Material 3 dark error pair used
/// by the capture theme. Phase 1 adds [focusRing], [focusRingOnCapture],
/// [skeletonBase] and [skeletonHighlight], all derived from the existing
/// palette — no new hues.
abstract final class ReparaColors {
  /// Brand green (design `--brand`).
  static const brandPrimary = Color(0xFF0B7A58);

  /// Brand dark green (design `--brand-ink`): pressed/label green.
  static const brandInk = Color(0xFF075C42);

  /// Brand tint (design `--brand-tint`), e.g. step badge and selected states.
  static const brandSoft = Color(0xFFE2F1EA);

  /// Blue of the user's own location dot on the map (design `--me`).
  static const userLocation = Color(0xFF2563EB);

  /// Foreground drawn on brand/category fills: pin glyph and badge, brand tile
  /// icon and the ring around the user dot on the map.
  static const onBrand = Color(0xFFFFFFFF);

  /// Focus indicator for interactive components on light surfaces: the brand
  /// green, so the ring stays on-palette on the amber CTA and on cards.
  static const focusRing = brandPrimary;

  static const accentAmber = Color(0xFFF2A516);
  static const accentAmberPressed = Color(0xFFD98B0B);

  static const canvas = Color(0xFFF2F4F3);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceMuted = Color(0xFFECEFEE);

  /// Skeleton shimmer base — reuses the muted surface neutral.
  static const skeletonBase = surfaceMuted;

  /// Skeleton shimmer highlight — a slightly lighter green-tinted neutral than
  /// [skeletonBase], derived from the palette (no new hue).
  static const skeletonHighlight = Color(0xFFF6F9F7);

  static const mapCanvas = Color(0xFFE8EDE9);
  static const mapBlock = Color(0xFFF2F5F2);
  static const mapBlockAlt = Color(0xFFD0E0D9);
  static const mapRoad = Color(0xFFFFFFFF);
  static const mapWater = Color(0xFFD6E4EA);

  /// Translucent halo around the user dot ([userLocation] at 14% alpha).
  static const mapUserDotHalo = Color(0x242563EB);

  /// Primary ink (design `--ink`).
  static const ink = Color(0xFF16201D);

  /// Secondary text (design `--ink-2`). Keeps the name of the previous muted
  /// ink token.
  static const inkMuted = Color(0xFF4E5A56);

  /// Tertiary text and help copy (design `--ink-3`).
  static const inkFaint = Color(0xFF66716D);

  /// Hairline border and divider (design `--line`). Keeps the name of the
  /// previous border token.
  static const border = Color(0xFFE3E8E6);

  /// Stronger border for inputs, unselected options and timeline rails
  /// (design `--line-2`).
  static const borderStrong = Color(0xFFD2D9D6);

  /// "Aberta" (design `--s-aberta`).
  static const statusOpenBackground = Color(0xFFFCEFD6);
  static const statusOpenForeground = Color(0xFF8A4B00);

  /// "Em andamento" (design `--s-and`). Keeps the name of the previous
  /// "Encaminhada" token: the label changes with the status pill (AC-3).
  static const statusInProgressBackground = Color(0xFFE3ECFB);
  static const statusInProgressForeground = Color(0xFF1C4FA6);

  /// "Resolvida" (design `--s-res`).
  static const statusResolvedBackground = Color(0xFFDFF1E8);
  static const statusResolvedForeground = Color(0xFF075C42);

  /// "Em revisão" (design `--s-rev`): neutral pair for reports under review.
  static const statusReviewBackground = Color(0xFFECEFEE);
  static const statusReviewForeground = Color(0xFF4E5A56);

  /// "Rejeitada" — no design counterpart; kept from the previous palette.
  static const statusRejectedBackground = Color(0xFFF6E4E2);
  static const statusRejectedForeground = Color(0xFF9A3B32);

  /// Category foreground colors (design `--c-*`) and their tints (`--t-*`).
  /// Used for the category glyph, the map pin and the filter dot.
  static const markerBuraco = Color(0xFFC9500C);
  static const markerBuracoTint = Color(0xFFFCEBDF);
  static const markerEsgoto = Color(0xFF0A6A94);
  static const markerEsgotoTint = Color(0xFFDFF0F8);
  static const markerDejeto = Color(0xFF7A5718);
  static const markerDejetoTint = Color(0xFFF3ECDD);
  static const markerPoste = Color(0xFF6442C2);
  static const markerPosteTint = Color(0xFFECE6FA);

  static const captureBackground = Color(0xFF14181A);
  static const captureSurface = Color(0xFF2E353A);
  static const captureSurfaceAlt = Color(0xFF343C41);
  static const captureChip = Color(0xFF0B0E10);
  static const captureText = Color(0xFFFFFFFF);
  static const captureTextMuted = Color(0xFFA7B1AC);
  static const captureDivider = Color(0xFF3E4A4F);

  /// Focus indicator for interactive components on the dark capture surface:
  /// uses the capture text tone so it stays visible on [captureBackground] and
  /// [captureSurface].
  static const focusRingOnCapture = captureText;

  static const error = Color(0xFFB3261E);
  static const success = Color(0xFF1F6B50);
  static const scrim = Color(0x66000000);

  /// Material 3 dark-scheme error pair, used by the capture (dark) theme; the
  /// §5.1 [error] tone is tuned for light surfaces.
  static const errorDark = Color(0xFFFFB4AB);
  static const onErrorDark = Color(0xFF690005);
}

abstract final class ReparaSpacing {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double xxl = 32;
  static const double xxxl = 40;
}

abstract final class ReparaRadii {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double pill = 999;

  /// Region selector corner radius (spec §5.4 Map: selector height 48,
  /// radius 14 — a rounded rectangle, not a pill).
  static const double selector = 14;

  /// Design radii (`Cidadao.dc.html`): standard button 16, card 18, floating
  /// map surface 16, bottom sheet top corners 28. Chips and the map CTA use
  /// [pill].
  static const double button = 16;
  static const double card = 18;
  static const double floating = 16;
  static const double sheet = 28;
}

abstract final class ReparaSizes {
  static const double minTouchTarget = 48;
  static const double appBarHeight = 56;

  /// Design heights (`Cidadao.dc.html`): standard button 54, map CTA 58,
  /// floating map control 52, filter chip 38, map cluster 44 (38 when small).
  static const double mapCtaHeight = 58;
  static const double floatingControlSize = 52;
  static const double chipHeight = 38;
  static const double clusterSize = 44;
  static const double clusterSizeSmall = 38;

  /// Bottom nav bar height (compact M3 `NavigationBar`, default is 80); keeps
  /// more room for the map sheet on small screens.
  static const double bottomNavHeight = 64;
  static const double primaryButtonHeight = 54;

  /// Primary button minimum width (Material's default 64 px floor, spec
  /// §5.4 CTA is sized by its content and horizontal padding).
  static const double primaryButtonMinWidth = 64;

  /// Solid keyboard-focus ring width used by buttons and focusable surfaces.
  static const double focusRingWidth = 2;

  static const double iconTile = 40;
  static const double mapMarkerWidth = 42;
  static const double mapMarkerHeight = 50;
  static const double mapMarkerBadge = 22;
  static const double captureShutter = 76;

  /// Map pin hit box height; the pin tip sits at the bottom center.
  static const double mapMarkerBoxHeight = 52;

  /// Category glyph inside the map pin.
  static const double mapMarkerIcon = 20;

  /// Side of the diamond that forms the pin tip.
  static const double mapMarkerTip = 12;

  /// Inset of the count badge from the pin circle edges.
  static const double mapMarkerBadgeInset = 2;

  /// User location dot on the map: core, ring and halo radii, ring stroke.
  static const double mapUserDotRadius = 6;
  static const double mapUserDotRingRadius = 8;
  static const double mapUserDotHaloRadius = 12;
  static const double mapUserDotRingWidth = 2;

  /// Drag handle of the nearby-demands sheet (and other bottom sheets).
  static const double sheetHandleWidth = 36;
  static const double sheetHandleHeight = 4;

  /// Demand card thumbnail tile (and its skeleton).
  static const double demandThumbnail = 64;

  /// Skeleton line and chip widths of a demand card placeholder.
  static const double skeletonLineWidth = 200;
  static const double skeletonChipWidth = 120;

  /// Status chip height (spec §5.4 Map: status chip height 24, pill radius).
  static const double statusChipHeight = 24;

  /// Colored dot at the start of the status pill (uses the status foreground).
  static const double statusChipDot = 6;

  /// Step badge height, e.g. the capture screen "1 de 3" pill (spec §5.4
  /// Capture: pill ~64 x 28).
  static const double stepBadgeHeight = 28;

  /// Step badge minimum width (spec §5.4 Capture: pill ~64 x 28).
  static const double stepBadgeMinWidth = 64;

  /// Location/region selector pill height (spec §5.4 Map: selector height
  /// 48).
  static const double locationPillHeight = 48;

  /// Small icon size, e.g. the "+" glyph inside the "Registrar" CTA (spec
  /// §5.4 Map: CTA icon 20).
  static const double iconSm = 20;

  /// Extra-small icon size, e.g. the warning glyph of the notices and the
  /// inline spinner of the sending banner.
  static const double iconXs = 16;

  /// Top inset that aligns an extra-small inline icon with the first line of
  /// the notice text beside it.
  static const double inlineIconTopInset = 2;

  /// Check glyph inside the success badge of the protocol screen.
  static const double iconSuccess = 28;

  /// Hairline border/divider width (spec §5.4 Map: search button and card
  /// borders are 1 wide).
  static const double hairline = 1;

  /// Border width of the outline button variant.
  static const double outlineButtonBorderWidth = 1.5;

  /// Height of each segment of the flow progress bar (`StepProgress`).
  static const double stepProgressHeight = 4;

  /// Letter spacing of the uppercase section labels of the flow (`Local`...).
  static const double sectionLabelLetterSpacing = 1.2;

  /// Diameter of the step marker of the tracking timeline.
  static const double timelineMarker = 24;

  /// Width of the connector line between timeline markers.
  static const double timelineConnector = 2;

  /// Diameter of the dot inside a reached timeline marker.
  static const double timelineMarkerDot = 10;
}

/// Alpha (0-1) applied over solid colors where no translucent color token
/// exists.
abstract final class ReparaOpacity {
  /// Ring of the enabled capture shutter.
  static const double shutterRing = 0.28;

  /// Chips floating over the camera preview (GPS pill, frame hint).
  static const double captureChip = 0.78;

  /// Corner marks of the capture frame.
  static const double captureMarks = 0.85;
}

/// Motion duration tokens (spec §5.3: standard transitions run 180-220 ms
/// with easeOut and must respect `MediaQuery.disableAnimations`).
///
/// [fast] and [standard] sit inside that range; [slow] is an extended
/// duration (350 ms) for deliberately longer transitions, beyond the
/// standard range.
abstract final class ReparaDurations {
  static const fast = Duration(milliseconds: 180);
  static const standard = Duration(milliseconds: 220);
  static const slow = Duration(milliseconds: 350);
}

/// Elevation tokens (spec §5.3).
///
/// [cta] and [sheet] take their colors from the prototype (`rgba(217,139,11,0.4)`
/// and `rgba(20,24,26,0.12)`); their geometry is unchanged. [marker] is a
/// map-pin shadow with no prototype counterpart.
abstract final class ReparaShadows {
  static const cta = <BoxShadow>[
    BoxShadow(color: Color(0x66D98B0B), blurRadius: 24, offset: Offset(0, 8)),
  ];

  static const sheet = <BoxShadow>[
    BoxShadow(color: Color(0x1F14181A), blurRadius: 32, offset: Offset(0, -8)),
  ];

  static const marker = <BoxShadow>[
    BoxShadow(color: Color(0x33000000), blurRadius: 12, offset: Offset(0, 4)),
  ];

  /// Brand shadow of the map "Registrar problema" CTA (design:
  /// `0 10px 24px -6px rgba(11,122,88,0.55)`).
  static const brandCta = <BoxShadow>[
    BoxShadow(
      color: Color(0x8C0B7A58),
      blurRadius: 24,
      spreadRadius: -6,
      offset: Offset(0, 10),
    ),
  ];

  /// Floating map surfaces (search field, controls, cards; design `.float`:
  /// `0 1px 2px rgba(22,32,29,0.12), 0 8px 24px -8px rgba(22,32,29,0.22)`).
  static const floating = <BoxShadow>[
    BoxShadow(color: Color(0x1F16201D), blurRadius: 2, offset: Offset(0, 1)),
    BoxShadow(
      color: Color(0x3816201D),
      blurRadius: 24,
      spreadRadius: -8,
      offset: Offset(0, 8),
    ),
  ];
}
