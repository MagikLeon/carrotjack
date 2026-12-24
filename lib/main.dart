import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'ui/screens/home_screen.dart';
import 'ui/theme/endfield_theme.dart';
import 'ui/widgets/enchantment_clock.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

  runApp(const ProviderScope(child: CarrotJackApp()));
}

class CarrotJackApp extends StatelessWidget {
  const CarrotJackApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '巫数乱斗：改',
      debugShowCheckedModeBanner: false,
      theme: buildEndfieldTheme(),
      builder: (context, child) => EnchantmentClockScope(
        child: child ?? const SizedBox.shrink(),
      ),
      home: const HomeScreen(),
    );
  }
}
