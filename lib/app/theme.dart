import 'package:flutter/material.dart';

abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
}

abstract final class AppRadius {
  static const double button = 11;
  static const double input = 12;
  static const double card = 18;
  static const double bubble = 12;

  /// Góc bong bóng ở phía người gửi.
  static const double bubbleTail = 4;
}

abstract final class AppSizes {
  static const double minTouch = 48;

  /// Bề rộng tối đa của nội dung trên màn hình lớn.
  static const double maxContentWidth = 720;
  static const double maxFormWidth = 400;
  static const double maxBubbleWidth = 560;

  /// Từ bề rộng này thì danh sách và hội thoại nằm cạnh nhau.
  static const double twoPaneWidth = 840;
  static const double listPaneWidth = 360;
}

/// Màu ngoài ColorScheme. Lấy bằng `AppColors.of(context)`.
@immutable
final class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.accentSolid,
    required this.onAccentSolid,
    required this.accentInk,
    required this.text2,
    required this.coral,
    required this.teal,
    required this.purple,
    required this.warn,
    required this.positive,
    required this.customerBubble,
    required this.avatarNeutral,
  });

  static const dark = AppColors(
    accentSolid: Color(0xFFC9F24E),
    onAccentSolid: Color(0xFF0B0C10),
    accentInk: Color(0xFFC9F24E),
    text2: Color(0xFFE7EAF0),
    coral: Color(0xFFFF8A73),
    teal: Color(0xFF5FE3D6),
    purple: Color(0xFF9D8CFF),
    warn: Color(0xFFE6A23C),
    positive: Color(0xFF7CE38B),
    customerBubble: Color.from(alpha: .06, red: 1, green: 1, blue: 1),
    avatarNeutral: Color.from(alpha: .12, red: 1, green: 1, blue: 1),
  );

  static const light = AppColors(
    accentSolid: Color(0xFFC9F24E),
    onAccentSolid: Color(0xFF0B0C10),
    accentInk: Color(0xFF416A0A),
    text2: Color(0xFF222732),
    coral: Color(0xFFAC4829),
    teal: Color(0xFF097171),
    purple: Color(0xFF6454BF),
    warn: Color(0xFF825514),
    positive: Color(0xFF187742),
    customerBubble: Color(0x0F11151E),
    avatarNeutral: Color(0x1A11151E),
  );

  static AppColors of(BuildContext context) =>
      Theme.of(context).extension<AppColors>()!;

  /// Nền nút chính. Không dùng làm màu chữ trên nền sáng.
  final Color accentSolid;
  final Color onAccentSolid;

  /// Màu nhấn đọc được trên nền; dùng cho nhãn và bong bóng của AI.
  final Color accentInk;
  final Color text2;
  final Color coral;
  final Color teal;
  final Color purple;
  final Color warn;
  final Color positive;
  final Color customerBubble;
  final Color avatarNeutral;

  Color get aiBubble => accentInk.withValues(alpha: .10);
  Color get aiBubbleBorder => accentInk.withValues(alpha: .24);
  Color get teamBubble => coral.withValues(alpha: .13);
  Color get teamBubbleBorder => coral.withValues(alpha: .28);
  Color get waitingBackground => warn.withValues(alpha: .10);
  Color get waitingBorder => warn.withValues(alpha: .35);
  Color get waitingLateBackground => warn.withValues(alpha: .22);
  Color get noteBackground => purple.withValues(alpha: .15);
  Color get noteBorder => purple.withValues(alpha: .28);

  /// Nền avatar, cố định theo [seed] (`session_id`).
  Color avatarFor(String seed) {
    var hash = 0;
    for (final unit in seed.codeUnits) {
      hash = (hash * 31 + unit) & 0xFFFFFFFF;
    }
    return [
      teal.withValues(alpha: .12),
      purple.withValues(alpha: .15),
      coral.withValues(alpha: .12),
      avatarNeutral,
    ][hash % 4];
  }

  /// Nền huy hiệu kênh, biểu tượng vẽ màu trắng. Kênh lạ dùng màu kênh web.
  static Color channel(String channel) => switch (channel) {
    'whatsapp' => const Color(0xFF1DA851),
    'messenger' => const Color(0xFF0A7CFF),
    'instagram' => const Color(0xFFD62976),
    'telegram' => const Color(0xFF1E88C7),
    'slack' => const Color(0xFF4A154B),
    'line' => const Color(0xFF06A845),
    'shopify' => const Color(0xFF5E8E3E),
    'zalo_personal' => const Color(0xFF0068FF),
    _ => const Color(0xFF5B6472),
  };

  @override
  AppColors copyWith({
    Color? accentSolid,
    Color? onAccentSolid,
    Color? accentInk,
    Color? text2,
    Color? coral,
    Color? teal,
    Color? purple,
    Color? warn,
    Color? positive,
    Color? customerBubble,
    Color? avatarNeutral,
  }) => AppColors(
    accentSolid: accentSolid ?? this.accentSolid,
    onAccentSolid: onAccentSolid ?? this.onAccentSolid,
    accentInk: accentInk ?? this.accentInk,
    text2: text2 ?? this.text2,
    coral: coral ?? this.coral,
    teal: teal ?? this.teal,
    purple: purple ?? this.purple,
    warn: warn ?? this.warn,
    positive: positive ?? this.positive,
    customerBubble: customerBubble ?? this.customerBubble,
    avatarNeutral: avatarNeutral ?? this.avatarNeutral,
  );

  @override
  AppColors lerp(AppColors? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppColors(
      accentSolid: mix(accentSolid, other.accentSolid),
      onAccentSolid: mix(onAccentSolid, other.onAccentSolid),
      accentInk: mix(accentInk, other.accentInk),
      text2: mix(text2, other.text2),
      coral: mix(coral, other.coral),
      teal: mix(teal, other.teal),
      purple: mix(purple, other.purple),
      warn: mix(warn, other.warn),
      positive: mix(positive, other.positive),
      customerBubble: mix(customerBubble, other.customerBubble),
      avatarNeutral: mix(avatarNeutral, other.avatarNeutral),
    );
  }
}

