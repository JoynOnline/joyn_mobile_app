import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/services/api_service.dart';
import '../../../core/theme/joyn_colors.dart';
import '../../../core/theme/joyn_typography.dart';
import '../../team_management/models/team_member_model.dart';

class TeamMemberLoginHistoryScreen extends StatefulWidget {
  final TeamMemberModel member;

  const TeamMemberLoginHistoryScreen({super.key, required this.member});

  @override
  State<TeamMemberLoginHistoryScreen> createState() =>
      _TeamMemberLoginHistoryScreenState();
}

class _TeamMemberLoginHistoryScreenState
    extends State<TeamMemberLoginHistoryScreen> {
  bool _isLoading = true;
  List<Map<String, dynamic>> _sessions = [];
  bool _isOnline = false;
  String _inviteStatus = 'pending';
  DateTime? _lastLoginTime;
  DateTime? _lastLogoutTime;

  @override
  void initState() {
    super.initState();
    _isOnline = widget.member.isOnline;
    _inviteStatus = widget.member.inviteStatus;
    _lastLoginTime = widget.member.lastLoginTime;
    _lastLogoutTime = widget.member.lastLogoutTime;
    _loadSessions();
  }

  Future<void> _loadSessions() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiService.fetchMemberSessions(widget.member.id);
      if (!mounted) return;
      if (res['success'] == true) {
        final memberInfo = res['member'];
        final rawSessions = (res['sessions'] as List?) ?? [];
        setState(() {
          if (memberInfo is Map) {
            _isOnline = memberInfo['isOnline'] == true || memberInfo['isOnline'] == 1;
            _inviteStatus = (memberInfo['inviteStatus'] ?? _inviteStatus).toString();
            if (memberInfo['lastLoginTime'] != null) {
              _lastLoginTime = DateTime.tryParse(memberInfo['lastLoginTime'].toString());
            }
            if (memberInfo['lastLogoutTime'] != null) {
              _lastLogoutTime = DateTime.tryParse(memberInfo['lastLogoutTime'].toString());
            }
          }
          _sessions = rawSessions
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
          _isLoading = false;
        });
      } else {
        setState(() => _isLoading = false);
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _formatDateTime(DateTime? dt) {
    if (dt == null) return 'Never';
    final local = dt.toLocal();
    return DateFormat('dd MMM yyyy, hh:mm a').format(local);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: JoynColors.background,
      appBar: AppBar(
        backgroundColor: JoynColors.background,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        title: Text(
          '${widget.member.name} • Login History',
          style: JoynTypography.titleMedium.copyWith(
            fontWeight: FontWeight.w800,
            color: JoynColors.primary,
          ),
        ),
        actions: [
          IconButton(
            onPressed: _loadSessions,
            icon: const Icon(Icons.refresh_rounded, color: JoynColors.primary),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadSessions,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: JoynColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _inviteStatus == 'accepted'
                              ? (_isOnline ? JoynColors.success : Colors.grey)
                              : (_inviteStatus == 'rejected'
                                  ? JoynColors.error
                                  : Colors.orange),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _inviteStatus == 'accepted'
                            ? (_isOnline ? 'Currently Online' : 'Currently Offline')
                            : (_inviteStatus == 'rejected'
                                ? 'Invitation Rejected'
                                : 'Request Sent (Pending)'),
                        style: JoynTypography.bodyLarge.copyWith(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: _buildSummaryTile(
                          label: 'LAST LOGIN',
                          value: _formatDateTime(_lastLoginTime),
                          color: JoynColors.success,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _buildSummaryTile(
                          label: 'LAST LOGOUT',
                          value: _formatDateTime(_lastLogoutTime),
                          color: Colors.blueGrey,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'SESSION TIMELINE',
              style: JoynTypography.caption.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: 0.7,
                color: JoynColors.secondaryText,
              ),
            ),
            const SizedBox(height: 10),
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_sessions.isEmpty)
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: JoynColors.border),
                ),
                child: Column(
                  children: [
                    Icon(Icons.history_toggle_off_rounded,
                        size: 40, color: JoynColors.secondaryText.withValues(alpha: 0.5)),
                    const SizedBox(height: 10),
                    Text(
                      'No login or logout sessions recorded yet.',
                      style: JoynTypography.bodyMedium.copyWith(
                        color: JoynColors.secondaryText,
                        fontWeight: FontWeight.w600,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              )
            else
              ..._sessions.map((s) {
                final isLogin = (s['eventType'] ?? '').toString().toUpperCase() == 'LOGIN';
                final dt = DateTime.tryParse((s['createdAt'] ?? '').toString());
                final device = (s['deviceInfo'] ?? '').toString();
                final color = isLogin ? JoynColors.success : Colors.orange.shade700;
                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: JoynColors.border),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          isLogin ? Icons.login_rounded : Icons.logout_rounded,
                          color: color,
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isLogin ? 'Logged In' : 'Logged Out',
                              style: JoynTypography.bodyMedium.copyWith(
                                fontWeight: FontWeight.w800,
                                color: color,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _formatDateTime(dt),
                              style: JoynTypography.caption.copyWith(
                                fontWeight: FontWeight.w600,
                                color: JoynColors.primary,
                              ),
                            ),
                            if (device.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                device,
                                style: JoynTypography.caption.copyWith(
                                  fontSize: 11,
                                  color: JoynColors.secondaryText,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryTile({
    required String label,
    required String value,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: JoynTypography.caption.copyWith(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: JoynTypography.bodyMedium.copyWith(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: JoynColors.primary,
            ),
          ),
        ],
      ),
    );
  }
}
