import 'package:joyn/features/Inventory/presentation/add_new_party_screen.dart';
import 'package:joyn/features/business_profile/presentation/widgets/add_team_member_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:joyn/features/Inventory/widgets/avatar.dart';

void main() {
  testWidgets('Saved profiles and legacy presets load from the app bundle', (
    tester,
  ) async {
    expect(kPartyAvatarOptions.length, 44);
    expect(kPartyAvatarOptions.first.assetPath, endsWith('/boy.png'));
    expect(kPartyAvatarOptions[10].assetPath, endsWith('/b1.png'));
    expect(kPartyAvatarOptions[43].assetPath, endsWith('/scout.png'));
    for (final option in kPartyAvatarOptions) {
      expect(
        (await rootBundle.load(option.assetPath)).lengthInBytes,
        greaterThan(0),
      );
    }
    for (final size in [32.0, 44.0, 62.0]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: ProfileAvatar('Test', size: size, photo: 'avatar://43'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(Image)), Size.square(size));
      expect(
        (tester.widget<Image>(find.byType(Image)).image as AssetImage)
            .assetName,
        endsWith('scout.png'),
      );
    }
  });

  test('Fallback is consistent and never selects a mascot', () {
    expect(profileIndex(' Test '), profileIndex('test', 99));
    expect(profileIndex('Test'), inInclusiveRange(10, 37));
    expect(profileIndex('Test', 0), 0);
    expect(profileIndex('Test', 43), 43);
  });

  for (final team in [true, false]) {
    testWidgets(
      'Select a new preset in the ${team ? "team" : "party"} picker',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(460, 640));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          MaterialApp(
            // Keep the parent form wide enough for Flutter's square test font.
            theme: ThemeData(
              bottomSheetTheme: const BottomSheetThemeData(
                constraints: BoxConstraints(maxWidth: 360),
              ),
            ),
            home: Scaffold(
              body: team
                  ? const AddTeamMemberDialog(roles: [])
                  : const AddNewPartyScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find
              .byIcon(
                team ? Icons.camera_alt_rounded : Icons.add_a_photo_outlined,
              )
              .first,
        );
        await tester.pumpAndSettle();
        for (final option in ['Camera', 'Gallery', 'Avatar']) {
          expect(find.text(option), findsOneWidget);
        }
        await tester.tap(find.text('Avatar'));
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byType(BottomSheet),
            matching: find.byType(Image),
          ),
          findsNWidgets(44),
        );
        expect(find.text('View all'), findsNothing);
        expect(find.text('Show less'), findsNothing);
        {
          final sheet = find.byType(BottomSheet);
          expect(tester.getSize(sheet).height, closeTo(320, 1));
          expect(
            tester.widget<Text>(find.text('Choose an Avatar')).textAlign,
            TextAlign.center,
          );
          final rows = <double, List<double>>{};
          final images = find.descendant(
            of: sheet,
            matching: find.byType(Image),
          );
          for (var i = 0; i < images.evaluate().length; i++) {
            final center = tester.getCenter(images.at(i));
            rows.putIfAbsent(center.dy, () => []).add(center.dx);
          }
          expect(rows, isNotEmpty);
          for (final row in rows.values) {
            expect(
              (row.first + row.last) / 2,
              closeTo(tester.getCenter(sheet).dx, 1),
            );
          }
          await tester.drag(
            find.text('Choose an Avatar'),
            const Offset(0, -180),
          );
          await tester.pumpAndSettle();
          expect(tester.getSize(sheet).height, greaterThan(320));
          expect(tester.getSize(sheet).height, lessThanOrEqualTo(576));
        }
        final target = find.image(const AssetImage('assets/avatars/scout.png'));
        expect(
          tester.getSize(find.byType(ListView).last).width,
          lessThanOrEqualTo(360),
        );
        expect(find.byType(Image).evaluate().length, greaterThanOrEqualTo(44));
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
        expect(target, findsOneWidget);
        expect(find.byType(BottomSheet), findsNothing);
      },
    );
  }
}
