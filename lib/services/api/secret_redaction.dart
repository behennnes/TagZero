/// Menghapus rahasia dari teks yang mungkin berasal dari error jaringan,
/// respons server, atau exception pihak ketiga sebelum ditampilkan/disimpan.
String redactSecret(String input, String secret) {
  if (input.isEmpty || secret.isEmpty) return input;
  final variants =
      <String>{
          secret,
          Uri.encodeQueryComponent(secret),
          Uri.encodeComponent(secret),
          Uri.encodeFull(secret),
        }.where((value) => value.isNotEmpty).toList()
        ..sort((a, b) => b.length.compareTo(a.length));
  var output = input;
  for (final variant in variants) {
    output = output.replaceAll(variant, '[redacted]');
  }
  return output;
}
