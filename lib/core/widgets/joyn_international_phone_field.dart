import 'package:flutter/material.dart';
import 'package:intl_phone_field/intl_phone_field.dart';
import 'package:intl_phone_field/phone_number.dart';

import '../theme/joyn_colors.dart';
import '../theme/joyn_typography.dart';

/// Reusable international phone input for business/customer data.
/// Login intentionally continues to use [JoynPhoneTextField].
class JoynInternationalPhoneField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final String hintText;
  final bool required;
  final String initialCountryCode;
  final ValueChanged<String>? onChanged;
  final String? errorText;

  const JoynInternationalPhoneField({
    super.key,
    required this.controller,
    required this.label,
    this.hintText = 'Enter phone number',
    this.required = false,
    this.initialCountryCode = 'IN',
    this.onChanged,
    this.errorText,
  });

  @override
  State<JoynInternationalPhoneField> createState() => _JoynInternationalPhoneFieldState();
}

class _JoynInternationalPhoneFieldState extends State<JoynInternationalPhoneField> {
  late final TextEditingController _localController;
  late final String _initialCountryCode;

  @override
  void initState() {
    super.initState();
    _initialCountryCode = _countryCodeFromStoredValue();
    final stored = widget.controller.text.trim();
    final parsed = stored.startsWith('+') ? _tryParse(stored) : null;
    final digits = (parsed?.number.isNotEmpty == true
            ? parsed!.number
            : stored.replaceAll(RegExp(r'\D'), ''));
    _localController = TextEditingController(
      text: digits,
    );
    if (stored.isNotEmpty && !stored.startsWith('+') && digits.isNotEmpty) {
      widget.controller.text = '+91$digits';
    }
  }

  // Saved numbers may contain spaces or dashes, which the parser rejects
  // (InvalidCharactersException). Strip them before parsing, and never throw.
  PhoneNumber? _tryParse(String stored) {
    final cleaned = '+${stored.substring(1).replaceAll(RegExp(r'\D'), '')}';
    try {
      return PhoneNumber.fromCompleteNumber(completeNumber: cleaned);
    } catch (_) {
      return null;
    }
  }

  String _countryCodeFromStoredValue() {
    final stored = widget.controller.text.trim();
    if (!stored.startsWith('+')) return widget.initialCountryCode;
    final country = _tryParse(stored)?.countryISOCode ?? '';
    return country.isNotEmpty ? country : widget.initialCountryCode;
  }

  @override
  void dispose() {
    _localController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            widget.required ? '${widget.label} *' : widget.label,
            style: JoynTypography.caption.copyWith(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: JoynColors.secondaryText,
            ),
          ),
        ),
        IntlPhoneField(
          controller: _localController,
          initialCountryCode: _initialCountryCode,
          keyboardType: TextInputType.phone,
          // The package's own length check renders a second inline message
          // ("Invalid Mobile Number"). Disable it so only errorText is shown;
          // MobileNumberUtility handles validity.
          disableLengthCheck: true,
          autovalidateMode: AutovalidateMode.disabled,
          onChanged: (phone) {
            widget.controller.value = TextEditingValue(
              text: phone.completeNumber,
              selection: TextSelection.collapsed(offset: phone.completeNumber.length),
            );
            widget.onChanged?.call(phone.completeNumber);
          },
          decoration: InputDecoration(
            hintText: widget.hintText,
            filled: true,
            fillColor: JoynColors.chipBackground,
            hintStyle: JoynTypography.bodyMedium.copyWith(
              fontSize: 14,
              color: JoynColors.secondaryText.withValues(alpha: 0.6),
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: JoynColors.border.withValues(alpha: 0.8)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: JoynColors.border.withValues(alpha: 0.8)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: JoynColors.primary, width: 1.4),
            ),
          ),
        ),
        if (widget.errorText != null) ...[
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Text(
              widget.errorText!,
              style: JoynTypography.bodyMedium.copyWith(
                color: JoynColors.error,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
