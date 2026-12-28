import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'data/register_store.dart';
import 'ui/app_scope.dart';
import 'ui/home_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // The register holds passport data, so it goes in the app's own private
  // directory and nowhere else. If the device will not give the app a
  // directory, the app still opens and still works for this session, and says
  // on screen that nothing is being kept - rather than failing to start or,
  // worse, quietly losing entries.
  RegisterStore store;
  try {
    final String directory = (await getApplicationDocumentsDirectory()).path;
    store = RegisterStore(
      LocalRegisterFile('$directory/cform-register/register.json'),
    );
  } on Object {
    store = RegisterStore(MemoryRegisterFile(), persistent: false);
  }
  await store.load();

  runApp(CFormRegisterApp(store: store));
}

class CFormRegisterApp extends StatefulWidget {
  const CFormRegisterApp({required this.store, super.key});

  final RegisterStore store;

  @override
  State<CFormRegisterApp> createState() => _CFormRegisterAppState();
}

class _CFormRegisterAppState extends State<CFormRegisterApp> {
  @override
  void dispose() {
    widget.store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RegisterScope(
      notifier: widget.store,
      child: MaterialApp(
        title: 'Foreign guest register (Form III)',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        home: const HomeScreen(),
      ),
    );
  }
}
