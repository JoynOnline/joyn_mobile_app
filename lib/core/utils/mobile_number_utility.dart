import 'package:intl_phone_field/phone_number.dart';

class MobileNumberUtility {
  const MobileNumberUtility._();

  static bool isValid(String value) {
    final number = value.trim();
    if (number.isEmpty) return false;
    try {
      return PhoneNumber.fromCompleteNumber(completeNumber: number).isValidNumber();
    } catch (_) {
      return false;
    }
  }

  static const String requiredMessage = 'Mobile number is required';
  static const String invalidMessage = 'Invalid phone number';

  static String? validate(String value, {bool required = false}) {
    if (value.trim().isEmpty) {
      return required ? requiredMessage : null;
    }
    return isValid(value) ? null : invalidMessage;
  }
}
