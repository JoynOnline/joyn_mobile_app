import 'label_content.dart';

/// The kinds of barcode the app prints, and what each one accepts.
enum BarcodeFormat {
  code128(
    label: 'Code 128',
    use: 'Serial numbers, stock and shipping',
    input: 'Serial number',
    accepts: 'English letters, numbers and symbols',
  ),
  ean13(
    label: 'EAN-13',
    use: 'Shop products worldwide',
    input: 'Product number',
    accepts: '13 digits, or 12 to have the last one added',
  ),
  upcA(
    label: 'UPC-A',
    use: 'Shop products in the USA and Canada',
    input: 'Product number',
    accepts: '12 digits, or 11 to have the last one added',
  ),
  ean8(
    label: 'EAN-8',
    use: 'Small shop products',
    input: 'Product number',
    accepts: '8 digits, or 7 to have the last one added',
  ),
  code39(
    label: 'Code 39',
    use: 'Factories, asset tags and ID cards',
    input: 'Code',
    accepts: r'Capital letters, numbers, spaces and - . $ / + %',
  ),
  itf14(
    label: 'ITF-14',
    use: 'Cartons and packaging',
    input: 'Carton number',
    accepts: '14 digits',
  ),
  codabar(
    label: 'Codabar',
    use: 'Libraries and blood banks',
    input: 'Code',
    accepts: r'Numbers and - $ : / . +',
  ),
  gs1DataBar(
    label: 'GS1 DataBar',
    use: 'Fresh food and very small products',
    input: 'Product number',
    accepts: '14 digits',
  );

  const BarcodeFormat({
    required this.label,
    required this.use,
    required this.input,
    required this.accepts,
  });

  final String label;
  final String use;

  /// The name of the input field.
  final String input;
  final String accepts;

  bool get digitsOnly => switch (this) {
    ean13 || upcA || ean8 || itf14 || gs1DataBar => true,
    code128 || code39 || codabar => false,
  };

  /// Checks [input] and completes it with a check digit where that is safe.
  LabelContent read(String input) {
    final text = input.trim();
    if (text.isEmpty) {
      throw LabelException('Enter a ${this.input.toLowerCase()}.');
    }
    switch (this) {
      case code128:
        if (!RegExp(r'^[\x20-\x7E]+$').hasMatch(text)) {
          throw const LabelException(
            'Use only English letters, numbers and symbols.',
          );
        }
        return _content(text);
      case code39:
        if (RegExp('[a-z]').hasMatch(text)) {
          throw const LabelException(
            'Code 39 has no small letters. Use capitals, or choose Code 128.',
          );
        }
        if (!RegExp(r'^[0-9A-Z \-.$/+%]+$').hasMatch(text)) {
          throw const LabelException(
            r'Use only capital letters, numbers, spaces and - . $ / + %',
          );
        }
        return _content(text);
      case codabar:
        if (!RegExp(r'^[0-9\-$:/.+]+$').hasMatch(text)) {
          throw const LabelException(r'Use only numbers and - $ : / . +');
        }
        return _content(text);
      case ean13:
        return _content(_productNumber(text, 13));
      case upcA:
        return _content(_productNumber(text, 12));
      case ean8:
        return _content(_productNumber(text, 8));
      case itf14:
        return _content(_productNumber(text, 14));
      case gs1DataBar:
        final number = _productNumber(text, 14);
        // (01) is the standard mark for "a product number follows".
        return LabelContent.barcode(this, data: number, caption: '(01)$number');
    }
  }

  LabelContent _content(String text) =>
      LabelContent.barcode(this, data: text, caption: text);

  String _productNumber(String text, int length) {
    final digits = text.replaceAll(RegExp(r'[\s-]'), '');
    if (!RegExp(r'^\d+$').hasMatch(digits)) {
      throw LabelException('$label holds only numbers.');
    }
    if (digits.length == length - 1) {
      final check = checkDigit(digits);
      // 13 digits are often a complete EAN-13 number, so adding a digit at the
      // end could silently make a different product's number.
      if (length == 14) {
        throw LabelException(
          '$label needs 14 digits. If only the last one is missing, it is '
          '$check. For an EAN-13 number, put 0 in front.',
        );
      }
      return '$digits$check';
    }
    if (digits.length != length) {
      throw LabelException(
        '$label needs $length digits. You have ${digits.length}.',
      );
    }
    final check = checkDigit(digits.substring(0, length - 1));
    if (digits[length - 1] != '$check') {
      throw LabelException(
        'Check the number: the last digit should be $check, '
        'not ${digits[length - 1]}.',
      );
    }
    return digits;
  }
}

/// The last digit of a product number, worked out from the others. It lets a
/// scanner notice a mistyped or misread number.
int checkDigit(String digits) {
  var sum = 0;
  for (var i = 0; i < digits.length; i++) {
    final digit = digits.codeUnitAt(digits.length - 1 - i) - 0x30;
    sum += i.isEven ? digit * 3 : digit;
  }
  return (10 - sum % 10) % 10;
}
