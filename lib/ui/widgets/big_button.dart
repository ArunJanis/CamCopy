import 'package:material_ui/material_ui.dart';

import '../brand.dart';

enum BigButtonKind {
  /// Gold: the one thing to do next, such as COPY.
  main,

  /// White: going back or doing something else, such as SCAN AGAIN.
  plain,
}

/// A full-width button with a large label and an icon, easy to hit with
/// shaky hands and easy to read with weak eyes. Never shorter than
/// [minHeight]. When [onPressed] is null it is shown as not ready and does
/// nothing. Leave out [icon] where two buttons share a row. The label stays
/// on one line, shrinking a little if it must, so buttons side by side keep
/// the same height and the camera picture above them never jumps.
class BigButton extends StatelessWidget {
  const BigButton({
    super.key,
    required this.label,
    this.icon,
    required this.onPressed,
    this.kind = BigButtonKind.main,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final BigButtonKind kind;

  static const double minHeight = 72;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final (Color background, Color foreground) = switch ((kind, enabled)) {
      (_, false) => (Brand.navyRaised, Brand.softOnNavy),
      (BigButtonKind.main, true) => (Brand.gold, Brand.navy),
      (BigButtonKind.plain, true) => (Brand.white, Brand.navy),
    };

    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: minHeight,
              minWidth: double.infinity,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon case final icon?) ...[
                    Icon(icon, size: 32, color: foreground),
                    const SizedBox(width: 14),
                  ],
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        maxLines: 1,
                        style: TextStyle(
                          color: foreground,
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
