// Salt as EU labels print it, in g, for the app's sodium, stored in mg per
// 100 g (D81). Metric shows salt; imperial keeps sodium in mg.

/// Salt in g from sodium in mg: salt = sodium × 2.5.
double saltGFromSodiumMg(double sodiumMg) => sodiumMg * 2.5 / 1000;

/// Sodium in mg from salt in g.
double sodiumMgFromSaltG(double saltG) => saltG * 400;

/// [value] to at most [decimals], without trailing zeros: 0.010 is "0.01".
String _trimmed(double value, int decimals) {
  final text = value.toStringAsFixed(decimals);
  if (!text.contains('.')) return text;
  return text.replaceFirst(RegExp(r'\.?0+$'), '');
}

/// The salt field's text for a stored sodium: to 3 decimals, so a label's
/// 0.01 g stays 0.01; empty when sodium is not known.
String saltFieldText(double? sodiumMg) =>
    sodiumMg == null ? '' : _trimmed(saltGFromSodiumMg(sodiumMg), 3);

/// The salt field's text as sodium in mg, for the save; text that is no
/// number is left as typed.
String sodiumTextFromSalt(String saltText) {
  final salt = double.tryParse(saltText.trim());
  return salt == null ? saltText : _trimmed(sodiumMgFromSaltG(salt), 3);
}

/// Salt as the food page shows it: 2 decimals under 1 g, one under 10,
/// whole above; a trace reads "<0.01 g", not none.
String saltAmountText(double saltG) {
  if (saltG > 0 && saltG < 0.005) return '<0.01 g';
  if (saltG < 1) return '${_trimmed(saltG, 2)} g';
  return '${_trimmed(saltG, saltG >= 10 ? 0 : 1)} g';
}
