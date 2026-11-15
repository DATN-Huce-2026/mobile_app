import 'package:material_ui/material_ui.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: scheme.primary,
      body: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.accessibility_new, size: 72, color: scheme.onPrimary),
          const SizedBox(height: 16),
          Text('PhysioCare',
              style: TextStyle(
                  color: scheme.onPrimary, fontSize: 28, fontWeight: FontWeight.bold)),
          const SizedBox(height: 24),
          CircularProgressIndicator(color: scheme.onPrimary),
        ]),
      ),
    );
  }
}
