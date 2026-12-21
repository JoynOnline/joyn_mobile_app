import 'package:flutter/material.dart';

class PartyAvatarOption {
  const PartyAvatarOption({
    required this.assetPath,
    required this.gradient,
  });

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
];