class EmailValidator {
  static String? validateEmail(String email) {
    if (email.trim().isEmpty) {
      return null;
    }

    final emailRegex = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

    if (!emailRegex.hasMatch(email.trim())) {
      return 'Please enter a valid email address';
    }

    return null;
  }
}