abstract final class AppTheme {
  static final ThemeData dark = _build(
    colors: AppColors.dark,
    background: const Color(0xFF0B0C10),
    scheme: const ColorScheme(
      brightness: Brightness.dark,
      primary: Color(0xFFC9F24E),
      onPrimary: Color(0xFF0B0C10),
      secondary: Color(0xFFC9F24E),
      onSecondary: Color(0xFF0B0C10),
      error: Color(0xFFFF6B6B),
      onError: Color(0xFF0B0C10),
      surface: Color(0xFF13151C),
      onSurface: Color(0xFFF5F6F8),
      surfaceContainerLow: Color(0xFF0E0F14),
      onSurfaceVariant: Color(0xFF9CA3B0),
      outline: Color(0xFF9CA3B0),
      outlineVariant: Color.from(alpha: .10, red: 1, green: 1, blue: 1),
    ),
  );

  static final ThemeData light = _build(
    colors: AppColors.light,
    background: const Color(0xFFEEF0F4),
    scheme: const ColorScheme(
      brightness: Brightness.light,
      primary: Color(0xFF416A0A),
      onPrimary: Color(0xFFFFFFFF),
      secondary: Color(0xFF416A0A),
      onSecondary: Color(0xFFFFFFFF),
      error: Color(0xFFB33F3F),
      onError: Color(0xFFFFFFFF),
      surface: Color(0xFFFFFFFF),
      onSurface: Color(0xFF171A21),
      surfaceContainerLow: Color(0xFFFFFFFF),
      onSurfaceVariant: Color(0xFF5C6473),
      outline: Color(0xFF5C6473),
      outlineVariant: Color(0x1711151E),
    ),
  );

  static ThemeData _build({
    required AppColors colors,
    required Color background,
    required ColorScheme scheme,
  }) {
    const text = TextTheme(
      headlineSmall: TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
      titleLarge: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
      titleMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      bodyLarge: TextStyle(fontSize: 16, height: 1.45),
      bodyMedium: TextStyle(fontSize: 14),
      bodySmall: TextStyle(fontSize: 12),
      labelLarge: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      labelMedium: TextStyle(fontSize: 12),
      labelSmall: TextStyle(fontSize: 12),
    );
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.button),
    );
    const buttonSize = Size(64, AppSizes.minTouch);
    OutlineInputBorder inputBorder(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.input),
          borderSide: BorderSide(color: color, width: width),
        );
    return ThemeData(
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      textTheme: text,
      extensions: [colors],
      materialTapTargetSize: MaterialTapTargetSize.padded,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surfaceContainerLow,
        foregroundColor: scheme.onSurface,
        scrolledUnderElevation: 0,
        shape: Border(bottom: BorderSide(color: scheme.outlineVariant)),
      ),
      cardTheme: CardThemeData(
        color: scheme.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        thickness: 1,
        space: 1,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: colors.accentSolid,
          foregroundColor: colors.onAccentSolid,
          minimumSize: buttonSize,
          shape: buttonShape,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: scheme.onSurface,
          minimumSize: buttonSize,
          shape: buttonShape,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: buttonSize,
          shape: buttonShape,
        ),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: scheme.surface,
        border: inputBorder(scheme.outline),
        enabledBorder: inputBorder(scheme.outline),
        focusedBorder: inputBorder(scheme.primary, 2),
        errorBorder: inputBorder(scheme.error),
        focusedErrorBorder: inputBorder(scheme.error, 2),
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
