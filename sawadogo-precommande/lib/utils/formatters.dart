import 'package:intl/intl.dart';

final NumberFormat _fcfa = NumberFormat.decimalPattern('fr_FR');

/// 125000 -> "125 000 FCFA"
String formatFcfa(int amount, {bool withCurrency = true}) {
  // Le séparateur de milliers français est une espace insécable étroite ;
  // on la remplace par une espace insécable classique, mieux affichée partout.
  final n = _fcfa.format(amount).replaceAll(' ', ' ');
  return withCurrency ? '$n FCFA' : n;
}

/// Convertit une saisie libre ("125 000", "125.000") en entier.
int? parseFcfa(String input) {
  final digits = input.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isEmpty || digits.length > 12) return null;
  return int.tryParse(digits);
}

String formatDateTime(DateTime d) =>
    DateFormat('dd/MM/yyyy à HH:mm', 'fr_FR').format(d);

/// Normalise un texte pour la recherche (minuscules, sans accents).
String normalizeForSearch(String s) {
  const from = 'àâäáãåçéèêëíìîïñóòôöõúùûüýÿœæ';
  const to = 'aaaaaaceeeeiiiinooooouuuuyyoa';
  final lower = s.toLowerCase();
  final b = StringBuffer();
  for (final ch in lower.split('')) {
    final i = from.indexOf(ch);
    b.write(i >= 0 ? to[i] : ch);
  }
  return b.toString();
}
