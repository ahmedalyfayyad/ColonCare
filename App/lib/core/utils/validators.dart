class Validators {
  static String? validateEmail(String? value) {
    if (value == null || value.isEmpty) {
      return 'Email is required';
    }
    final emailRegex = RegExp(
      r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
    );
    if (!emailRegex.hasMatch(value)) {
      return 'Enter a valid email address';
    }
    return null;
  }

  /// [register] enforces stronger rules for new accounts; sign-in keeps Firebase minimum (6+).
  static String? validatePassword(String? value, {bool register = false}) {
    if (value == null || value.isEmpty) {
      return 'Password is required';
    }
    if (register) {
      if (value.length < 8) {
        return 'Use at least 8 characters';
      }
      if (!RegExp(r'[A-Za-z]').hasMatch(value) ||
          !RegExp(r'[0-9]').hasMatch(value)) {
        return 'Include at least one letter and one number';
      }
      return null;
    }
    if (value.length < 6) {
      return 'Password must be at least 6 characters';
    }
    return null;
  }

  static String? validateFullName(String? value) {
    if (value == null || value.isEmpty) {
      return 'Full name is required';
    }
    if (value.length < 3) {
      return 'Full name must be at least 3 characters';
    }
    return null;
  }
}