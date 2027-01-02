import 'package:flutter/material.dart';
import 'package:joyn/core/services/toast_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/models/user_business_model.dart';
import '../../../core/services/api_service.dart';
import '../../../core/theme/joyn_colors.dart';
import '../../../core/theme/joyn_typography.dart';
import '../../dashboard/presentation/business_setup_bottom_sheet.dart';
import 'demo_booking_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../providers/auth_provider.dart';

class _Premium {
  static List<BoxShadow> cardShadow = [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.05),
      blurRadius: 20,
      offset: const Offset(0, 8),
    ),
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.025),
      blurRadius: 4,
      offset: const Offset(0, 1),
    ),
  ];

  static List<BoxShadow> fieldShadow = [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.035),
      blurRadius: 10,
      offset: const Offset(0, 3),
    ),
  ];

  static List<BoxShadow> chipShadow(Color color) => [
    BoxShadow(
      color: color.withValues(alpha: 0.28),
      blurRadius: 14,
      offset: const Offset(0, 6),
    ),
  ];

  static List<BoxShadow> floatingShadow(Color color) => [
    BoxShadow(
      color: color.withValues(alpha: 0.35),
      blurRadius: 16,
      offset: const Offset(0, 6),
    ),
  ];

  static LinearGradient gradient(Color color) => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [color, Color.lerp(color, Colors.black, 0.18) ?? color],
  );

  static LinearGradient surfaceGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Colors.white, JoynColors.background],
  );
}

class CompanySelectionScreen extends ConsumerStatefulWidget {
  const CompanySelectionScreen({super.key, this.otpUserId});

  final String? otpUserId;

  @override
  ConsumerState<CompanySelectionScreen> createState() =>
      _CompanySelectionScreenState();
}

