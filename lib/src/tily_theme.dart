import 'package:material_ui/material_ui.dart';

const tilyDefaultAccent = Color(0xff146a52);
const tilyPalette = [
  tilyDefaultAccent,
  Color(0xffce3979),
  Color(0xffdf254a),
  Color(0xffc65a42),
  Color(0xffe4912c),
  Color(0xffb69a0a),
  Color(0xff04966d),
  Color(0xff5c9b70),
  Color(0xff548bbb),
  Color(0xff6e6cb0),
  Color(0xff9325cc),
  Color(0xff522284),
  Color(0xff395b64),
  Color(0xff6e7279),
];

ThemeData tilyTheme(Color accent, Brightness brightness) {
  final colors = ColorScheme.fromSeed(
    seedColor: accent,
    brightness: brightness,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: colors,
    scaffoldBackgroundColor: colors.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: colors.surface,
      foregroundColor: colors.onSurface,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colors.surfaceContainerLowest,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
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
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final color in tilyPalette)
        Semantics(
          selected: color == selected,
          child: Tooltip(
            message: colorHex(color),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => onSelect(color),
              child: Ink(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(10),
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
