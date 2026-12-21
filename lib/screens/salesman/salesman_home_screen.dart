import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import 'salesman_shell.dart';

/// Legacy entry point kept as a thin wrapper around [SalesmanShell].
class SalesmanHomeScreen extends StatelessWidget {
  final Session session;
  const SalesmanHomeScreen({super.key, required this.session});

  @override
  Widget build(BuildContext context) => SalesmanShell(session: session);
}
