import 'package:flutter/widgets.dart';

import 'ui/home_screen.dart';
import 'ui/panel.dart';

/// No Material or Cupertino: there are no stock controls to theme.
class FoorierApp extends StatelessWidget {
  const FoorierApp({super.key});

  @override
  Widget build(BuildContext context) => WidgetsApp(
    title: 'Foorier',
    color: const Color(0xff120a2a),
    debugShowCheckedModeBanner: false,
    textStyle: PanelStyle.body,
    pageRouteBuilder: <T>(RouteSettings settings, WidgetBuilder builder) =>
        PageRouteBuilder<T>(settings: settings, pageBuilder: (context, _, _) => builder(context)),
    home: const HomeScreen(),
  );
}
