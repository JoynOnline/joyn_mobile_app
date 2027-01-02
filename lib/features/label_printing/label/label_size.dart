/// The printer's resolution: 203 dpi, which is 8 dots per millimetre.
const dotsPerMm = 8;

/// A label's width and height in millimetres.
class LabelSize {
  const LabelSize(this.widthMm, this.heightMm);

  final int widthMm;
  final int heightMm;

  int get widthDots => widthMm * dotsPerMm;
  int get heightDots => heightMm * dotsPerMm;

  String get name => '$widthMm × $heightMm mm';

  @override
  bool operator ==(Object other) =>
      other is LabelSize &&
      other.widthMm == widthMm &&
      other.heightMm == heightMm;

  @override
  int get hashCode => Object.hash(widthMm, heightMm);

  @override
  String toString() => name;
}

/// Sizes offered in the app. Add a line here to offer another one.
const labelSizes = [LabelSize(50, 30)];
