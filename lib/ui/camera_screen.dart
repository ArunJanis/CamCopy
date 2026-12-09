import 'package:material_ui/material_ui.dart';

import 'brand.dart';

/// Main screen. For now it shows the "getting ready" view; the live camera
/// preview is added in the next step.
class CameraScreen extends StatelessWidget {
  const CameraScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Brand.navy,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 56,
                  height: 56,
                  child: CircularProgressIndicator(
                    color: Brand.gold,
                    strokeWidth: 6,
                  ),
                ),
                SizedBox(height: 32),
                Text(
                  'Getting the camera ready…',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Brand.white,
                    fontSize: 26,
                    fontWeight: FontWeight.w600,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
