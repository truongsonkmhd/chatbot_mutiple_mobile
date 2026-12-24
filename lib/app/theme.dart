import 'package:flutter/material.dart';

abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
}

abstract final class AppRadius {
  static const double button = 24;
  static const double input = 10;
  static const double card = 12;
  static const double bubble = 12;
  static const double pill = 28;

  /// Ảnh và tệp thu nhỏ.
  static const double thumb = 6;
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

  /// Thấp hơn mức này (điện thoại nằm ngang) thì thanh dưới chỉ còn biểu tượng.
  static const double shortScreen = 500;
}

/// Màu ngoài ColorScheme. Lấy bằng `AppColors.of(context)`.
@immutable
final class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.header,
    required this.onHeader,
    required this.threadBackground,
    required this.accentSolid,
    required this.onAccentSolid,
    required this.aiInk,
    required this.teamBubble,
    required this.selectedFill,
    required this.neutralFill,
    required this.text2,
    required this.coral,
    required this.teal,
    required this.warn,
    required this.positive,
    required this.customerBubble,
  });

  static const dark = AppColors(
    header: Color(0xFF22262B),
    onHeader: Color(0xFFE9ECEF),
    threadBackground: Color(0xFF0D1013),
    accentSolid: Color(0xFF0068FF),
    onAccentSolid: Color(0xFFFFFFFF),
    aiInk: Color(0xFFC4B5FD),
    teamBubble: Color(0xFF12345E),
    selectedFill: Color(0xFF1B2F4B),
    neutralFill: Color(0xFF2C3138),
    text2: Color(0xFFE3E6EA),
    coral: Color(0xFFFDA27E),
    teal: Color(0xFF5EEAD4),
    warn: Color(0xFFFBBF24),
    positive: Color(0xFF6EE7B7),
    customerBubble: Color(0xFF262B31),
  );

  static const light = AppColors(
    header: Color(0xFF005AE0),
    onHeader: Color(0xFFFFFFFF),
    threadBackground: Color(0xFFE2E9F1),
    accentSolid: Color(0xFF005AE0),
    onAccentSolid: Color(0xFFFFFFFF),
    aiInk: Color(0xFF6D28D9),
    teamBubble: Color(0xFFDBEBFF),
    selectedFill: Color(0xFFE5EFFF),
    neutralFill: Color(0xFFEEF0F4),
    text2: Color(0xFF081C36),
    coral: Color(0xFFB93A0C),
    teal: Color(0xFF115E59),
    warn: Color(0xFF854D0E),
    positive: Color(0xFF047857),
    customerBubble: Color(0xFFFFFFFF),
  );

  static AppColors of(BuildContext context) =>
      Theme.of(context).extension<AppColors>()!;

  /// Thanh trên của mọi màn.
  final Color header;
  final Color onHeader;

  /// Nền phía sau các bong bóng.
  final Color threadBackground;

  /// Nền nút chính. Không dùng làm màu chữ trên nền sáng.
  final Color accentSolid;
  final Color onAccentSolid;

  /// Mọi thứ do AI làm: nhãn, bong bóng, đường trên biểu đồ.
  final Color aiInk;

  /// Bong bóng của nhân viên.
  final Color teamBubble;

  /// Dòng hoặc nút đang chọn.
  final Color selectedFill;

  /// Ô tìm và nhãn không mang màu riêng.
  final Color neutralFill;

  final Color text2;
  final Color coral;
  final Color teal;
  final Color warn;
  final Color positive;
  final Color customerBubble;

  static const _amber = Color(0xFFF59E0B);

  /// Pha lên nền bong bóng khách chứ không để trong suốt: để trong suốt thì
  /// màu ấm bị đục trên nền xanh của hội thoại.
  Color _tint(Color color, double alpha) =>
      Color.alphaBlend(color.withValues(alpha: alpha), customerBubble);

  Color get aiBubble => _tint(aiInk, .12);
  Color get aiBubbleBorder => aiInk.withValues(alpha: .24);

  Color get teamBubbleBorder => accentSolid.withValues(alpha: .28);
  Color get waitingBackground => _tint(_amber, .14);
  Color get waitingBorder => _tint(_amber, .60);
  Color get waitingLateBackground => _tint(_amber, .28);
  Color get noteBackground => _tint(teal, .12);
  Color get noteBorder => teal.withValues(alpha: .30);

  /// Nền avatar, cố định theo [seed] (`session_id`). Chữ bên trên màu trắng.
  static Color avatarFor(String seed) {
    var hash = 0;
    for (final unit in seed.codeUnits) {
      hash = (hash * 31 + unit) & 0xFFFFFFFF;
    }
    return avatars[hash % avatars.length];
  }

  static const avatars = [
    Color(0xFF0F766E),
    Color(0xFF7C3AED),
    Color(0xFFC2410C),
    Color(0xFF005AE0),
    Color(0xFFBE185D),
    Color(0xFF52617A),
  ];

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
    Color? header,
    Color? onHeader,
    Color? threadBackground,
    Color? accentSolid,
    Color? onAccentSolid,
    Color? aiInk,
    Color? teamBubble,
    Color? selectedFill,
    Color? neutralFill,
    Color? text2,
    Color? coral,
    Color? teal,
    Color? warn,
    Color? positive,
    Color? customerBubble,
  }) => AppColors(
    header: header ?? this.header,
    onHeader: onHeader ?? this.onHeader,
    threadBackground: threadBackground ?? this.threadBackground,
    accentSolid: accentSolid ?? this.accentSolid,
    onAccentSolid: onAccentSolid ?? this.onAccentSolid,
    aiInk: aiInk ?? this.aiInk,
    teamBubble: teamBubble ?? this.teamBubble,
    selectedFill: selectedFill ?? this.selectedFill,
    neutralFill: neutralFill ?? this.neutralFill,
    text2: text2 ?? this.text2,
    coral: coral ?? this.coral,
    teal: teal ?? this.teal,
    warn: warn ?? this.warn,
    positive: positive ?? this.positive,
    customerBubble: customerBubble ?? this.customerBubble,
  );

  @override
  AppColors lerp(AppColors? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppColors(
      header: mix(header, other.header),
      onHeader: mix(onHeader, other.onHeader),
      threadBackground: mix(threadBackground, other.threadBackground),
      accentSolid: mix(accentSolid, other.accentSolid),
      onAccentSolid: mix(onAccentSolid, other.onAccentSolid),
      aiInk: mix(aiInk, other.aiInk),
      teamBubble: mix(teamBubble, other.teamBubble),
      selectedFill: mix(selectedFill, other.selectedFill),
      neutralFill: mix(neutralFill, other.neutralFill),
      text2: mix(text2, other.text2),
      coral: mix(coral, other.coral),
      teal: mix(teal, other.teal),
      warn: mix(warn, other.warn),
      positive: mix(positive, other.positive),
      customerBubble: mix(customerBubble, other.customerBubble),
    );
  }
}

