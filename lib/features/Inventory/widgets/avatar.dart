import 'dart:io';

import 'package:flutter/material.dart';

class PartyAvatarOption {
  const PartyAvatarOption({required this.assetPath, required this.gradient});

  final String assetPath;
  final List<Color> gradient;
}

const List<PartyAvatarOption> kPartyAvatarOptions = [
  PartyAvatarOption(
    assetPath: 'assets/avatars/boy.png',
    gradient: [Color(0xFFFFB88C), Color(0xFFFF7E5F)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/man.png',
    gradient: [Color(0xFFA1C4FD), Color(0xFF6E9BD9)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/man (1).png',
    gradient: [Color(0xFFCFD9DF), Color(0xFF8B9FA8)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/man (2).png',
    gradient: [Color(0xFFB3E5FC), Color(0xFF4FA3D1)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/woman.png',
    gradient: [Color(0xFFF8C6D8), Color(0xFFE187A6)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/woman (1).png',
    gradient: [Color(0xFFFFD6E8), Color(0xFFF599C2)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/woman (2).png',
    gradient: [Color(0xFFD9C2FF), Color(0xFF8E6FCE)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/woman (3).png',
    gradient: [Color(0xFFFFE29F), Color(0xFFFFA751)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/hacker.png',
    gradient: [Color(0xFFB2DFDB), Color(0xFF4DB6AC)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/dinosaur.png',
    gradient: [Color(0xFFFFCB8E), Color(0xFFF57C3C)],
  ),
  // Persisted IDs 10–43 match the web picker. Never reorder existing IDs.
  PartyAvatarOption(
    assetPath: 'assets/avatars/b1.png',
    gradient: [Color(0xFFd1e2ff), Color(0xFFd1e2ff)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/b2.png',
    gradient: [Color(0xFFffe2c7), Color(0xFFffe2c7)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/b3.png',
    gradient: [Color(0xFFbfe9eb), Color(0xFFbfe9eb)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/b4.png',
    gradient: [Color(0xFFebdcff), Color(0xFFebdcff)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/b5.png',
    gradient: [Color(0xFFffedb8), Color(0xFFffedb8)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/b6.png',
    gradient: [Color(0xFFffd6da), Color(0xFFffd6da)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/b7.png',
    gradient: [Color(0xFFd4efd5), Color(0xFFd4efd5)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/j01.png',
    gradient: [Color(0xFFcaf2e4), Color(0xFFcaf2e4)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/j02.png',
    gradient: [Color(0xFFffdaca), Color(0xFFffdaca)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/j03.png',
    gradient: [Color(0xFFe1d7ff), Color(0xFFe1d7ff)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/j05.png',
    gradient: [Color(0xFFd8edbc), Color(0xFFd8edbc)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/j06.png',
    gradient: [Color(0xFFfbd7ed), Color(0xFFfbd7ed)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/j08.png',
    gradient: [Color(0xFFcce5fa), Color(0xFFcce5fa)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/j09.png',
    gradient: [Color(0xFFffe9ae), Color(0xFFffe9ae)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/j10.png',
    gradient: [Color(0xFFc9eef5), Color(0xFFc9eef5)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/j11.png',
    gradient: [Color(0xFFf5d9cb), Color(0xFFf5d9cb)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/p01.png',
    gradient: [Color(0xFFc3e9e4), Color(0xFFc3e9e4)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/p02.png',
    gradient: [Color(0xFFffe0bf), Color(0xFFffe0bf)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/p03.png',
    gradient: [Color(0xFFdcd8ff), Color(0xFFdcd8ff)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/p04.png',
    gradient: [Color(0xFFfcd3df), Color(0xFFfcd3df)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/p05.png',
    gradient: [Color(0xFFd0ebd0), Color(0xFFd0ebd0)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/p06.png',
    gradient: [Color(0xFFd3e4ff), Color(0xFFd3e4ff)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/p07.png',
    gradient: [Color(0xFFd5e8f2), Color(0xFFd5e8f2)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/p08.png',
    gradient: [Color(0xFFffd9d1), Color(0xFFffd9d1)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/p09.png',
    gradient: [Color(0xFFbde8f4), Color(0xFFbde8f4)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/p10.png',
    gradient: [Color(0xFFf8e3c7), Color(0xFFf8e3c7)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/p11.png',
    gradient: [Color(0xFFe6edbf), Color(0xFFe6edbf)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/p12.png',
    gradient: [Color(0xFFeed5f3), Color(0xFFeed5f3)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/boba.png',
    gradient: [Color(0xFFfce1bd), Color(0xFFfce1bd)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/bolt.png',
    gradient: [Color(0xFFc7efeb), Color(0xFFc7efeb)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/mochi.png',
    gradient: [Color(0xFFe7dcff), Color(0xFFe7dcff)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/orbit.png',
    gradient: [Color(0xFFffdec9), Color(0xFFffdec9)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/pip.png',
    gradient: [Color(0xFFf9d3e4), Color(0xFFf9d3e4)],
  ),
  PartyAvatarOption(
    assetPath: 'assets/avatars/scout.png',
    gradient: [Color(0xFFccedda), Color(0xFFccedda)],
  ),
];

const firstProfileAvatar = 10;
const _humanCount = 28;

int profileIndex(String name, [int? selected]) {
  if (selected != null &&
      selected >= 0 &&
      selected < kPartyAvatarOptions.length) {
    return selected;
  }
  // Same name-only fallback as the website. Mascots require explicit selection.
  var hash = 0;
  for (final rune in name.trim().toLowerCase().runes) {
    hash = (hash * 31 + rune) & 0xffffffff;
  }
  return firstProfileAvatar + hash % _humanCount;
}

class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar(
    this.name, {
    super.key,
    required this.size,
    this.index,
    this.photo,
  });
  final String name;
  final double size;
  final int? index;
  final String? photo;

  @override
  Widget build(BuildContext context) {
    final path = photo ?? '';
    final preset = path.startsWith('avatar://')
        ? int.tryParse(path.substring(9))
        : index;
    Widget fallback() {
      final option = kPartyAvatarOptions[profileIndex(name, preset)];
      return ColoredBox(
        color: option.gradient.first,
        child: Image.asset(
          option.assetPath,
          fit: BoxFit.cover,
          excludeFromSemantics: true,
        ),
      );
    }

    return ClipOval(
      child: SizedBox.square(
        dimension: size,
        child: path.startsWith('/')
            ? Image.file(
                File(path),
                fit: BoxFit.cover,
                errorBuilder: (_, e, stack) => fallback(),
              )
            : fallback(),
      ),
    );
  }
}
