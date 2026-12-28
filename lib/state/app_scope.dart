import 'package:material_ui/material_ui.dart' show BuildContext, InheritedNotifier;

import 'app_controller.dart';

/// Menyediakan [AppController] ke seluruh pohon widget dan membangun ulang
/// dependen saat controller memanggil `notifyListeners()`.
class AppScope extends InheritedNotifier<AppController> {
  const AppScope({
    super.key,
    required AppController controller,
    required super.child,
  }) : super(notifier: controller);

  static AppController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope tidak ditemukan di atas BuildContext ini.');
    return scope!.notifier!;
  }

  /// Baca tanpa mendaftarkan dependensi (untuk callback).
  static AppController read(BuildContext context) {
    final element = context.getElementForInheritedWidgetOfExactType<AppScope>();
    final scope = element?.widget as AppScope?;
    assert(scope != null, 'AppScope tidak ditemukan di atas BuildContext ini.');
    return scope!.notifier!;
  }
}
