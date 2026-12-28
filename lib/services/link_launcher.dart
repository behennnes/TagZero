import 'package:url_launcher/url_launcher.dart';

/// Membuka tautan promo/atribusi di aplikasi eksternal (browser).
///
/// Hanya skema `http`/`https` yang diizinkan. URL redirect CheapShark
/// (`/redirect?dealID=...`) dibuka lewat jalur ini, bukan dipanggil sebagai API.
class LinkLauncher {
  const LinkLauncher();

  Future<bool> openExternal(String url) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || uri.host.isEmpty) return false;
    if (uri.scheme != 'https' && uri.scheme != 'http') return false;
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } on Object {
      return false;
    }
  }
}
