import 'constants.dart';
import 'formatters.dart';

class Validators {
  Validators._();

  static String? required(String? v, {String field = 'Ce champ'}) {
    if (v == null || v.trim().isEmpty) return '$field est obligatoire.';
    return null;
  }

  static String? productName(String? v) {
    final r = required(v, field: 'Le nom');
    if (r != null) return r;
    if (v!.trim().length > 120) return '120 caractères maximum.';
    return null;
  }

  static String? price(String? v) {
    final r = required(v, field: 'Le prix');
    if (r != null) return r;
    final p = parseFcfa(v!);
    if (p == null) return 'Prix invalide.';
    if (p <= 0) return 'Le prix doit être supérieur à 0.';
    if (p > 1000000000) return 'Prix trop élevé.';
    return null;
  }

  static String? categoryName(String? v) {
    final r = required(v, field: 'Le nom');
    if (r != null) return r;
    if (v!.trim().length > 60) return '60 caractères maximum.';
    return null;
  }

  /// Numéro WhatsApp international : 8 à 15 chiffres, indicatif compris.
  static String? whatsapp(String? v) {
    final r = required(v, field: 'Le numéro');
    if (r != null) return r;
    if (v!.trim().length > 25) return '25 caractères maximum.';
    final digits = v.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 8 || digits.length > 15) {
      return 'Numéro invalide (indicatif pays compris, ex. +226 54 23 18 37).';
    }
    return null;
  }

  static String? newPassword(String? v) {
    if (v == null || v.length < AppConstants.minPasswordLength) {
      return 'Au moins ${AppConstants.minPasswordLength} caractères.';
    }
    if (!RegExp(r'[A-Za-z]').hasMatch(v) || !RegExp(r'[0-9]').hasMatch(v)) {
      return 'Utilisez des lettres et des chiffres.';
    }
    return null;
  }

  static String? email(String? v) {
    final r = required(v, field: 'L\'e-mail');
    if (r != null) return r;
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v!.trim())) {
      return 'Adresse e-mail invalide.';
    }
    return null;
  }

  static String? hexColor(String? v) {
    if (v == null || !RegExp(r'^#?[0-9a-fA-F]{6}$').hasMatch(v.trim())) {
      return 'Couleur au format #RRGGBB.';
    }
    return null;
  }
}
