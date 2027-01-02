import 'dart:convert';

import 'label_content.dart';

/// The text boxes used to fill in QR codes. Kinds that need the same thing,
/// such as a phone number, share a box, so it is typed only once.
enum QrField {
  text('Text or serial number'),
  website('Website address', example: 'google.com'),
  phone('Phone number', example: '+91 98765 43210'),
  email('Email address', example: 'hello@example.com'),
  subject('Subject', optional: true),
  message('Message', optional: true),
  network('Network name'),
  password('Password'),
  contactName('Name'),
  company('Company', optional: true),
  contactPhone('Phone number', example: '+91 98765 43210', optional: true),
  contactEmail('Email address', example: 'hello@example.com', optional: true),
  address('Address', optional: true),
  location('Latitude, longitude', example: '12.9716, 77.5946'),
  upiId('UPI ID', example: 'name@bank'),
  payee('Name of the person or business'),
  amount('Amount in ₹', optional: true),
  note('Note', optional: true),
  profile('Username or profile link'),
  title('Event name'),
  place('Place', optional: true),
  appLink('App link');

  const QrField(this.label, {this.example, this.optional = false});

  final String label;
  final String? example;
  final bool optional;
}

/// What a QR code can do when it is scanned.
enum QrKind {
  text('Text or serial number', 'Shows the text', [QrField.text]),
  website('Website', 'Opens a web page', [QrField.website]),
  phone('Phone number', 'Starts a call', [QrField.phone]),
  email('Email', 'Starts an email', [
    QrField.email,
    QrField.subject,
    QrField.message,
  ]),
  sms('SMS', 'Starts a text message', [QrField.phone, QrField.message]),
  whatsApp('WhatsApp', 'Opens a WhatsApp chat', [
    QrField.phone,
    QrField.message,
  ]),
  wifi('Wi-Fi', 'Joins a Wi-Fi network', [QrField.network, QrField.password]),
  contact('Contact', 'Saves a contact', [
    QrField.contactName,
    QrField.contactPhone,
    QrField.contactEmail,
    QrField.company,
    QrField.address,
  ]),
  location('Location', 'Opens a place in Google Maps', [QrField.location]),
  upi('UPI payment', 'Opens a UPI app to pay', [
    QrField.upiId,
    QrField.payee,
    QrField.amount,
    QrField.note,
  ]),
  social('Social media', 'Opens a profile', [QrField.profile]),
  event('Calendar event', 'Adds an event to the calendar', [
    QrField.title,
    QrField.place,
  ]),
  app('App download', 'Opens Google Play or the App Store', [QrField.appLink]);

  const QrKind(this.label, this.use, this.fields);

  final String label;
  final String use;
  final List<QrField> fields;
}

enum SocialNetwork {
  instagram('Instagram', 'instagram.com', '', r'[A-Za-z0-9._]{1,30}'),
  facebook('Facebook', 'facebook.com', '', r'[A-Za-z0-9.]{5,50}'),
  linkedIn('LinkedIn', 'linkedin.com', 'in/', r'[A-Za-z0-9\-]{3,100}');

  const SocialNetwork(this.label, this._host, this._path, this._username);

  final String label;
  final String _host;
  final String _path;
  final String _username;
}

/// Some boxes are empty or filled in wrongly.
class QrInputException extends LabelException {
  QrInputException(this.problems) : super(problems.values.first);

  final Map<QrField, String> problems;
}

/// Everything filled in for a QR code. Kept while switching between kinds.
class QrForm {
  final Map<QrField, String> values = {};
  bool wifiHasPassword = true;
  SocialNetwork network = SocialNetwork.instagram;
  DateTime? start;
  DateTime? end;

  /// The boxes [kind] needs right now.
  List<QrField> fieldsOf(QrKind kind) => [
    for (final field in kind.fields)
      if (field != QrField.password || wifiHasPassword) field,
  ];

