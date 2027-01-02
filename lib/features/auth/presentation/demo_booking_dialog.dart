import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:joyn/core/services/api_service.dart';

class DemoBookingDialog extends StatefulWidget {
  const DemoBookingDialog({super.key});

  @override
  State<DemoBookingDialog> createState() => _DemoBookingDialogState();
}

class _DemoBookingDialogState extends State<DemoBookingDialog> {
  static const _ink = Color(0xff191c24);
  static const _blue = Color(0xff1764d9);
  static const _muted = Color(0xff59667b);
  static const _gap = SizedBox(height: 12);
  final _form = GlobalKey<FormState>();
  final _formCard = GlobalKey();
  final _values = <String, String>{};
  bool _busy = false;
  bool _sent = false;
  bool _failed = false;

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    _form.currentState!.save();
    setState(() {
      _busy = true;
      _failed = false;
    });
    final ok = await ApiService.bookDemo(_values);
    if (!mounted) return;
    setState(() {
      _sent = ok;
      _failed = !ok;
      _busy = false;
    });
  }

  Widget _title(String text, String accent, double size, [String end = '']) =>
      Text.rich(
        TextSpan(
          text: text,
          children: [
            TextSpan(
              text: accent,
              style: const TextStyle(color: _blue),
            ),
            TextSpan(text: end),
          ],
        ),
        style: TextStyle(
          fontSize: size,
          height: 1.08,
          letterSpacing: -0.5,
          fontWeight: FontWeight.w800,
          color: _ink,
        ),
      );

  Widget _card(Widget child, {Key? key}) => Container(
    key: key,
    padding: const EdgeInsets.all(13),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      boxShadow: const [
        BoxShadow(
          color: Color(0x0b243550),
          blurRadius: 12,
          offset: Offset(0, 4),
        ),
      ],
    ),
    child: child,
  );

  Widget _pair(Widget left, Widget right) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth < 265 ||
          MediaQuery.textScalerOf(context).scale(13) > 16) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [left, _gap, right],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: left),
          const SizedBox(width: 9),
          Expanded(child: right),
        ],
      );
    },
  );

  Widget _field(
    String key,
    String label,
    String hint, [
    List<String>? options,
  ]) {
    final mobile = key == 'mobile';
    final style = Theme.of(
      context,
    ).textTheme.bodyMedium!.copyWith(fontSize: 13, color: _ink);
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(9),
      borderSide: const BorderSide(color: Color(0xffdae2ec)),
    );
    final decoration = InputDecoration(
      hintText: options == null ? hint : null,
      hintStyle: style.copyWith(color: _muted),
      filled: true,
      fillColor: const Color(0xfff5f7fb),
      isDense: true,
      errorMaxLines: 2,
      contentPadding: const EdgeInsets.symmetric(horizontal: 9, vertical: 14),
      prefixIcon: mobile
          ? Center(widthFactor: 1, child: Text('+91', style: style))
          : null,
      prefixIconConstraints: const BoxConstraints(minWidth: 36),
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: const BorderSide(color: _blue),
      ),
    );
    String? validate(String? value) {
      if (value == null || value.trim().isEmpty) return 'Required';
      if (mobile && !RegExp(r'^[6-9][0-9]{9}$').hasMatch(value))
        return 'Invalid mobile number';
      return null;
    }

    void save(String? value) => _values[key] = value!.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            text: label,
            children: [
              const TextSpan(
                text: ' *',
                style: TextStyle(color: _blue),
              ),
              if (key == 'annual_turnover')
                const TextSpan(
                  text: ' (Annual turnover)',
                  style: TextStyle(fontSize: 10, color: _muted),
                ),
            ],
          ),
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: _ink,
          ),
        ),
        const SizedBox(height: 6),
        if (options != null)
          DropdownButtonFormField<String>(
            isExpanded: true,
            hint: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(hint, style: style.copyWith(color: _muted)),
            ),
            decoration: decoration,
            style: style,
            icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 17),
            items: [
              for (final value in options)
                DropdownMenuItem(value: value, child: Text(value)),
            ],
            onChanged: (_) {},
            validator: validate,
            onSaved: save,
          )
        else
          TextFormField(
            decoration: decoration,
            style: style,
            keyboardType: mobile ? TextInputType.phone : TextInputType.text,
            textInputAction: mobile
                ? TextInputAction.next
                : TextInputAction.done,
            inputFormatters: mobile
                ? [
                    FilteringTextInputFormatter.digitsOnly,
                    TextInputFormatter.withFunction((old, next) {
                      if (next.text.length <= 10) return next;
                      final digits = next.text.replaceFirst(
                        RegExp(r'^(0091|91|0)'),
                        '',
                      );
                      return TextEditingValue(
                        text: digits,
                        selection: TextSelection.collapsed(
                          offset: digits.length,
                        ),
                      );
                    }),
                    LengthLimitingTextInputFormatter(10),
                  ]
                : [LengthLimitingTextInputFormatter(80)],
            validator: validate,
            onSaved: save,
          ),
      ],
    );
  }

  Widget _booking() => Form(
    key: _form,
    child: AbsorbPointer(
      absorbing: _busy,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _title('Book Your ', 'FREE Demo', 21),
          const SizedBox(height: 4),
          const Text('Shop par ya online — aapki choice.'),
          _gap,
          _pair(
            _field('mobile', 'Mobile / WhatsApp', '10 digits'),
            _field('city', 'City', 'Enter city'),
          ),
          _gap,
          _field(
            'annual_turnover',
            'Size of Your Business',
            'Select annual turnover',
            const [
              'Below ₹10 lakh',
              '₹10 lakh – ₹50 lakh',
              '₹50 lakh – ₹1 crore',
              '₹1 crore – ₹5 crore',
              'Above ₹5 crore',
            ],
          ),
          _gap,
          _pair(
            _field('employees', 'No. of Employees', 'Select team size', const [
              '1 – 5',
              '6 – 10',
              '11 – 25',
              '26 – 50',
              'More than 50',
            ]),
            _field(
              'daily_transactions',
              'Daily Transactions',
              'Select volume',
              const [
                'Below 25',
                '25 – 50',
                '51 – 100',
                '101 – 500',
                'More than 500',
              ],
            ),
          ),
          _gap,
          if (_failed)
            const Text(
              'Sorry, your request was not sent. Please try again.',
              style: TextStyle(color: Colors.red),
            ),
          FilledButton(
            onPressed: _submit,
            style: FilledButton.styleFrom(
              backgroundColor: _ink,
              minimumSize: const Size.fromHeight(46),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(9),
              ),
            ),
            child: Text(
              _busy ? 'Sending…' : 'Book My FREE Demo',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(height: 7),
          const Text(
            'Demo ke liye JOYN team aapse contact karegi.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Dialog(
    insetPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 16),
    backgroundColor: Colors.white,
    surfaceTintColor: Colors.transparent,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 430),
      child: DefaultTextStyle(
        style: Theme.of(
          context,
        ).textTheme.bodyMedium!.copyWith(fontSize: 13, color: _muted),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.only(
                left: 14,
                right: 3,
                top: 4,
                bottom: 4,
              ),
              child: Row(
                children: [
                  Image.asset(
                    'assets/demo_logo.png',
                    width: 66,
                    semanticLabel: 'JOYN',
                  ),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: _sent
                          ? null
                          : FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: _ink,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              onPressed: () => Scrollable.ensureVisible(
                                _formCard.currentContext!,
                                duration: const Duration(milliseconds: 250),
                              ),
                              child: const Text(
                                'Book FREE Demo',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close, color: _ink),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ColoredBox(
                color: const Color(0xffedf1f7),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(11),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _title('Digitize Your\nBusiness ', 'Now.', 30),
                      const SizedBox(height: 5),
                      const Text(
                        'Billing, stock aur barcode — sab ek app mein.',
                        style: TextStyle(fontSize: 12),
                      ),
                      _gap,
                      _card(
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _title('', 'FREE', 16, ' Barcode Printer'),
                                  const SizedBox(height: 6),
                                  const Text(
                                    'Print. Scan. Sell.',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      color: _ink,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  const Text(
                                    'Selected businesses only.',
                                    style: TextStyle(fontSize: 11),
                                  ),
                                ],
                              ),
                            ),
                            Image.asset('assets/demo_printer.png', width: 78),
                          ],
                        ),
                      ),
                      _gap,
                      _card(
                        _sent
                            ? const Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Thank you!',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: _ink,
                                      fontSize: 20,
                                    ),
                                  ),
                                  SizedBox(height: 8),
                                  Text(
                                    'Your request has been sent. JOYN team aapse jaldi contact karegi.',
                                  ),
                                ],
                              )
                            : _booking(),
                        key: _formCard,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
