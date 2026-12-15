import 'package:flutter/widgets.dart';

import '../data/register_store.dart';

/// The register, reachable from any screen.
class RegisterScope extends InheritedNotifier<RegisterStore> {
  const RegisterScope({
    required RegisterStore super.notifier,
    required super.child,
    super.key,
  });

  static RegisterStore of(BuildContext context) {
    final RegisterScope? scope = context
        .dependOnInheritedWidgetOfExactType<RegisterScope>();
    assert(scope != null, 'No RegisterScope above this widget.');
    return scope!.notifier!;
  }
}