  /// Checks the input and writes it the way phones expect it.
  LabelContent read(QrKind kind) {
    final problems = <QrField, String>{};
    String check(QrField field, [String Function(String value)? rule]) {
      final value = (values[field] ?? '').trim();
      if (value.isEmpty) {
        if (!field.optional) problems[field] = 'Fill in: ${field.label}';
        return '';
      }
      if (rule == null) return value;
      try {
        return rule(value);
      } on LabelException catch (e) {
        problems[field] = e.message;
        return '';
      }
    }

    LabelContent qr(String data, String caption) {
      if (problems.isNotEmpty) throw QrInputException(problems);
      return LabelContent.qrCode(
        data: data,
        caption: caption.replaceAll(RegExp(r'\s+'), ' '),
      );
    }

    switch (kind) {
      case QrKind.text:
        final text = check(QrField.text, _plainText);
        return qr(text, text);

      case QrKind.website:
        final url = check(QrField.website, _website);
        return qr(url, _withoutScheme(url));

      case QrKind.phone:
        final phone = check(QrField.phone, _phone);
        return qr('tel:$phone', phone);

      case QrKind.email:
        final email = check(QrField.email, _email);
        final query = _query({
          'subject': check(QrField.subject),
          'body': check(QrField.message),
        });
        return qr('mailto:$email$query', email);

      case QrKind.sms:
        final phone = check(QrField.phone, _phone);
        final message = check(QrField.message);
        return qr('SMSTO:$phone:$message', 'SMS: $phone');

      case QrKind.whatsApp:
        final phone = check(QrField.phone, _internationalPhone);
        final query = _query({'text': check(QrField.message)});
        return qr(
          'https://wa.me/${phone.replaceFirst('+', '')}$query',
          'WhatsApp: $phone',
        );

      case QrKind.wifi:
        final network = check(QrField.network, _networkName);
        var security = 'T:nopass;S:${_escape(network, _wifiMarks)}';
        if (wifiHasPassword) {
          // Not trimmed: a password may really start or end with a space.
          check(QrField.password, (_) => _password(values[QrField.password]!));
          final password = values[QrField.password] ?? '';
          security =
              'T:WPA;S:${_escape(network, _wifiMarks)}'
              ';P:${_escape(password, _wifiMarks)}';
        }
        return qr('WIFI:$security;;', 'Wi-Fi: $network');

      case QrKind.contact:
        final name = check(QrField.contactName);
        final phone = check(QrField.contactPhone, _phone);
        final email = check(QrField.contactEmail, _email);
        final company = check(QrField.company);
        final address = check(QrField.address);
        if (problems.isEmpty && phone.isEmpty && email.isEmpty) {
          problems[QrField.contactPhone] =
              'Enter a phone number or an email address.';
        }
        String safe(String value) => _escape(value, _cardMarks);
        return qr(
          [
            'BEGIN:VCARD',
            'VERSION:3.0',
            'N:;${safe(name)};;;',
            'FN:${safe(name)}',
            if (company.isNotEmpty) 'ORG:${safe(company)}',
            if (phone.isNotEmpty) 'TEL:$phone',
            if (email.isNotEmpty) 'EMAIL:$email',
            if (address.isNotEmpty) 'ADR:;;${safe(address)};;;;',
            'END:VCARD',
          ].join('\r\n'),
          name,
        );

      case QrKind.location:
        final place = check(QrField.location, _location);
        return qr(
          'https://www.google.com/maps/search/?api=1&query=$place',
          place.replaceFirst(',', ', '),
        );

      case QrKind.upi:
        final id = check(QrField.upiId, _upiId);
        final payee = check(QrField.payee);
        final amount = check(QrField.amount, _amount);
        final note = check(QrField.note);
        return qr(
          'upi://pay?pa=$id&pn=${Uri.encodeComponent(payee)}'
          '${amount.isEmpty ? '' : '&am=$amount'}&cu=INR'
          '${note.isEmpty ? '' : '&tn=${Uri.encodeComponent(note)}'}',
          amount.isEmpty ? 'UPI: $payee' : 'UPI: $payee, ₹$amount',
        );

      case QrKind.social:
        final url = check(QrField.profile, (v) => _profile(v, network));
        return qr(url, _withoutScheme(url));

      case QrKind.event:
        final title = check(QrField.title);
        final place = check(QrField.place);
        if (problems.isNotEmpty) throw QrInputException(problems);
        final start = this.start;
        final end = this.end;
        if (start == null) {
          throw const LabelException('Choose when the event starts');
        }
        if (end == null) {
          throw const LabelException('Choose when the event ends');
        }
        if (!end.isAfter(start)) {
          throw const LabelException('The event must end after it starts');
        }
        return qr(
          [
            'BEGIN:VCALENDAR',
            'VERSION:2.0',
            'BEGIN:VEVENT',
            'SUMMARY:${_escape(title, _cardMarks)}',
            // No time zone: the event is at this time wherever it is scanned.
            'DTSTART:${_calendarTime(start)}',
            'DTEND:${_calendarTime(end)}',
            if (place.isNotEmpty) 'LOCATION:${_escape(place, _cardMarks)}',
            'END:VEVENT',
            'END:VCALENDAR',
          ].join('\r\n'),
          '$title, ${describeTime(start)}',
        );

      case QrKind.app:
        final url = check(QrField.appLink, _appLink);
        return qr(
          url,
          url.contains('play.google.com')
              ? 'Get it on Google Play'
              : 'Get it on the App Store',
        );
    }
  }
}