abstract final class AppTheme {
  static final ThemeData dark = _build(
    colors: AppColors.dark,
    background: const Color(0xFF14171A),
    scheme: const ColorScheme(
      brightness: Brightness.dark,
      primary: Color(0xFF7DB6FF),
      onPrimary: Color(0xFF14171A),
      primaryContainer: Color(0xFF1B2F4B),
      onPrimaryContainer: Color(0xFFDBE7FF),
      secondary: Color(0xFF7DB6FF),
      onSecondary: Color(0xFF14171A),
      secondaryContainer: Color(0xFF1B2F4B),
      onSecondaryContainer: Color(0xFFDBE7FF),
      error: Color(0xFFFCA5A5),
      onError: Color(0xFF14171A),
      surface: Color(0xFF1C2024),
      onSurface: Color(0xFFE9ECEF),
      surfaceContainerLow: Color(0xFF1C2024),
      onSurfaceVariant: Color(0xFFA6AFBA),
      outline: Color(0xFF7D8794),
      outlineVariant: Color(0xFF31373E),
    ),
  );

  static final ThemeData light = _build(
    colors: AppColors.light,
    background: const Color(0xFFF4F5F7),
    scheme: const ColorScheme(
      brightness: Brightness.light,
      primary: Color(0xFF005AE0),
      onPrimary: Color(0xFFFFFFFF),
      primaryContainer: Color(0xFFE5EFFF),
      onPrimaryContainer: Color(0xFF0047B3),
      secondary: Color(0xFF005AE0),
      onSecondary: Color(0xFFFFFFFF),
      secondaryContainer: Color(0xFFE5EFFF),
      onSecondaryContainer: Color(0xFF0047B3),
      error: Color(0xFFB91C1C),
      onError: Color(0xFFFFFFFF),
      surface: Color(0xFFFFFFFF),
      onSurface: Color(0xFF081C36),
      surfaceContainerLow: Color(0xFFFFFFFF),
      onSurfaceVariant: Color(0xFF52617A),
      outline: Color(0xFF7A8799),
      outlineVariant: Color(0xFFE3E6EB),
    ),
  );

