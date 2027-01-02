import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/joyn_colors.dart';
import '../../../core/theme/joyn_typography.dart';
import 'avatar.dart';

enum ProfileSource { camera, gallery, avatar, remove }

Future<ProfileSource?> chooseProfileSource(
  BuildContext context, {
  bool allowRemove = false,
}) {
  return showModalBottomSheet<ProfileSource>(
    isScrollControlled: true,
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: ListView(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          children: [
            Container(
              width: 40,
              height: 4.5,
              margin: const EdgeInsets.only(top: 14, bottom: 14),
              decoration: BoxDecoration(
                color: JoynColors.border,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Align(
                alignment: Alignment.center,
                child: Text(
                  'Add Photo',
                  style: JoynTypography.titleMedium.copyWith(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
            _buildPhotoSourceTile(
              Icons.photo_camera_rounded,
              'Camera',
              () => Navigator.pop(context, ProfileSource.camera),
            ),
            _buildPhotoSourceTile(
              Icons.photo_library_rounded,
              'Gallery',
              () => Navigator.pop(context, ProfileSource.gallery),
            ),
            _buildPhotoSourceTile(
              Icons.face_retouching_natural_rounded,
              'Avatar',
              () => Navigator.pop(context, ProfileSource.avatar),
            ),
            if (allowRemove)
              _buildPhotoSourceTile(
                Icons.delete_outline,
                'Remove Photo',
                () => Navigator.pop(context, ProfileSource.remove),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    ),
  );
}

Widget _buildPhotoSourceTile(IconData icon, String label, VoidCallback onTap) {
  return InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: JoynColors.primary.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(icon, size: 19, color: JoynColors.primary),
          ),
          const SizedBox(width: 14),
          Text(
            label,
            style: JoynTypography.bodyLarge.copyWith(
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
          const Spacer(),
          Icon(
            Icons.chevron_right_rounded,
            size: 18,
            color: JoynColors.secondaryText.withValues(alpha: 0.5),
          ),
        ],
      ),
    ),
  );
}

Future<int?> chooseProfileAvatar(BuildContext context, int? current) {
  return showModalBottomSheet<int>(
    isScrollControlled: true,
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.5,
      minChildSize: 0.3,
      maxChildSize: 0.9,
      builder: (context, controller) => SafeArea(
        top: false,
        child: ListView(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4.5,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: JoynColors.border,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            Text(
              'Choose an Avatar',
              textAlign: TextAlign.center,
              style: JoynTypography.titleMedium.copyWith(
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 18),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 14,
              runSpacing: 14,
              children: List.generate(kPartyAvatarOptions.length, (offset) {
                final index =
                    (offset + firstProfileAvatar) % kPartyAvatarOptions.length;
                final option = kPartyAvatarOptions[index];
                final selected = current == index;
                return GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    Navigator.pop(context, index);
                  },
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        width: 62,
                        height: 62,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            colors: option.gradient,
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          border: selected
                              ? Border.all(
                                  color: JoynColors.primary,
                                  width: 2.5,
                                )
                              : Border.all(
                                  color: Colors.transparent,
                                  width: 2.5,
                                ),
                          boxShadow: [
                            BoxShadow(
                              color: option.gradient.last.withValues(
                                alpha: 0.32,
                              ),
                              blurRadius: 12,
                              offset: const Offset(0, 5),
                            ),
                          ],
                        ),
                        alignment: Alignment.center,
                        child: ClipOval(
                          child: Image.asset(
                            option.assetPath,
                            width: 56,
                            height: 56,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                      if (selected)
                        Positioned(
                          bottom: -4,
                          right: -4,
                          child: Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              color: JoynColors.primary,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white,
                                width: 1.5,
                              ),
                            ),
                            child: const Icon(
                              Icons.check_rounded,
                              color: Colors.white,
                              size: 12,
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              }),
            ),
          ],
        ),
      ),
    ),
  );
}