/// For example "10 Jan 2027, 9:05 AM".
String describeTime(DateTime t) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final hour = (t.hour + 11) % 12 + 1;
  final minute = '${t.minute}'.padLeft(2, '0');
  return '${t.day} ${months[t.month - 1]} ${t.year}, '
      '$hour:$minute ${t.hour < 12 ? 'AM' : 'PM'}';
}

String _calendarTime(DateTime t) {
  String two(int n) => '$n'.padLeft(2, '0');
  return '${t.year}${two(t.month)}${two(t.day)}'
      'T${two(t.hour)}${two(t.minute)}00';
}

String _plainText(String value) {
  if (RegExp(r'[\x00-\x09\x0B-\x1F\x7F]').hasMatch(value)) {
    throw const LabelException('Remove the tabs or hidden characters.');
  }
  return value;
}

String _website(String value) {
  const problem = LabelException('Enter a website address, like google.com');
  if (value.contains(RegExp(r'\s'))) {
    throw const LabelException('A website address has no spaces.');
  }
  final uri = Uri.tryParse(value.contains('://') ? value : 'https://$value');
  if (uri == null || uri.userInfo.isNotEmpty) throw problem;
  if (uri.scheme != 'https' && uri.scheme != 'http') throw problem;
  final name = RegExp(
    r'^([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+([a-z]{2,}|xn--[a-z0-9-]+)$',
  );
  final number = RegExp(r'^((25[0-5]|2[0-4]\d|1?\d?\d)(\.(?!$)|$)){4}$');
  if (!name.hasMatch(uri.host) && !number.hasMatch(uri.host)) throw problem;
  return uri.toString();
}

String _withoutScheme(String url) => url
    .replaceFirst(RegExp(r'^https?://(www\.)?'), '')
    .replaceFirst(RegExp(r'/$'), '');

String _phone(String value) {
  final phone = value.replaceAll(RegExp(r'[\s().-]'), '');
  if (!RegExp(r'^(\+\d{8,15}|\d{3,15})$').hasMatch(phone)) {
    throw const LabelException('Enter a phone number, like +91 98765 43210');
  }
  if (phone.startsWith('+91') && phone.length != 13) {
    throw const LabelException('Indian numbers have 10 digits after +91.');
  }
  return phone;
}

String _internationalPhone(String value) {
  final phone = _phone(value);
  if (!phone.startsWith('+')) {
    throw const LabelException(
      'WhatsApp needs the country code, like +91 98765 43210',
    );
  }
  return phone;
}

