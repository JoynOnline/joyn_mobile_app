import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import '../../../core/database/database_helper.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/file_upload_service.dart';
import '../../../core/services/toast_service.dart';
import '../models/team_member_model.dart';

class TeamMemberRepository {
  final DatabaseHelper _dbHelper = DatabaseHelper();

  static bool _isPhotoFile(String path) =>
      path.isNotEmpty && !path.startsWith('avatar://');

  Future<String> _storedPhoto(Database db, String id) async {
    final rows = await db.query(
      'team_members',
      columns: ['photoPath'],
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? '' : rows.first['photoPath'] as String? ?? '';
  }

  /// Compresses a newly picked photo; preset avatars pass through.
  Future<TeamMemberModel> _withStoredPhoto(
    TeamMemberModel member,
    String previous,
  ) async {
    final path = member.photoPath ?? '';
    if (!_isPhotoFile(path)) return member;
    try {
      return member.copyWith(
        photoPath: await FileUploadService.storePhoto(path),
      );
    } catch (e) {
      if (path != previous) ToastService.show('Photo not saved: $e');
      return member.copyWith(photoPath: previous);
    }
  }

  /// A photo is uploaded on its own: its path means nothing to the server.
  Map<String, dynamic> _payload(TeamMemberModel member) {
    final json = member.toJson();
    if (_isPhotoFile(member.photoPath ?? '')) {
      json.remove('photoPath');
    } else {
      json['photoPath'] = member.photoPath ?? '';
    }
    return json;
  }

  void _uploadPhotoIfChanged(String id, String path, String previous) {
    if (path == previous) return;
    if (!_isPhotoFile(path) && !_isPhotoFile(previous)) return;
    unawaited(
      FileUploadService.upload(
        owner: FileOwner.member,
        id: id,
        kind: 'photo',
        path: _isPhotoFile(path) ? path : null,
      ),
    );
  }

  Future<List<TeamMemberModel>> getTeamMembers() async {
    final db = await _dbHelper.database;

    // 1. Try fetching real-time from cloud API
    try {
      final res = await ApiService.fetchTeamMembers().timeout(const Duration(seconds: 4));
      if (res['success'] == true && res['teamMembers'] is List) {
        final photos = await FileUploadService.photoSync(FileOwner.member);
        final photoPaths = {
          for (final row in await db.query(
            'team_members',
            columns: ['id', 'photoPath'],
          ))
            row['id'] as String: row['photoPath'] as String? ?? '',
        };
        final cloudMembers = (res['teamMembers'] as List).map((raw) {
          final m = TeamMemberModel.fromJson(raw as Map<String, dynamic>);
          if ((m.photoPath ?? '').startsWith('avatar://')) return m;
          return m.copyWith(
            photoPath: photos.resolve(
              m.id,
              raw['photoVersion']?.toString(),
              photoPaths[m.id] ?? '',
            ),
          );
        }).toList();

        // Sync fresh server truth to SQLite
        await db.delete('team_members');
        for (final cm in cloudMembers) {
          await db.insert(
            'team_members',
            cm.toDb(),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
        photos.downloadMissing(
          (id, path) => db.update(
            'team_members',
            {'photoPath': path},
            where: 'id = ?',
            whereArgs: [id],
          ),
        );
        return cloudMembers;
      }
    } catch (e) {
      debugPrint('Error fetching cloud team members: $e');
    }

    // 2. Offline fallback to local SQLite
    final List<Map<String, dynamic>> maps = await db.query(
      'team_members',
      orderBy: 'createdAt DESC',
    );
    return maps.map((map) => TeamMemberModel.fromDb(map)).toList();
  }

  Future<Map<String, dynamic>?> insertTeamMember(TeamMemberModel member) async {
    final db = await _dbHelper.database;
    member = await _withStoredPhoto(member, '');
    await db.insert(
      'team_members',
      member.toDb(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );

    // Sync to cloud and update local SQLite with the server-generated UUID
    try {
      final res = await ApiService.createTeamMember(_payload(member));
      if (res['success'] == true && res['teamMember'] != null) {
        final serverMap = res['teamMember'] as Map<String, dynamic>;
        final serverMember = TeamMemberModel.fromJson(
          serverMap,
        ).copyWith(photoPath: member.photoPath);
        _uploadPhotoIfChanged(serverMember.id, member.photoPath ?? '', '');
        if (serverMember.id != member.id) {
          await db.delete('team_members', where: 'id = ?', whereArgs: [member.id]);
          await db.insert(
            'team_members',
            serverMember.toDb(),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }
      if (res['whatsappInvite'] is Map) {
        return Map<String, dynamic>.from(res['whatsappInvite'] as Map);
      }
      return {
        'success': false,
        'message': res['message']?.toString() ?? 'WhatsApp invite status unavailable.',
      };
    } catch (e) {
      debugPrint('Failed to sync team member to cloud: $e');
      return {'success': false, 'message': e.toString()};
    }
  }

  Future<void> updateTeamMember(TeamMemberModel member) async {
    final db = await _dbHelper.database;
    final previousPhoto = await _storedPhoto(db, member.id);
    member = await _withStoredPhoto(member, previousPhoto);
    await db.update(
      'team_members',
      member.toDb(),
      where: 'id = ?',
      whereArgs: [member.id],
    );

    try {
      await ApiService.updateTeamMember(member.id, _payload(member));
    } catch (e) {
      debugPrint('Failed to update team member in cloud: $e');
    }
    _uploadPhotoIfChanged(member.id, member.photoPath ?? '', previousPhoto);
  }

  Future<void> deleteTeamMember(String id) async {
    final db = await _dbHelper.database;
    await db.delete('team_members', where: 'id = ?', whereArgs: [id]);
    await FileUploadService.discard(FileOwner.member, id);

    try {
      await ApiService.deleteTeamMember(id);
    } catch (e) {
      debugPrint('Failed to delete team member in cloud: $e');
    }
  }

  Future<void> toggleMemberActive(String id, bool isActive) async {
    final db = await _dbHelper.database;
    await db.update(
      'team_members',
      {'isActive': isActive ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );

    try {
      await ApiService.toggleTeamMemberStatus(id, isActive);
    } catch (e) {
      debugPrint('Failed to toggle member status in cloud: $e');
    }
  }

  Future<void> deleteAllTeamMembers() async {
    final db = await _dbHelper.database;
    await db.delete('team_members');
  }
}