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
  static const brandPrimary = Color(0xFF14624A);
  static const brandInk = Color(0xFF0B3A2C);
  static const brandSoft = Color(0xFFDCEDE5);

  /// Foreground drawn on brand/category fills: pin glyph and badge, brand tile
  /// icon and the ring around the user dot on the map.
  static const onBrand = Color(0xFFFFFFFF);

  /// Focus indicator for interactive components on light surfaces: the brand
  /// green, so the ring stays on-palette on the amber CTA and on cards.
  static const focusRing = brandPrimary;

  static const accentAmber = Color(0xFFF5A524);
  static const accentAmberPressed = Color(0xFFD98B0B);

  static const canvas = Color(0xFFF4F7F5);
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

  /// Translucent halo around the user dot ([brandPrimary] at 25% alpha).
  static const mapUserDotHalo = Color(0x4014624A);

  static const ink = Color(0xFF14181A);
  static const inkMuted = Color(0xFF5A6360);
  static const border = Color(0xFFE1E6E4);

  /// "Aberta" (amber) — prototype chip `#FDF0D5` / `#9A5B00`.
  static const statusOpenBackground = Color(0xFFFDF0D5);
  static const statusOpenForeground = Color(0xFF9A5B00);

  /// "Encaminhada" (purple) — prototype chip `#EBE4F7` / `#6B4FA8`.
  static const statusInProgressBackground = Color(0xFFEBE4F7);
  static const statusInProgressForeground = Color(0xFF6B4FA8);

  /// "Resolvida" — the prototype has no resolved chip; it uses the blue pair of
  /// its timeline marker (`#DCE9F4` / `#1F5C8B`).
  static const statusResolvedBackground = Color(0xFFDCE9F4);
  static const statusResolvedForeground = Color(0xFF1F5C8B);

  /// "Rejeitada" — no prototype counterpart; kept from the previous palette.
  static const statusRejectedBackground = Color(0xFFF6E4E2);
  static const statusRejectedForeground = Color(0xFF9A3B32);

  static const markerBuraco = Color(0xFF1F5C8B);
  static const markerEsgoto = Color(0xFF9A5B00);
  static const markerDejeto = Color(0xFF2E7D4F);
  static const markerPoste = Color(0xFF6B4FA8);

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
}

abstract final class ReparaSizes {
  static const double minTouchTarget = 48;
  static const double appBarHeight = 56;

  /// Bottom nav bar height (compact M3 `NavigationBar`, default is 80); keeps
  /// more room for the map sheet on small screens.
  static const double bottomNavHeight = 64;
  static const double primaryButtonHeight = 56;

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
  /// Fill of the allowed area (100 m) in the pin adjustment map.
  static const double pinLimitFill = 0.12;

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
}
