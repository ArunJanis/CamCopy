import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../logic/app_controller.dart';
import 'brand.dart';
import 'widgets/big_button.dart';

/// Settings, as one long page of big rows: the reading speed and what
/// happens after a copy. Every choice takes effect at once and is kept for
/// next time. DONE goes back to the camera. There is no language to choose:
/// the app finds the language of the writing by itself.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppController>();
    final slow = controller.slowSpeech;

    return Scaffold(
      backgroundColor: Brand.paper,
      body: Column(
        children: [
          const _Header('Settings'),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _SectionTitle('Reading speed'),
                  const _Note('How fast READ ALOUD speaks.'),
                  _ChoiceRow(
                    title: 'Normal',
                    chosen: !slow,
                    onTap: () => controller.setSlowSpeech(false),
                  ),
                  const SizedBox(height: 10),
                  _ChoiceRow(
                    title: 'Slow',
                    chosen: slow,
                    onTap: () => controller.setSlowSpeech(true),
                  ),
                  const SizedBox(height: 28),
                  const _SectionTitle('After copying'),
                  _OnOffRow(
                    title: 'Say “Copied” out loud',
                    on: controller.sayCopied,
                    onTap: () => controller.setSayCopied(!controller.sayCopied),
                  ),
                  const SizedBox(height: 10),
                  _OnOffRow(
                    title: 'Vibrate',
                    on: controller.vibrate,
                    onTap: () => controller.setVibrate(!controller.vibrate),
                  ),
                  const SizedBox(height: 28),
                  const _SectionTitle('About'),
                  const _Note(
                    'CamCopy by Marco SofBox Dex.\n'
                    'CamCopy finds the language of the writing by itself. It '
                    'reads English, German, French, Spanish and other '
                    'languages with the same alphabet, and also Hindi, '
                    'Marathi, Nepali, Chinese, Japanese and Korean.\n'
                    'The camera pictures and the text you copy stay on your '
                    'phone. They are never saved or sent anywhere.',
                  ),
                ],
              ),
            ),
          ),
          ColoredBox(
            color: Brand.navy,
            child: SafeArea(
              top: false,
              minimum: const EdgeInsets.all(16),
              child: BigButton(
                label: 'DONE',
                icon: Icons.check_rounded,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Navy bar at the top with the page's name.
class _Header extends StatelessWidget {
  const _Header(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Brand.navy,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: const TextStyle(
                color: Brand.white,
                fontSize: 30,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
      child: Semantics(
        header: true,
        child: Text(
          text,
          style: const TextStyle(
            color: Brand.navy,
            fontSize: 24,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 14),
      child: Text(
        text,
        style: const TextStyle(
          color: Brand.ink,
          fontSize: 20,
          fontWeight: FontWeight.w500,
          height: 1.35,
        ),
      ),
    );
  }
}

/// One choice out of several: a big white row with a round mark at the end,
/// filled in and edged in gold when chosen.
class _ChoiceRow extends StatelessWidget {
  const _ChoiceRow({
    required this.title,
    required this.chosen,
    required this.onTap,
  });

  final String title;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: chosen,
      inMutuallyExclusiveGroup: true,
      child: _RowCard(
        highlighted: chosen,
        onTap: onTap,
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  color: Brand.ink,
                  fontSize: 24,
                  fontWeight: FontWeight.w600,
                  height: 1.3,
                ),
              ),
            ),
            const SizedBox(width: 12),
            ExcludeSemantics(
              child: Icon(
                chosen
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: 32,
                color: Brand.navy,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A choice that is on or off: a big white row with a clear ON or OFF
/// label at the end. Tapping anywhere on it switches it.
class _OnOffRow extends StatelessWidget {
  const _OnOffRow({required this.title, required this.on, required this.onTap});

  final String title;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: on,
      child: _RowCard(
        highlighted: false,
        onTap: onTap,
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  color: Brand.ink,
                  fontSize: 24,
                  fontWeight: FontWeight.w600,
                  height: 1.3,
                ),
              ),
            ),
            const SizedBox(width: 12),
            ExcludeSemantics(
              child: Container(
                constraints: const BoxConstraints(minWidth: 76, minHeight: 44),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: on ? Brand.gold : Brand.white,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: on ? Brand.navy : Brand.edge,
                    width: 2,
                  ),
                ),
                child: Text(
                  on ? 'ON' : 'OFF',
                  style: const TextStyle(
                    color: Brand.navy,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The white, tappable card behind every row on this page.
class _RowCard extends StatelessWidget {
  const _RowCard({
    required this.highlighted,
    required this.onTap,
    required this.child,
  });

  final bool highlighted;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Brand.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: highlighted
            ? const BorderSide(color: Brand.gold, width: 4)
            : const BorderSide(color: Brand.edge, width: 2),
      ),
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 14, 10),
            child: child,
          ),
        ),
      ),
    );
  }
}