String _email(String value) {
  if (!RegExp(
    r"^[A-Za-z0-9_+\-]+(\.[A-Za-z0-9_+\-]+)*"
    r'@([A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?\.)+[A-Za-z]{2,}$',
  ).hasMatch(value)) {
    throw const LabelException('Enter an email, like hello@example.com');
  }
  return value;
}

String _networkName(String value) {
  if (utf8.encode(value).length > 32) {
    throw const LabelException('Wi-Fi names have at most 32 characters.');
  }
  return value;
}

String _password(String value) {
  if (!RegExp(r'^([\x20-\x7E]{8,63}|[0-9A-Fa-f]{64})$').hasMatch(value)) {
    throw const LabelException('Wi-Fi passwords have 8 to 63 characters.');
  }
  return value;
}

String _location(String value) {
  final match = RegExp(
    r'^(-?\d{1,2}(?:\.\d+)?)\s*,\s*(-?\d{1,3}(?:\.\d+)?)$',
  ).firstMatch(value);
  if (match == null) {
    throw const LabelException('Enter two numbers, like 12.9716, 77.5946');
  }
  if (double.parse(match[1]!).abs() > 90) {
    throw const LabelException('Latitude goes from -90 to 90.');
  }
  if (double.parse(match[2]!).abs() > 180) {
    throw const LabelException('Longitude goes from -180 to 180.');
  }
  return '${match[1]},${match[2]}';
}

String _upiId(String value) {
  if (!RegExp(
    r'^[A-Za-z0-9._\-]{2,256}@[A-Za-z][A-Za-z0-9]{1,63}$',
  ).hasMatch(value)) {
    throw const LabelException('Enter a UPI ID, like name@bank');
  }
  return value;
}

String _amount(String value) {
  final plain = value.replaceAll(RegExp(r'[₹,\s]'), '');
  if (!RegExp(r'^\d{1,7}(\.\d{1,2})?$').hasMatch(plain)) {
    throw const LabelException('Enter an amount, like 250 or 99.50');
  }
  final amount = double.parse(plain);
  if (amount == 0) throw const LabelException('The amount cannot be 0.');
  return amount.toStringAsFixed(2);
}

String _profile(String value, SocialNetwork network) {
  final username = value.replaceFirst('@', '');
  if (RegExp('^${network._username}\$').hasMatch(username) &&
      !username.contains(network._host)) {
    return 'https://www.${network._host}/${network._path}$username';
  }
  final problem = LabelException(
    'Enter a ${network.label} username or a ${network._host} link.',
  );
  if (!value.contains('/')) throw problem;
  final uri = Uri.parse(_website(value));
  final onNetwork =
      uri.host == network._host || uri.host.endsWith('.${network._host}');
  if (!onNetwork || uri.path.length < 2) throw problem;
  return uri.toString();
}

String _appLink(String value) {
  final uri = Uri.parse(_website(value));
  final play =
      uri.host == 'play.google.com' &&
      uri.path == '/store/apps/details' &&
      (uri.queryParameters['id'] ?? '').isNotEmpty;
  final apple =
      uri.host == 'apps.apple.com' && RegExp(r'/id\d+$').hasMatch(uri.path);
  if (!play && !apple) {
    throw const LabelException(
      "Paste the app's link from Google Play or the App Store.",
    );
  }
  return uri.toString();
}

/// "?a=1&b=2" without the empty ones, and with spaces as %20, because mail apps
/// show a "+" as it is.
String _query(Map<String, String> values) {
  final parts = [
    for (final MapEntry(:key, :value) in values.entries)
      if (value.isNotEmpty) '$key=${Uri.encodeComponent(value)}',
  ];
  return parts.isEmpty ? '' : '?${parts.join('&')}';
}

final _wifiMarks = RegExp(r'[\\;,:"]');
final _cardMarks = RegExp(r'[\\;,]');

/// Marks the characters that would otherwise end a value early.
String _escape(String value, RegExp marks) => value
    .replaceAllMapped(marks, (m) => '\\${m[0]}')
    .replaceAll(RegExp(r'\r?\n'), r'\n');