  static ThemeData _build({
    required AppColors colors,
    required Color background,
    required ColorScheme scheme,
  }) {
    // Khoảng cách chữ mặc định của Material quá thưa với tiếng Việt có dấu.
    const text = TextTheme(
      headlineSmall: TextStyle(
        fontSize: 26,
        height: 1.25,
        letterSpacing: -.2,
        fontWeight: FontWeight.w700,
      ),
      titleLarge: TextStyle(
        fontSize: 20,
        letterSpacing: -.1,
        fontWeight: FontWeight.w700,
      ),
      titleMedium: TextStyle(
        fontSize: 16,
        letterSpacing: 0,
        fontWeight: FontWeight.w600,
      ),
      bodyLarge: TextStyle(fontSize: 16, height: 1.45, letterSpacing: 0),
      bodyMedium: TextStyle(fontSize: 14, height: 1.4, letterSpacing: 0),
      bodySmall: TextStyle(fontSize: 12.5, height: 1.35, letterSpacing: 0),
      labelLarge: TextStyle(
        fontSize: 15,
        letterSpacing: 0,
        fontWeight: FontWeight.w600,
      ),
      labelMedium: TextStyle(fontSize: 12.5, letterSpacing: 0),
      labelSmall: TextStyle(fontSize: 12, letterSpacing: 0),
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
        backgroundColor: colors.header,
        foregroundColor: colors.onHeader,
        titleTextStyle: text.titleLarge?.copyWith(
          color: colors.onHeader,
          fontSize: 18,
          fontWeight: FontWeight.w600,
        ),
        scrolledUnderElevation: 0,
      ),
      cardTheme: CardThemeData(
        color: scheme.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: const StadiumBorder(),
        side: BorderSide(color: scheme.outlineVariant),
        backgroundColor: scheme.surface,
        selectedColor: scheme.primaryContainer,
        checkmarkColor: scheme.onPrimaryContainer,
        labelStyle: text.bodyMedium?.copyWith(
          color: scheme.onSurface,
          fontWeight: FontWeight.w500,
        ),
        secondaryLabelStyle: text.bodyMedium?.copyWith(
          color: scheme.onPrimaryContainer,
          fontWeight: FontWeight.w600,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 68,
        elevation: 0,
        backgroundColor: scheme.surface,
        // Phần đang mở nhận ra bằng biểu tượng đặc và chữ đậm, không cần nền.
        indicatorColor: Colors.transparent,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? scheme.primary
                : scheme.onSurfaceVariant,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? text.labelSmall?.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w700,
                )
              : text.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surface,
        dragHandleColor: scheme.outline,
      ),
      dialogTheme: DialogThemeData(
        titleTextStyle: text.titleLarge?.copyWith(color: scheme.onSurface),
        backgroundColor: scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.input),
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
          side: BorderSide(color: scheme.outline),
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
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.input),
        ),
      ),
    );
  }
}
