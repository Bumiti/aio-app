import 'package:material_ui/material_ui.dart';

const tilyDefaultAccent = Color(0xff146a52);
const tilyPalette = [
  tilyDefaultAccent,
  Color(0xff285ab6),
  Color(0xff7651bc),
  Color(0xffb93066),
  Color(0xffbb571b),
  Color(0xffa87b10),
];

abstract final class AioStyle {
  static const gutter = 16.0;
  static const field = BorderRadius.all(Radius.circular(12));
  static const card = BorderRadius.all(Radius.circular(16));
  static const hero = BorderRadius.all(Radius.circular(24));
  static const action = Size(0, 52);
  static const content = EdgeInsets.fromLTRB(gutter, 12, gutter, 24);
  static const maxWidth = 680.0;
  static const font = 'Be Vietnam Pro';
}

ThemeData tilyTheme(Color accent, Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: accent,
    brightness: brightness,
  );
  var primary = dark ? Color.lerp(accent, Colors.white, .56)! : accent;
  while (!dark && primary.computeLuminance() > .16) {
    primary = Color.lerp(primary, Colors.black, .06)!;
  }
  final colors = scheme.copyWith(
    primary: primary,
    onPrimary: dark ? const Color(0xff101916) : Colors.white,
    surface: dark ? const Color(0xff101615) : const Color(0xfff5f7f7),
    surfaceContainerLowest: dark ? const Color(0xff1b2423) : Colors.white,
    surfaceContainerLow: dark ? const Color(0xff202a28) : Colors.white,
    onSurface: dark ? const Color(0xfff0f6f4) : const Color(0xff172523),
    onSurfaceVariant: dark ? const Color(0xffbccac6) : const Color(0xff52625f),
    outlineVariant: dark ? const Color(0xff394643) : const Color(0xffdce4e2),
  );
  TextStyle style(double size, FontWeight weight, [double height = 1.42]) =>
      TextStyle(
        fontFamily: AioStyle.font,
        fontSize: size,
        fontWeight: weight,
        height: height,
      );
  const bold = FontWeight.w700;
  const semi = FontWeight.w600;
  final type = TextTheme(
    headlineLarge: style(32, bold, 1.2),
    headlineMedium: style(28, bold, 1.25),
    headlineSmall: style(24, bold, 1.3),
    titleLarge: style(20, bold, 1.35),
    titleMedium: style(16, semi),
    titleSmall: style(14, semi),
    bodyLarge: style(16, FontWeight.w400),
    bodyMedium: style(14, FontWeight.w400),
    bodySmall: style(
      12,
      FontWeight.w400,
    ).copyWith(color: colors.onSurfaceVariant),
    labelLarge: style(15, semi),
    labelMedium: style(13, FontWeight.w500),
    labelSmall: style(12, semi),
  );
  const control = RoundedRectangleBorder(borderRadius: AioStyle.field);
  OutlineInputBorder outline(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: AioStyle.field,
        borderSide: BorderSide(color: color, width: width),
      );
  return ThemeData(
    useMaterial3: true,
    fontFamily: AioStyle.font,
    textTheme: type,
    colorScheme: colors,
    scaffoldBackgroundColor: colors.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: colors.surface,
      foregroundColor: colors.onSurface,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      titleTextStyle: type.titleLarge!.copyWith(color: colors.onSurface),
      centerTitle: false,
    ),
    cardTheme: CardThemeData(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: colors.surfaceContainerLowest,
      shape: const RoundedRectangleBorder(borderRadius: AioStyle.card),
      clipBehavior: Clip.antiAlias,
    ),
    listTileTheme: ListTileThemeData(
      iconColor: colors.onSurfaceVariant,
      titleTextStyle: type.titleSmall!.copyWith(color: colors.onSurface),
      subtitleTextStyle: type.bodySmall,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      minLeadingWidth: 24,
      horizontalTitleGap: 12,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: AioStyle.action,
        shape: control,
        textStyle: type.labelLarge,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: AioStyle.action,
        shape: control,
        side: BorderSide(color: colors.outlineVariant),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        shape: control,
        minimumSize: const Size(0, 48),
        textStyle: type.titleSmall,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colors.surfaceContainerLowest,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: outline(colors.outlineVariant),
      enabledBorder: outline(colors.outlineVariant),
      focusedBorder: outline(colors.primary, 2),
      errorBorder: outline(colors.error),
      focusedErrorBorder: outline(colors.error, 2),
      errorMaxLines: 3,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: colors.surfaceContainerLowest,
      selectedColor: colors.primaryContainer,
      secondarySelectedColor: colors.primaryContainer,
      side: BorderSide.none,
      shape: control,
      labelStyle: type.labelMedium!.copyWith(color: colors.onSurface),
      secondaryLabelStyle: type.titleSmall!.copyWith(
        color: colors.onPrimaryContainer,
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        shape: control,
        minimumSize: const Size(0, 48),
        side: BorderSide(color: colors.outlineVariant),
        selectedBackgroundColor: colors.primary,
        selectedForegroundColor: colors.onPrimary,
        backgroundColor: colors.surfaceContainerLowest,
        foregroundColor: colors.onSurfaceVariant,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: colors.surfaceContainerLowest,
      indicatorColor: colors.primaryContainer,
      elevation: 0,
      height: 72,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => type.labelSmall!.copyWith(
          color: states.contains(WidgetState.selected)
              ? colors.primary
              : colors.onSurfaceVariant,
        ),
      ),
    ),
    dividerTheme: DividerThemeData(
      space: 1,
      thickness: 1,
      color: colors.outlineVariant,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: colors.surfaceContainerLowest,
      shape: const RoundedRectangleBorder(borderRadius: AioStyle.hero),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: colors.surfaceContainerLowest,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: control,
    ),
  );
}

class TiLySwatches extends StatelessWidget {
  const TiLySwatches({
    super.key,
    required this.selected,
    required this.onSelect,
  });

  final Color selected;
  final ValueChanged<Color> onSelect;

  @override
  Widget build(BuildContext context) => GridView.count(
    crossAxisCount: 3,
    crossAxisSpacing: 8,
    mainAxisSpacing: 8,
    mainAxisExtent: 48,
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    children: [
      for (final color in tilyPalette)
        Semantics(
          selected: color == selected,
          child: Tooltip(
            message: colorHex(color),
            child: InkWell(
              borderRadius: AioStyle.field,
              onTap: () => onSelect(color),
              child: Ink(
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: AioStyle.field,
                ),
                child: color == selected
                    ? Icon(
                        Icons.check,
                        color:
                            ThemeData.estimateBrightnessForColor(color) ==
                                Brightness.dark
                            ? Colors.white
                            : Colors.black,
                      )
                    : null,
              ),
            ),
          ),
        ),
    ],
  );
}

String colorHex(Color color) =>
    '#${(color.toARGB32() & 0xffffff).toRadixString(16).padLeft(6, '0').toUpperCase()}';
