import 'package:material_ui/material_ui.dart';

import '../../core/design/app_palette.dart';
import '../../core/design/app_theme.dart';

/// Teks monospace dengan angka tabular untuk harga, jumlah, dan hitung mundur.
class MonoText extends StatelessWidget {
  const MonoText(
    this.text, {
    super.key,
    this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
  });

  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;

  @override
  Widget build(BuildContext context) {
    final base = style ?? Theme.of(context).textTheme.bodySmall!;
    return Text(
      text,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: overflow,
      style: base.copyWith(
        fontFamily: AppTheme.monoFont,
        fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
      ),
    );
  }
}

/// Tile merek kecil (latar transparan + tanda tiket, border hairline).
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 28});

  final double size;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: palette.border, width: 1),
      ),
      child: Image.asset(
        'assets/branding/tagzero_mark.png',
        fit: BoxFit.contain,
        semanticLabel: 'Tanda TagZero',
      ),
    );
  }
}

enum AppButtonVariant { primary, secondary, danger, ghost }

/// Tombol datar radius 6 tanpa elevasi.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.variant = AppButtonVariant.secondary,
    this.compact = false,
    this.expand = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final AppButtonVariant variant;
  final bool compact;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final enabled = onPressed != null;
    final Color background;
    final Color foreground;
    final Color borderColor;
    switch (variant) {
      case AppButtonVariant.primary:
        background = enabled ? palette.action : palette.surfaceElevated;
        foreground = enabled ? palette.onAction : palette.textSecondary;
        borderColor = enabled ? palette.action : palette.border;
      case AppButtonVariant.secondary:
        background = palette.surface;
        foreground = enabled ? palette.textPrimary : palette.textSecondary;
        borderColor = palette.border;
      case AppButtonVariant.danger:
        background = palette.surface;
        foreground = enabled ? palette.accentDanger : palette.textSecondary;
        borderColor = enabled
            ? palette.accentDanger.withValues(alpha: 0.65)
            : palette.border;
      case AppButtonVariant.ghost:
        background = Colors.transparent;
        foreground = enabled ? palette.textSecondary : palette.textSecondary;
        borderColor = Colors.transparent;
    }

    final height = compact ? 34.0 : 40.0;
    final child = Material(
      color: background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: BorderSide(color: borderColor, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: Container(
          height: height,
          padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 12),
          alignment: expand ? Alignment.center : null,
          child: Row(
            mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              if (icon != null) ...<Widget>[
                Icon(icon, size: compact ? 15 : 16, color: foreground),
                if (label.isNotEmpty) const SizedBox(width: 6),
              ],
              if (label.isNotEmpty)
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTheme.uiFont,
                      fontSize: compact ? 12.5 : 13.5,
                      fontWeight: FontWeight.w600,
                      color: foreground,
                      height: 1.1,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    return expand ? SizedBox(width: double.infinity, child: child) : child;
  }
}

/// Chip datar radius 6. Dipakai untuk preset, platform, filter aktif, dan
/// pilihan di dalam bottom sheet.
class AppChip extends StatelessWidget {
  const AppChip({
    super.key,
    required this.label,
    this.selected = false,
    this.onTap,
    this.onLongPress,
    this.onDeleted,
    this.deleteKey,
    this.deleteSemanticLabel,
    this.leading,
    this.dense = false,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onDeleted;
  final Key? deleteKey;
  final String? deleteSemanticLabel;
  final IconData? leading;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final foreground = selected ? palette.textPrimary : palette.textSecondary;
    return Material(
      color: selected ? palette.surfaceElevated : palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: BorderSide(
          color: selected ? palette.action : palette.border,
          width: 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Container(
          height: dense ? 32 : 36,
          padding: EdgeInsets.only(
            left: onDeleted == null ? 10 : 10,
            right: onDeleted == null ? 10 : 6,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (leading != null) ...<Widget>[
                Icon(leading, size: 15, color: foreground),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTheme.uiFont,
                  fontSize: dense ? 12 : 12.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: foreground,
                  height: 1.1,
                ),
              ),
              if (onDeleted != null)
                Semantics(
                  button: true,
                  label: deleteSemanticLabel ?? 'Hapus $label',
                  child: GestureDetector(
                    key: deleteKey,
                    behavior: HitTestBehavior.opaque,
                    onTap: onDeleted,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 6, right: 2),
                      child: Icon(
                        Icons.close_rounded,
                        size: 15,
                        color: foreground,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Kartu datar dengan border 1px dan radius 10.
class FlatCard extends StatelessWidget {
  const FlatCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderColor,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor ?? palette.border, width: 1),
      ),
      child: child,
    );
  }
}

/// Label bagian kecil bergaya teknis (huruf kapital, tracking 0.8).
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Text(
      text.toUpperCase(),
      style: TextStyle(
        fontFamily: AppTheme.uiFont,
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.8,
        color: palette.textSecondary,
      ),
    );
  }
}

/// Panel empty state datar: border 1px, ikon outline, pesan, dan aksi.
class EmptyStatePanel extends StatelessWidget {
  const EmptyStatePanel({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.detail,
    this.actions = const <Widget>[],
    this.danger = false,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? detail;
  final List<Widget> actions;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: danger ? palette.accentDanger : palette.border,
          width: 1,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: palette.surfaceElevated,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: danger ? palette.accentDanger : palette.border,
                width: 1,
              ),
            ),
            child: Icon(
              icon,
              size: 22,
              color: danger ? palette.accentDanger : palette.textSecondary,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: textTheme.bodySmall,
          ),
          if (detail != null) ...<Widget>[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              decoration: BoxDecoration(
                color: palette.background,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: palette.border, width: 1),
              ),
              child: MonoText(
                detail!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.4,
                  fontWeight: FontWeight.w500,
                  color: danger ? palette.accentDanger : palette.textSecondary,
                ),
              ),
            ),
          ],
          if (actions.isNotEmpty) ...<Widget>[
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: actions,
            ),
          ],
        ],
      ),
    );
  }
}

