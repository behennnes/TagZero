import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';

import '../core/formatters.dart';
import '../models/catalog_item.dart';
import '../services/ownership_matcher.dart';
import '../services/native_bridge.dart';
import '../state/app_scope.dart';
import 'widgets/common.dart';

/// Salin teks promo ke clipboard lalu tampilkan SnackBar konfirmasi.
Future<void> copyPromo(BuildContext context, CatalogItem item) async {
  await Clipboard.setData(ClipboardData(text: PromoText.build(item)));
  if (!context.mounted) return;
  showAppSnackBar(context, 'Teks promo disalin ke papan klip.');
}

/// Bagikan teks promo lewat share sheet Android (MethodChannel native).
Future<void> sharePromo(BuildContext context, CatalogItem item) async {
  final controller = AppScope.read(context);
  try {
    await controller.sharePromoText(
      PromoText.build(item),
      subject: item.title,
    );
  } on NativeShareException catch (error) {
    if (!context.mounted) return;
    showAppSnackBar(context, error.message, error: true);
  } on Object {
    if (!context.mounted) return;
    showAppSnackBar(context, 'Gagal membagikan promo.', error: true);
  }
}

/// Buka tautan promo di browser eksternal (termasuk redirect CheapShark).
Future<void> openPromo(BuildContext context, CatalogItem item) async {
  final controller = AppScope.read(context);
  final opened = await controller.openExternalUrl(item.targetUrl);
  if (!context.mounted || opened) return;
  showAppSnackBar(
    context,
    'Tautan promo tidak dapat dibuka di browser.',
    error: true,
  );
}


/// Tandai/batalkan "Dimiliki" untuk koleksi manual, dengan aksi Urungkan.
///
/// Kepemilikan hasil sinkronisasi resmi tidak pernah dapat dihapus dari sini.
void toggleOwnedWithUndo(BuildContext context, CatalogItem item) {
  final controller = AppScope.read(context);
  final ownership = controller.ownershipFor(item);
  if (ownership != null &&
      ownership.basis != OwnershipMatchBasis.manual) {
    showAppSnackBar(
      context,
      'Game ini sudah dimiliki lewat library ${ownership.provider}.',
    );
    return;
  }
  final previous = controller.owned
      .where((entry) => entry.itemId == item.id)
      .firstOrNull;
  final nowOwned = controller.toggleOwned(item);
  if (nowOwned) {
    showAppSnackBar(
      context,
      'Ditandai sebagai dimiliki.',
      actionLabel: 'Urungkan',
      onAction: () => controller.removeOwnedEntry(item.id),
    );
  } else if (previous != null) {
    showAppSnackBar(
      context,
      'Tanda dimiliki dibatalkan.',
      actionLabel: 'Urungkan',
      onAction: () => controller.restoreOwned(previous),
    );
  }
}
