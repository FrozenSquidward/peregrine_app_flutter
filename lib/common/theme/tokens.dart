import 'dart:ui';

/// 设计 token。
/// 颜色随 [isLight] 在深色/浅色两套色板间切换（色值对齐 HarmonyOS resources）。
class Tokens {
  /// 是否浅色模式。由 AppState 在启动/切换时设置，并触发整棵树重建。
  static bool isLight = false;

  // === Background ===
  static Color get bgBase =>
      isLight ? const Color(0xFFF5F6F8) : const Color(0xFF000000);
  static Color get bgElevated =>
      isLight ? const Color(0xFFFFFFFF) : const Color(0xFF111214);
  static Color get bgCard =>
      isLight ? const Color(0xFFFFFFFF) : const Color(0xFF1A1B1E);
  static Color get bgInput =>
      isLight ? const Color(0xFFEDEEF2) : const Color(0xFF1F2023);

  // === Lines ===
  static Color get lineDivider =>
      isLight ? const Color(0xFFE3E4E8) : const Color(0xFF2A2B2F);

  // === Text ===
  static Color get textPrimary =>
      isLight ? const Color(0xFF1A1B1E) : const Color(0xFFFFFFFF);
  static Color get textSecondary =>
      isLight ? const Color(0xB8000000) : const Color(0xB7FFFFFF);
  static Color get textTertiary =>
      isLight ? const Color(0x73000000) : const Color(0x73FFFFFF);

  // === Brand ===
  static Color get brandPrimary =>
      isLight ? const Color(0xFF4D6BFE) : const Color(0xFF4D6BFE);
  static Color get brandSoft =>
      isLight ? const Color(0x294D6BFE) : const Color(0x294D6BFE);

  // === State ===
  static Color get stateOnline =>
      isLight ? const Color(0xFF34C759) : const Color(0xFF34C759);
  static Color get stateOffline =>
      isLight ? const Color(0xFFFF3B30) : const Color(0xFFFF3B30);
  static Color get stateInvalid =>
      isLight ? const Color(0xFFFF9500) : const Color(0xFFFF9500);
  static Color get stateDanger =>
      isLight ? const Color(0xFFFF453A) : const Color(0xFFFF453A);

  // === Risk ===
  static Color get riskLow => const Color(0xFF34C759);
  static Color get riskMedium => const Color(0xFFFF9500);
  static Color get riskHigh => const Color(0xFFFF453A);

  // === Soft ===
  static Color get warnSoft =>
      isLight ? const Color(0xFFFFF4E0) : const Color(0xFF33270F);
  static Color get dangerSoft =>
      isLight ? const Color(0xFFFFE8E6) : const Color(0xFF3A1A18);

  // === Spacing ===
  static const double pagePadding = 16;
  static const double rowPadding = 14;
  static const double sectionGap = 24;

  // === Radius ===
  static const double radiusCard = 16;
  static const double radiusButton = 12;
  static const double radiusInput = 20;
  static const double radiusTag = 6;

  // === Font Size ===
  static const double fontSizeDisplay = 28;
  static const double fontSizeH1 = 20;
  static const double fontSizeH2 = 17;
  static const double fontSizeBody = 16;
  static const double fontSizeBodyS = 14;
  static const double fontSizeCaption = 12;
  static const double fontSizeMono = 13;
}