class _CompanySelectionScreenState
    extends ConsumerState<CompanySelectionScreen> {
  String? _loadingMessage = 'Loading businesses…';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      try {
        final loaded = await ref.read(authProvider.notifier).fetchUserBusinessesApi();
        if (!loaded) return;
      } finally {
        if (mounted) setState(() => _loadingMessage = null);
      }
      if (mounted && widget.otpUserId != null) {
        await _showWelcomeDemo(widget.otpUserId!);
      }
    });
  }

  Future<void> _showWelcomeDemo(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'demo_shown_$userId';
    if (!mounted || prefs.getBool(key) == true) return;
    final auth = ref.read(authProvider);
    if (auth.userBusinesses.isNotEmpty || auth.createdBusinesses.isNotEmpty ||
        ModalRoute.of(context)?.isCurrent != true) return;
    final dialog = showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => const DemoBookingDialog(),
    );
    await prefs.setBool(key, true);
    await dialog;
  }

  Future<void> _handleExistingCompanySelect(
    BuildContext context,
    WidgetRef ref,
    String companyName, [
    UserBusinessModel? business,
  ]) async {
    if (_loadingMessage != null) return;
    HapticFeedback.selectionClick();
    if (business != null &&
        !business.isOwner &&
        business.inviteStatus == 'pending') {
      _showInvitationResponseDialog(context, ref, business);
      return;
    }
    await _selectCompany(companyName, business);
  }

  Future<void> _selectCompany(
    String companyName,
    UserBusinessModel? business, {
    bool refreshBusinesses = false,
  }) async {
    if (!mounted || _loadingMessage != null) return;
    setState(() => _loadingMessage = 'Opening business…');
    try {
      final auth = ref.read(authProvider.notifier);
      if (refreshBusinesses) await auth.fetchUserBusinessesApi();
      if (!mounted) return;
      await auth.selectCompany(companyName, business);
      if (mounted) context.go('/dashboard');
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open business. Try again.')),
      );
    } finally {
      if (mounted) setState(() => _loadingMessage = null);
    }
  }

  Future<void> _showInvitationResponseDialog(
    BuildContext context,
    WidgetRef ref,
    UserBusinessModel business,
  ) async {
    final teamMemberId = business.teamMemberId;
    if (teamMemberId == null || teamMemberId.isEmpty) {
      await _selectCompany(business.businessName, business);
      return;
    }

    bool isSubmitting = false;
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            'Business Invitation',
            style: JoynTypography.titleMedium.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          content: Text(
            'You have been invited to join "${business.businessName}" as ${business.userRole}. Would you like to accept or reject this invitation?',
            style: JoynTypography.bodyMedium.copyWith(
              color: JoynColors.secondaryText,
              height: 1.4,
            ),
          ),
          actions: [
            TextButton(
              onPressed: isSubmitting
                  ? null
                  : () async {
                      setDialogState(() => isSubmitting = true);
                      final res = await ApiService.respondToTeamInvitation(
                        teamMemberId: teamMemberId,
                        action: 'reject',
                      );
                      if (ctx.mounted) Navigator.pop(ctx);
                      await ref
                          .read(authProvider.notifier)
                          .fetchUserBusinessesApi();
                      if (context.mounted) {
                        ToastService.show(
                          res['success'] == true ? 'Invitation rejected.' : (res['message']?.toString() ?? 'Failed to reject invitation.'),
                          success: res['success'] == true,
                        );
                      }
                    },
              child: Text(
                'Reject',
                style: TextStyle(
                  color: JoynColors.error,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            ElevatedButton(
              onPressed: isSubmitting
                  ? null
                  : () async {
                      setDialogState(() => isSubmitting = true);
                      final res = await ApiService.respondToTeamInvitation(
                        teamMemberId: teamMemberId,
                        action: 'accept',
                      );
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (res['success'] == true) {
                        await _selectCompany(
                          business.businessName,
                          business,
                          refreshBusinesses: true,
                        );
                      } else if (context.mounted) {
                        ToastService.show(
                          res['message']?.toString() ?? 'Failed to accept invitation.',
                        );
                      }
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: JoynColors.success,
                foregroundColor: Colors.white,
                elevation: 0,
              ),
              child: isSubmitting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text(
                      'Accept',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  void _handleCreateNewBusiness(BuildContext context, WidgetRef ref) {
    HapticFeedback.selectionClick();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const BusinessSetupBottomSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);
    final userBusinesses = authState.userBusinesses;
    final fallbackBusinesses = authState.createdBusinesses;
    final bool hasBusinesses =
        userBusinesses.isNotEmpty || fallbackBusinesses.isNotEmpty;

    final screen = Scaffold(
      backgroundColor: JoynColors.background,
      appBar: AppBar(
        backgroundColor: JoynColors.background,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        leading: IconButton(
          icon: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: JoynColors.chipBackground,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.arrow_back_rounded,
              size: 18,
              color: JoynColors.secondaryText,
            ),
          ),
          onPressed: () => context.pop(),
        ),
        centerTitle: true,
        title: Text(
          'Choose Company',
          style: JoynTypography.titleMedium.copyWith(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.2,
            color: JoynColors.primary,
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          gradient: _Premium.gradient(JoynColors.primary),
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: _Premium.chipShadow(JoynColors.primary),
                        ),
                        child: const Icon(
                          Icons.business_center_rounded,
                          size: 20,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Select Your Company',
                              style: JoynTypography.titleMedium.copyWith(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.2,
                                color: JoynColors.primary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Choose a company to continue or create a new one',
                              style: JoynTypography.subtitle.copyWith(
                                fontSize: 13,
                                height: 1.4,
                                color: JoynColors.secondaryText,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 28),

                  if (hasBusinesses) ...[
                    _buildSectionHeader(
                      1,
                      'Your Businesses & Firms',
                      Icons.work_outline_rounded,
                    ),
                    const SizedBox(height: 16),
                  ],

                  if (userBusinesses.isNotEmpty)
                    ...userBusinesses.map((biz) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: _buildUserBusinessCard(
                          context: context,
                          ref: ref,
                          business: biz,
                        ),
                      );
                    })
                  else
                    ...fallbackBusinesses.map((company) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: _buildBusinessCard(
                          context: context,
                          ref: ref,
                          companyName: company,
                        ),
                      );
                    }),

                  if (hasBusinesses) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Container(height: 1, color: JoynColors.border),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Text(
                            'OR',
                            style: JoynTypography.caption.copyWith(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: JoynColors.secondaryText,
                              letterSpacing: 1,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Container(height: 1, color: JoynColors.border),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                  ],

                  if (hasBusinesses) ...[
                    _buildSectionHeader(
                      2,
                      'Create New',
                      Icons.add_circle_outline_rounded,
                    ),
                    const SizedBox(height: 16),
                  ],

                  _buildCreateNewBusinessCard(context: context, ref: ref),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    final loadingMessage = _loadingMessage;
    return PopScope(
      canPop: loadingMessage == null,
      child: Stack(
        fit: StackFit.expand,
        children: [
          screen,
          if (loadingMessage != null) ...[
            const ModalBarrier(dismissible: false, color: Colors.black26),
            Center(
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(),
                      const SizedBox(height: 12),
                      Text(loadingMessage),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSectionHeader(int number, String title, IconData icon) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: _Premium.gradient(Colors.black87),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.22),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Text(
                '$number',
                style: JoynTypography.caption.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Icon(icon, size: 17, color: JoynColors.primary),
            const SizedBox(width: 6),
            Text(
              title,
              style: JoynTypography.bodyLarge.copyWith(
                fontWeight: FontWeight.w800,
                fontSize: 17,
                letterSpacing: -0.2,
                color: JoynColors.primary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          height: 1.2,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                JoynColors.border,
                JoynColors.border.withValues(alpha: 0.0),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildUserBusinessCard({
    required BuildContext context,
    required WidgetRef ref,
    required UserBusinessModel business,
  }) {
    final isOwner = business.isOwner;
    return Container(
      decoration: BoxDecoration(
        gradient: _Premium.surfaceGradient,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: JoynColors.border, width: 1.2),
        boxShadow: _Premium.cardShadow,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () {
            HapticFeedback.lightImpact();
            _handleExistingCompanySelect(
              context,
              ref,
              business.businessName,
              business,
            );
          },
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: isOwner
                          ? [
                              JoynColors.primary.withValues(alpha: 0.08),
                              JoynColors.primary.withValues(alpha: 0.16),
                            ]
                          : [
                              const Color(0xFF2563EB).withValues(alpha: 0.10),
                              const Color(0xFF1D4ED8).withValues(alpha: 0.20),
                            ],
                    ),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    business.businessName.isNotEmpty
                        ? business.businessName[0].toUpperCase()
                        : '?',
                    style: JoynTypography.titleMedium.copyWith(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: isOwner
                          ? JoynColors.primary
                          : const Color(0xFF1D4ED8),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        business.businessName,
                        style: JoynTypography.bodyLarge.copyWith(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          color: JoynColors.primary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: isOwner
                                  ? const Color(0xFFDCFCE7)
                                  : (business.inviteStatus == 'pending'
                                        ? const Color(0xFFFEF3C7)
                                        : const Color(0xFFDBEAFE)),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  isOwner
                                      ? Icons.verified_user_rounded
                                      : (business.inviteStatus == 'pending'
                                            ? Icons.mark_email_unread_outlined
                                            : Icons.badge_outlined),
                                  size: 11,
                                  color: isOwner
                                      ? const Color(0xFF166534)
                                      : (business.inviteStatus == 'pending'
                                            ? const Color(0xFF92400E)
                                            : const Color(0xFF1D4ED8)),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  isOwner
                                      ? 'Owner'
                                      : (business.inviteStatus == 'pending'
                                            ? 'Invited • Tap to Accept/Reject'
                                            : 'Staff • ${business.userRole}'),
                                  style: JoynTypography.caption.copyWith(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: isOwner
                                        ? const Color(0xFF166534)
                                        : (business.inviteStatus == 'pending'
                                              ? const Color(0xFF92400E)
                                              : const Color(0xFF1D4ED8)),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (!isOwner && business.ownerName.isNotEmpty) ...[
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                'by ${business.ownerName}',
                                style: JoynTypography.caption.copyWith(
                                  fontSize: 10.5,
                                  color: JoynColors.secondaryText,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: JoynColors.chipBackground,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.arrow_forward_rounded,
                    size: 16,
                    color: JoynColors.secondaryText,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBusinessCard({
    required BuildContext context,
    required WidgetRef ref,
    required String companyName,
  }) {
    return Container(
      decoration: BoxDecoration(
        gradient: _Premium.surfaceGradient,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: JoynColors.border, width: 1.2),
        boxShadow: _Premium.cardShadow,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () {
            HapticFeedback.lightImpact();
            _handleExistingCompanySelect(context, ref, companyName);
          },
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        JoynColors.primary.withValues(alpha: 0.08),
                        JoynColors.primary.withValues(alpha: 0.16),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    companyName.isNotEmpty ? companyName[0].toUpperCase() : '?',
                    style: JoynTypography.titleMedium.copyWith(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: JoynColors.primary,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        companyName,
                        style: JoynTypography.bodyLarge.copyWith(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          color: JoynColors.primary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: JoynColors.chipBackground,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          'Business',
                          style: JoynTypography.caption.copyWith(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: JoynColors.secondaryText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: JoynColors.chipBackground,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.arrow_forward_rounded,
                    size: 16,
                    color: JoynColors.secondaryText,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCreateNewBusinessCard({
    required BuildContext context,
    required WidgetRef ref,
  }) {
    return Container(
      decoration: BoxDecoration(
        gradient: _Premium.gradient(JoynColors.primary),
        borderRadius: BorderRadius.circular(20),
        boxShadow: _Premium.floatingShadow(JoynColors.primary),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () {
            HapticFeedback.mediumImpact();
            _handleCreateNewBusiness(context, ref);
          },
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.add_rounded,
                    size: 26,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Create New Business',
                        style: JoynTypography.bodyLarge.copyWith(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Start fresh with a new company',
                        style: JoynTypography.caption.copyWith(
                          fontSize: 12,
                          color: Colors.white.withValues(alpha: 0.8),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.arrow_forward_rounded,
                    size: 16,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