/// SnackBar datar radius 6 tanpa elevasi.
void showAppSnackBar(
  BuildContext context,
  String message, {
  bool error = false,
  String? actionLabel,
  VoidCallback? onAction,
}) {
  final palette = context.palette;
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        backgroundColor: palette.surfaceElevated,
        duration: const Duration(seconds: 3),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(6),
          side: BorderSide(
            color: error ? palette.accentDanger : palette.border,
            width: 1,
          ),
        ),
        content: Text(
          message,
          style: TextStyle(
            fontFamily: AppTheme.uiFont,
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: error ? palette.accentDanger : palette.textPrimary,
          ),
        ),
        action: actionLabel != null && onAction != null
            ? SnackBarAction(
                label: actionLabel,
                textColor: palette.action,
                onPressed: onAction,
              )
            : null,
      ),
    );
}

Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  return showDialog<T>(
    context: context,
    builder: (dialogContext) {
      final palette = dialogContext.palette;
      return Dialog(
        backgroundColor: palette.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: palette.border, width: 1),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: builder(dialogContext),
          ),
        ),
      );
    },
  );
}

Future<T?> showAppBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    elevation: 0,
    barrierColor: const Color(0x990F1115),
    builder: (sheetContext) {
      final palette = sheetContext.palette;
      return Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
            border: Border(top: BorderSide(color: palette.border, width: 1)),
          ),
          clipBehavior: Clip.antiAlias,
          child: SafeArea(top: false, child: builder(sheetContext)),
        ),
      );
    },
  );
}

/// Header seragam untuk bottom sheet: judul + tombol tutup.
class SheetHeader extends StatelessWidget {
  const SheetHeader({super.key, required this.title, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 10, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (subtitle != null) ...<Widget>[
                  const SizedBox(height: 3),
                  Text(subtitle!, style: textTheme.bodySmall),
                ],
              ],
            ),
          ),
          Semantics(
            button: true,
            label: 'Tutup',
            child: GestureDetector(
              key: const Key('sheet-close'),
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(context).pop(),
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Icon(
                  Icons.close_rounded,
                  size: 20,
                  color: palette.textSecondary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = 'Batal',
  bool destructive = false,
  Key? confirmKey,
}) async {
  final result = await showAppDialog<bool>(
    context: context,
    builder: (dialogContext) {
      final textTheme = Theme.of(dialogContext).textTheme;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            title,
            style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(message, style: textTheme.bodySmall),
          const SizedBox(height: 18),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              AppButton(
                label: cancelLabel,
                variant: AppButtonVariant.ghost,
                onPressed: () => Navigator.of(dialogContext).pop(false),
              ),
              AppButton(
                key: confirmKey,
                label: confirmLabel,
                variant: destructive
                    ? AppButtonVariant.danger
                    : AppButtonVariant.primary,
                onPressed: () => Navigator.of(dialogContext).pop(true),
              ),
            ],
          ),
        ],
      );
    },
  );
  return result ?? false;
}
