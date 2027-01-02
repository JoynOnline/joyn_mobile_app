// lib/features/dashboard/presentation/dashboard_screen.dart

import 'package:flutter/material.dart';
import 'package:joyn/core/services/toast_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:joyn/features/Inventory/presentation/payment_in_screen.dart';
import 'package:joyn/features/orders/presentation/sale_orders_list_screen.dart';
import 'package:joyn/features/orders/models/sales_models.dart';
import 'package:joyn/features/orders/data/sales_repository.dart';
import '../../../core/theme/joyn_colors.dart';
import '../../../core/theme/joyn_typography.dart';
import '../../auth/providers/auth_provider.dart';
import 'business_setup_bottom_sheet.dart';
import 'package:joyn/core/widgets/joyn_logout_dialog.dart';
import 'package:joyn/features/label_printing/presentation/label_print_screen.dart';
import 'package:joyn/features/reports/Presentation/overview_screen.dart';
import 'package:joyn/features/reports/Presentation/reports_screen.dart';
import '../../../core/services/sync_service.dart';
import '../../../core/services/api_service.dart';
import '../../../core/widgets/whatsapp_support_widget.dart';

class _DashColors {
  static const pageBackground = Color(0xFFF7F8FA);
  static const cardBackground = Color.fromRGBO(255, 255, 255, 1.0);
  static const cardBorder = Color.fromRGBO(235, 236, 240, 1.0);
  static const iconChipBackgroundStart = Color.fromRGBO(250, 250, 252, 1.0);
  static const iconChipBackgroundEnd = Color.fromRGBO(240, 240, 244, 1.0);
  static const addButtonStart = Color.fromRGBO(200, 40, 51, 1.0);
  static const addButtonEnd = Color.fromRGBO(168, 24, 34, 1.0);
  static const addButtonText = Color.fromRGBO(255, 255, 255, 1.0);
  static const arrowButtonStart = Color.fromRGBO(32, 32, 38, 1.0);
  static const arrowButtonEnd = Color.fromRGBO(14, 14, 18, 1.0);

  // ── Toggle colors ──
  static const toggleTrack = Color.fromRGBO(255, 255, 255, 1.0);
  static const toggleActiveStart = Color(0xFF000000);
  static const toggleActiveEnd = Color(0xFF000000);
  static const toggleInactiveText = Color.fromRGBO(110, 112, 122, 1.0);
}

class DashboardScreen extends ConsumerStatefulWidget {
  final bool autoShowSetup;

  const DashboardScreen({super.key, this.autoShowSetup = false});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  int _bottomNavIndex = 0;
  int _tabBeforeSales = 0;

  void _returnFromSales() {
    setState(() => _bottomNavIndex = _tabBeforeSales);
  }
  bool _hasTriggeredPopup = false;
  int _unreadNotifications = 0;

  /// Home tab ke andar toggle: 0 = Dashboard, 1 = Overview
  int _homeTabIndex = 0;

  @override
  void initState() {
    super.initState();
    _fetchUnreadNotifications();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_hasTriggeredPopup && widget.autoShowSetup && mounted) {
        _hasTriggeredPopup = true;
        _showBusinessSetupPopup();
      }
      // Silently reconcile pending offline mutations with cloud in background
      SyncService.getInstance()
          .then((s) => s.performFullSync())
          .catchError((_) => <String, dynamic>{'success': false});
    });
  }

  @override
  void didUpdateWidget(covariant DashboardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.autoShowSetup && !oldWidget.autoShowSetup) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _hasTriggeredPopup = true;
          _showBusinessSetupPopup();
        }
      });
    }
  }

  Future<void> _fetchUnreadNotifications() async {
    try {
      final res = await ApiService.getNotifications(limit: 1);
      if (res['success'] == true && mounted) {
        setState(() {
          _unreadNotifications = res['unreadCount'] ?? 0;
        });
      }
    } catch (_) {}
  }

  void _showBusinessSetupPopup() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const BusinessSetupBottomSheet(),
    );
  }

  void _showComingSoonSnackBar(String featureName) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$featureName feature coming soon'),
        duration: const Duration(seconds: 2),
        backgroundColor: JoynColors.primary,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  void _showSettingsMenu() {
    showModalBottomSheet(
      context: context,
      backgroundColor: JoynColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: JoynColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              ListTile(
                leading: const Icon(
                  Icons.storefront_outlined,
                  color: JoynColors.primary,
                ),
                title: Text(
                  'Business Profile',
                  style: JoynTypography.bodyLarge.copyWith(fontSize: 15),
                ),
                onTap: () {
                  Navigator.pop(context);
                  context.push('/business-profile');
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.notifications_outlined,
                  color: JoynColors.primary,
                ),
                title: Text(
                  'Notifications',
                  style: JoynTypography.bodyLarge.copyWith(fontSize: 15),
                ),
                subtitle: Text(
                  'Alerts, stock warnings & system messages',
                  style: JoynTypography.bodySmall.copyWith(
                    fontSize: 12,
                    color: JoynColors.secondaryText,
                  ),
                ),
                trailing: _unreadNotifications > 0
                    ? Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEF4444),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '$_unreadNotifications',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      )
                    : null,
                onTap: () {
                  Navigator.pop(context);
                  setState(() => _unreadNotifications = 0);
                  context
                      .push('/notifications')
                      .then((_) => _fetchUnreadNotifications());
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.currency_rupee_rounded,
                  color: JoynColors.primary,
                ),
                title: Text(
                  'Payment Reminders',
                  style: JoynTypography.bodyLarge.copyWith(fontSize: 15),
                ),
                subtitle: Text(
                  'Overdue debtors, WhatsApp reminders & UPI payment links',
                  style: JoynTypography.bodySmall.copyWith(
                    fontSize: 12,
                    color: JoynColors.secondaryText,
                  ),
                ),
                onTap: () {
                  Navigator.pop(context);
                  context.push('/payment-reminders');
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.cloud_sync_outlined,
                  color: JoynColors.primary,
                ),
                title: Text(
                  'Cloud Backup & Sync',
                  style: JoynTypography.bodyLarge.copyWith(fontSize: 15),
                ),
                subtitle: Text(
                  'Manage automatic sync and cloud database backups',
                  style: JoynTypography.bodySmall.copyWith(
                    fontSize: 12,
                    color: JoynColors.secondaryText,
                  ),
                ),
                onTap: () {
                  Navigator.pop(context);
                  context.push('/cloud-backup');
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.logout_rounded,
                  color: JoynColors.error,
                ),
                title: Text(
                  'Log Out',
                  style: JoynTypography.bodyLarge.copyWith(
                    fontSize: 15,
                    color: JoynColors.error,
                  ),
                ),
                onTap: () async {
                  Navigator.pop(context);
                  await _handleLogout();
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.delete_forever_rounded,
                  color: JoynColors.error,
                ),
                title: Text(
                  'Delete Account',
                  style: JoynTypography.bodyLarge.copyWith(
                    fontSize: 15,
                    color: JoynColors.error,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: Text(
                  'Permanently delete your account & all businesses',
                  style: JoynTypography.bodySmall.copyWith(
                    fontSize: 12,
                    color: JoynColors.secondaryText,
                  ),
                ),
                onTap: () async {
                  Navigator.pop(context);
                  await _handleDeleteAccount();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _handleLogout() async {
    final confirmed = await showJoynLogoutConfirmation(context);
    if (confirmed && mounted) {
      await ref.read(authProvider.notifier).logout();
      if (mounted) {
        context.go('/onboarding');
      }
    }
  }

  Future<void> _handleDeleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: JoynColors.error.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.delete_forever_rounded,
                color: JoynColors.error,
                size: 22,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Delete Account Permanently?',
                style: JoynTypography.titleMedium.copyWith(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          'This will permanently delete your account, all businesses you own, and all associated sales, purchases, parties, inventory, and reports. This action cannot be undone.',
          style: JoynTypography.bodyMedium.copyWith(
            color: JoynColors.secondaryText,
            height: 1.45,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'Cancel',
              style: TextStyle(
                color: JoynColors.secondaryText,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: JoynColors.error,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text(
              'Delete Permanently',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const PopScope(
        canPop: false,
        child: Center(child: CircularProgressIndicator()),
      ),
    );

    final res = await ref.read(authProvider.notifier).deleteAccountApi();

    if (mounted) {
      Navigator.of(context, rootNavigator: true).pop();
      if (res['success'] == true) {
        ToastService.show(
          'Account and all businesses deleted permanently.',
          success: true,
        );
        context.go('/onboarding');
      } else {
        _showSnack(
          res['message']?.toString() ?? 'Failed to delete account.',
          isError: true,
        );
      }
    }
  }

  // ============================================================
  // SNACKBAR HELPER
  // ============================================================
  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Icon(
                isError
                    ? Icons.error_outline_rounded
                    : Icons.check_circle_rounded,
                color: Colors.white,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(msg)),
            ],
          ),
          backgroundColor: isError ? JoynColors.error : JoynColors.primary,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  // ============================================================
  // PAYMENT IN / OUT FLOW  ✅ FULLY WIRED
  // ============================================================
  Future<void> _openPaymentFlow({required bool isPaymentOut}) async {
    // ── Step 1: Show loading while fetching parties
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(
        child: CircularProgressIndicator(color: JoynColors.primary),
      ),
    );

    final repo = SalesRepository();
    List<PartyModel> parties = [];
    try {
      parties = await repo.getParties();
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop(); // close loader
      _showSnack('Failed to load parties: $e', isError: true);
      return;
    }

    if (!mounted) return;
    Navigator.of(context).pop(); // close loader

    // ── Step 2: No parties → prompt to add one
    if (parties.isEmpty) {
      _showSnack('No parties found. Add a party first.', isError: true);
      return;
    }

    // ── Step 3: Party picker sheet
    final selected = await showModalBottomSheet<PartyModel>(
      context: context,
      backgroundColor: JoynColors.background,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _PartyPickerSheet(
        parties: parties,
        title: isPaymentOut
            ? 'Select Party — Payment Out'
            : 'Select Party — Payment In',
      ),
    );

    if (selected == null || !mounted) return;

    // ── Step 4: Open PaymentInScreen with forced direction
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PaymentInScreen(
          party: selected,
          isPaymentOut: isPaymentOut, // ✅ forced direction
        ),
      ),
    );

    // ── Step 5: Success feedback
    if (saved == true && mounted) {
      _showSnack(
        isPaymentOut
            ? 'Payment Out recorded successfully'
            : 'Payment In recorded successfully',
      );
    }
  }

  Future<bool> _showExitConfirmationDialog() async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: JoynColors.primary.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.exit_to_app_rounded,
                color: JoynColors.primary,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            const Text(
              'Exit JOYN?',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
          ],
        ),
        content: const Text(
          'Are you sure you want to close and exit the app?',
          style: TextStyle(fontSize: 14, color: Colors.black87),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            ),
            child: Text(
              'Cancel',
              style: TextStyle(
                color: Colors.grey.shade700,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: JoynColors.primary,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            ),
            child: const Text(
              'Exit',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);

    final String appBarTitle = (authState.businessName.isNotEmpty)
        ? authState.businessName
        : (authState.selectedCompany != null &&
              authState.selectedCompany!.isNotEmpty)
        ? authState.selectedCompany!
        : 'Welcome User';

    Widget body;
    switch (_bottomNavIndex) {
      case 0:
        body = _buildHomeView();
        break;
      case 1:
        body = authState.permissions.accessSales
            ? SaleOrdersListScreen(onBack: _returnFromSales)
            : _buildAccessDeniedView('Sales', authState.userRole);
        break;
      case 2:
        body = authState.permissions.accessReports
            ? const ReportsScreen()
            : _buildAccessDeniedView('Reports', authState.userRole);
        break;
      case 3:
        body = _buildMoreView();
        break;
      default:
        body = _buildHomeView();
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        if (_bottomNavIndex == 1) {
          _returnFromSales();
          return;
        }
        final shouldExit = await _showExitConfirmationDialog();
        if (shouldExit) {
          SystemNavigator.pop();
        }
      },
      child: Scaffold(
        backgroundColor: _DashColors.pageBackground,
        appBar: AppBar(
          automaticallyImplyLeading: false,
          backgroundColor: _DashColors.pageBackground,
          elevation: 0,
          scrolledUnderElevation: 0,
          titleSpacing: 16,
          title: Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: InkWell(
                    onTap: () {
                      context.push('/company-selection');
                    },
                    borderRadius: BorderRadius.circular(10),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 4,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              appBarTitle,
                              style: JoynTypography.bodyLarge.copyWith(
                                fontWeight: FontWeight.w800,
                                fontSize: 20,
                                letterSpacing: -0.4,
                                color: const Color(0xFF1A1A1F),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 22,
                            color: JoynColors.primary,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              InkWell(
                onTap: () {
                  setState(() => _unreadNotifications = 0);
                  context
                      .push('/notifications')
                      .then((_) => _fetchUnreadNotifications());
                },
                borderRadius: BorderRadius.circular(12),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: _DashColors.cardBackground,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: JoynColors.border, width: 1),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.04),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.notifications_none_rounded,
                        size: 22,
                        color: JoynColors.primary,
                      ),
                    ),
                    if (_unreadNotifications > 0)
                      Positioned(
                        top: -3,
                        right: -3,
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: const BoxDecoration(
                            color: Color(0xFFEF4444),
                            shape: BoxShape.circle,
                          ),
                          constraints: const BoxConstraints(
                            minWidth: 16,
                            minHeight: 16,
                          ),
                          child: Text(
                            _unreadNotifications > 9
                                ? '9+'
                                : '$_unreadNotifications',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: () {
                  context.push('/business-profile');
                },
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: 40,
                  height: 40,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: _DashColors.cardBackground,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: JoynColors.border, width: 1),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.04),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.storefront_rounded,
                    size: 22,
                    color: JoynColors.primary,
                  ),
                ),
              ),
            ],
          ),
        ),
        body: body,
        floatingActionButton: const WhatsAppFloatingButton(),
        bottomNavigationBar: Container(
          decoration: BoxDecoration(
            color: _DashColors.pageBackground,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 16,
                offset: const Offset(0, -4),
              ),
            ],
          ),
          child: SafeArea(
            top: false,
            child: Container(
              margin: const EdgeInsets.fromLTRB(16, 8, 16, 10),
              padding: const EdgeInsets.symmetric(vertical: 4),
              decoration: BoxDecoration(
                color: _DashColors.cardBackground,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: _DashColors.cardBorder, width: 1),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: BottomNavigationBar(
                currentIndex: _bottomNavIndex,
                onTap: (index) {
                  if (index == 1 && !authState.permissions.accessSales) {
                    _showSnack(
                      'Access Restricted: Your role (${authState.userRole}) does not have permission to access Sales.',
                      isError: true,
                    );
                    return;
                  }
                  if (index == 2 && !authState.permissions.accessReports) {
                    _showSnack(
                      'Access Restricted: Your role (${authState.userRole}) does not have permission to access Reports.',
                      isError: true,
                    );
                    return;
                  }
                  setState(() {
                    _bottomNavIndex = index;
                  });
                },
                type: BottomNavigationBarType.fixed,
                backgroundColor: Colors.transparent,
                elevation: 0,
                selectedItemColor: JoynColors.primary,
                unselectedItemColor: JoynColors.secondaryText,
                selectedLabelStyle: JoynTypography.caption.copyWith(
                  fontWeight: FontWeight.w700,
                  fontSize: 11.5,
                ),
                unselectedLabelStyle: JoynTypography.caption.copyWith(
                  fontWeight: FontWeight.w500,
                  fontSize: 11.5,
                ),
                items: [
                  const BottomNavigationBarItem(
                    icon: Icon(Icons.home_rounded),
                    label: 'Home',
                  ),
                  BottomNavigationBarItem(
                    icon: Icon(
                      authState.permissions.accessSales
                          ? Icons.shopping_cart_outlined
                          : Icons.lock_outline_rounded,
                    ),
                    label: 'Sales',
                  ),
                  BottomNavigationBarItem(
                    icon: Icon(
                      authState.permissions.accessReports
                          ? Icons.file_copy
                          : Icons.lock_outline_rounded,
                    ),
                    label: 'Reports',
                  ),
                  const BottomNavigationBarItem(
                    icon: Icon(Icons.more_horiz_rounded),
                    label: 'More',
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // HOME VIEW
  // ============================================================
  Widget _buildHomeView() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
          child: _buildHomeToggle(),
        ),
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 260),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) {
              return FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0.03, 0),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              );
            },
            child: _homeTabIndex == 0
                ? KeyedSubtree(
                    key: const ValueKey('home_dash'),
                    child: _buildDashboardSectionCardsList(),
                  )
                : const OverviewScreen(key: ValueKey('home_overview')),
          ),
        ),
      ],
    );
  }

  Widget _buildHomeToggle() {
    return Container(
      height: 50,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: _DashColors.toggleTrack,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _DashColors.cardBorder, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 2,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final segWidth = constraints.maxWidth / 2;
          return Stack(
            children: [
              AnimatedPositioned(
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                left: _homeTabIndex == 0 ? 0 : segWidth,
                top: 0,
                bottom: 0,
                width: segWidth,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [
                        _DashColors.toggleActiveStart,
                        _DashColors.toggleActiveEnd,
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: _DashColors.toggleActiveStart.withValues(
                          alpha: 0.32,
                        ),
                        blurRadius: 12,
                        offset: const Offset(0, 5),
                      ),
                      BoxShadow(
                        color: _DashColors.toggleActiveStart.withValues(
                          alpha: 0.14,
                        ),
                        blurRadius: 4,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ),
              Row(
                children: [
                  _buildToggleLabel(index: 0, icon: Icons.home, label: 'Home'),
                  _buildToggleLabel(
                    index: 1,
                    icon: Icons.dashboard,
                    label: 'Dashboard',
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildToggleLabel({
    required int index,
    required IconData icon,
    required String label,
  }) {
    final isActive = _homeTabIndex == index;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          if (_homeTabIndex != index) {
            setState(() => _homeTabIndex = index);
          }
        },
        behavior: HitTestBehavior.opaque,
        child: Center(
          child: AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            style: JoynTypography.bodyMedium.copyWith(
              fontSize: 13.5,
              fontWeight: isActive ? FontWeight.w800 : FontWeight.w600,
              color: isActive ? Colors.white : _DashColors.toggleInactiveText,
              letterSpacing: -0.1,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedScale(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutBack,
                  scale: isActive ? 1.0 : 0.92,
                  child: Icon(
                    icon,
                    size: 16,
                    color: isActive
                        ? Colors.white
                        : _DashColors.toggleInactiveText,
                  ),
                ),
                const SizedBox(width: 7),
                Text(label),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDashboardSectionCardsList() {
    final authState = ref.watch(authProvider);
    final permissions = authState.permissions;
    final userRole = authState.userRole;

    return LayoutBuilder(
      builder: (context, constraints) {
        // Keep the same two-column composition as the web dashboard on wider
        // screens. On narrow phones, use one column to prevent cramped cards.
        final isWide = constraints.maxWidth >= 520;
        final cardColumns = isWide ? 2 : 1;
        final cardRatio = 5.8;

        Widget cardGrid(List<Widget> cards) => GridView.count(
          crossAxisCount: cardColumns,
          childAspectRatio: cardRatio,
          crossAxisSpacing: 8,
          mainAxisSpacing: 8,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: cards,
        );

        return ListView(
          padding: const EdgeInsets.fromLTRB(10, 3, 10, 6),
          children: [
            cardGrid([
              _buildDashboardSectionCard(
                mainIcon: Icons.shopping_cart_outlined,
                title: 'Sale',
                subtitle: 'Manage all your sales',
                primaryActionLabel: 'Add',
                accent: const Color(0xFF278B65),
                iconBackgroundColor: const Color(0xFFE8F5ED),
                isEnabled: permissions.accessSales,
                disabledReason: 'Role ($userRole) has no Sales access',
                onPrimaryTap: () => context.push('/add-sale-order'),
                onArrowTap: () => context.push('/sale-orders-list'),
              ),
              _buildDashboardSectionCard(
                mainIcon: Icons.shopping_bag_outlined,
                title: 'Purchase',
                subtitle: 'Manage all your purchases',
                primaryActionLabel: 'Add',
                accent: const Color(0xFFD47A2A),
                iconBackgroundColor: const Color(0xFFFCF0E3),
                isEnabled: permissions.accessPurchase,
                disabledReason: 'Role ($userRole) has no Purchase access',
                onPrimaryTap: () => context.push('/add-purchase-order'),
                onArrowTap: () => context.push('/purchase-orders-list'),
              ),
              _buildDashboardSectionCard(
                mainIcon: Icons.people_outline_rounded,
                title: 'Party',
                subtitle: 'Manage all your parties',
                primaryActionLabel: 'Add',
                accent: const Color(0xFF2863C8),
                iconBackgroundColor: const Color(0xFFEAF0FF),
                isEnabled: permissions.accessPartyDetails,
                disabledReason: 'Role ($userRole) has no Party access',
                onPrimaryTap: () => context.push('/add-party'),
                onArrowTap: () => context.push('/party-list'),
              ),
              _buildDashboardSectionCard(
                mainIcon: Icons.category_outlined,
                title: 'Items',
                subtitle: 'Manage your item catalogue',
                primaryActionLabel: 'Add',
                accent: const Color(0xFF168D98),
                iconBackgroundColor: const Color(0xFFE8F6F5),
                isEnabled: permissions.accessInventory,
                disabledReason: 'Role ($userRole) has no Inventory access',
                onPrimaryTap: () => context.push('/add-new-item'),
                onArrowTap: () => context.push('/items-list'),
              ),
            ]),
            const SizedBox(height: 10),
            cardGrid([
              _buildPaymentButton(
                label: 'Payment In',
                color: const Color(0xFF159447),
                isEnabled: permissions.accessSales,
                disabledReason: 'Role ($userRole) has no Payment IN access',
                onTap: () => _openPaymentFlow(isPaymentOut: false),
              ),
              _buildPaymentButton(
                label: 'Payment Out',
                color: const Color(0xFFD62D13),
                isEnabled: permissions.accessPurchase,
                disabledReason: 'Role ($userRole) has no Payment OUT access',
                onTap: () => _openPaymentFlow(isPaymentOut: true),
              ),
            ]),
            const SizedBox(height: 10),
            cardGrid([
              _buildWideActionCard(
                icon: Icons.inventory_2_outlined,
                title: 'Inventory',
                subtitle: 'Manage your inventory',
                background: const Color(0xFF1C4F71),
                iconBackground: const Color(0xFF47738D),
                isEnabled: permissions.accessInventory,
                disabledReason: 'Role ($userRole) has no Inventory access',
                onTap: () => context.push('/manage-inventory'),
              ),
              _buildWideActionCard(
                icon: Icons.qr_code_2_rounded,
                title: 'Barcode',
                subtitle: 'Generate barcodes & QR codes',
                background: const Color(0xFF2159D8),
                iconBackground: const Color(0xFF4B7BE3),
                isEnabled: permissions.accessInventory,
                disabledReason: 'Role ($userRole) has no Barcode access',
                onTap: _openFlashLabelPro,
              ),
            ]),
            const SizedBox(height: 10),
            _buildTransactionHistoryButton(),
            const SizedBox(height: 10),
          ],
        );
      },
    );
  }

  /// Full-width entry point to the Transaction History screen.
  Widget _buildTransactionHistoryButton() {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => context.push('/transaction-history'),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE5E7EB)),
            boxShadow: const [
              BoxShadow(
                color: Color(0x0A111827),
                blurRadius: 12,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: const Color(0xFFF3F4F6),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.history_rounded,
                  color: Color(0xFF111827),
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Transaction History',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF111827),
                  ),
                ),
              ),
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: const Color(0xFFF3F4F6),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.arrow_forward_rounded,
                  color: Color(0xFF111827),
                  size: 17,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

<<<<<<< HEAD
  Widget _buildBarcodeCard({bool isEnabled = true, String userRole = 'Staff'}) {
    return GestureDetector(
      onTap: () {
        if (!isEnabled) {
          HapticFeedback.lightImpact();
          _showSnack('Access Restricted: Role ($userRole) does not have permission for Barcodes/Inventory.', isError: true);
          return;
        }
        openLabelPrinting(context);
      },
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: isEnabled
              ? const LinearGradient(
                  colors: [Color(0xFF2563EB), Color(0xFF1D4ED8)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                )
              : const LinearGradient(
                  colors: [Color(0xFF94A3B8), Color(0xFF64748B)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
=======
  Future<void> _openFlashLabelPro() async {
    const channel = MethodChannel('com.joynonline.app/launcher');
    const pkg = 'com.flashlabel.flashlabelpro';
    const storeUrl =
        'https://play.google.com/store/apps/details?id=com.flashlabel.flashlabelpro';
    try {
      await channel.invokeMethod('openAppOrStore', {
        'packageName': pkg,
        'playStoreUrl': storeUrl,
      });
    } catch (_) {
      if (mounted) {
        _showSnack('Unable to open FlashLabel Pro.', isError: true);
      }
    }
  }

  Widget _buildWideActionCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color background,
    required Color iconBackground,
    required VoidCallback onTap,
    bool isEnabled = true,
    String? disabledReason,
  }) {
    final cardColor = isEnabled ? background : const Color(0xFF94A3B8);
    return Material(
      color: cardColor,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: isEnabled
            ? onTap
            : () {
                HapticFeedback.lightImpact();
                _showSnack(
                  disabledReason ?? 'Access restricted.',
                  isError: true,
                );
              },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: cardColor.withValues(alpha: 0.20),
                blurRadius: 12,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: isEnabled
                      ? iconBackground
                      : Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(13),
>>>>>>> MERGE_HEAD
                ),
                child: Icon(
                  isEnabled ? icon : Icons.lock_outline_rounded,
                  color: Colors.white,
                  size: 23,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: JoynTypography.bodyLarge.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 14.5,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      isEnabled
                          ? subtitle
                          : (disabledReason ?? 'Access restricted'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.88),
                        fontSize: 11.5,
                        height: 1.2,
                      ),
                    ),
                  ],
                ),
              ),
<<<<<<< HEAD
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 2),
            Text(
              isEnabled ? 'Print barcode / QR labels' : 'Access restricted by firm owner',
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 11,
                height: 1.2,
                fontWeight: FontWeight.w500,
=======
              const SizedBox(width: 5),
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.7),
                  ),
                ),
                child: const Icon(
                  Icons.arrow_forward_rounded,
                  color: Colors.white,
                  size: 18,
                ),
>>>>>>> MERGE_HEAD
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPaymentButton({
    required String label,
    required Color color,
    required VoidCallback onTap,
    bool isEnabled = true,
    String? disabledReason,
  }) {
    final isPaymentIn = label.toLowerCase().contains('in');
    final background = isPaymentIn
        ? const Color(0xFFC9EBD6)
        : const Color(0xFFF3DFE1);
    final iconColor = isPaymentIn
        ? const Color(0xFF159447)
        : const Color(0xFFD62D13);

    return Material(
      color: isEnabled ? background : const Color(0xFFE9ECEF),
      borderRadius: BorderRadius.circular(17),
      child: InkWell(
        borderRadius: BorderRadius.circular(17),
        onTap: isEnabled
            ? onTap
            : () {
                HapticFeedback.lightImpact();
                _showSnack(
                  disabledReason ?? 'Access restricted for $label.',
                  isError: true,
                );
              },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(17),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.035),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: isEnabled ? iconColor : const Color(0xFF94A3B8),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  isEnabled
                      ? (isPaymentIn
                            ? Icons.arrow_downward_rounded
                            : Icons.arrow_upward_rounded)
                      : Icons.lock_outline_rounded,
                  color: Colors.white,
                  size: 25,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: JoynTypography.bodyLarge.copyWith(
                        color: const Color(0xFF16171D),
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      isPaymentIn
                          ? 'Record payment received'
                          : 'Record payment paid out',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF69717D),
                        fontSize: 11.5,
                        height: 1.2,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 5),
              if (isEnabled)
                Material(
                  color: const Color(0xFF9F1020),
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: onTap,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.add_rounded,
                            color: Colors.white,
                            size: 16,
                          ),
                          SizedBox(width: 2),
                          Text(
                            'Add',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                const Icon(
                  Icons.lock_outline_rounded,
                  color: Color(0xFF94A3B8),
                  size: 18,
                ),
              const SizedBox(width: 6),
              if (isEnabled)
                Material(
                  color: Colors.black,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: onTap,
                    child: const SizedBox(
                      width: 32,
                      height: 32,
                      child: Icon(
                        Icons.arrow_forward_rounded,
                        color: Colors.white,
                        size: 17,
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

  Widget _buildDashboardSectionCard({
    required IconData mainIcon,
    required String title,
    required String subtitle,
    required String primaryActionLabel,
    required Color accent,
    required Color iconBackgroundColor,
    Color? cardBackgroundColor,
    VoidCallback? onPrimaryTap,
    VoidCallback? onArrowTap,
    bool isEnabled = true,
    String? disabledReason,
  }) {
    final effectiveAccent = isEnabled ? accent : const Color(0xFF94A3B8);

    return Material(
      color: isEnabled ? Colors.white : const Color(0xFFFAFAFB),
      borderRadius: BorderRadius.circular(17),
      child: InkWell(
        borderRadius: BorderRadius.circular(17),
        onTap: isEnabled
            ? (onArrowTap ?? onPrimaryTap)
            : () {
                HapticFeedback.lightImpact();
                _showSnack(
                  disabledReason ?? 'Access restricted for $title.',
                  isError: true,
                );
              },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(17),
            border: Border.all(color: const Color(0xFFE5E7EB)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.035),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 43,
                height: 43,
                decoration: BoxDecoration(
                  color: isEnabled
                      ? iconBackgroundColor
                      : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  isEnabled ? mainIcon : Icons.lock_outline_rounded,
                  color: effectiveAccent,
                  size: 23,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: JoynTypography.bodyLarge.copyWith(
                        fontWeight: FontWeight.w800,
                        fontSize: 14.5,
                        color: const Color(0xFF16171D),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      isEnabled
                          ? subtitle
                          : (disabledReason ?? 'Access restricted'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        height: 1.2,
                        color: Color(0xFF69717D),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 5),
              if (isEnabled)
                Material(
                  color: const Color(0xFF9F1020),
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: onPrimaryTap,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.add_rounded,
                            color: Colors.white,
                            size: 16,
                          ),
                          SizedBox(width: 2),
                          Text(
                            'Add',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                const Icon(
                  Icons.lock_outline_rounded,
                  color: Color(0xFF94A3B8),
                  size: 18,
                ),
              const SizedBox(width: 6),
              Container(
                width: 32,
                height: 32,
                decoration: const BoxDecoration(
                  color: Colors.black,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.arrow_forward_rounded,
                  color: Colors.white,
                  size: 17,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAccessDeniedView(String module, String role) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: const Color(0xFFFEE2E2),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFFCA5A5), width: 1.5),
              ),
              child: const Icon(
                Icons.lock_rounded,
                size: 36,
                color: Color(0xFFDC2626),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Access Restricted',
              style: JoynTypography.titleMedium.copyWith(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: JoynColors.primary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Your role ($role) does not have permission to access the $module module in this business.',
              textAlign: TextAlign.center,
              style: JoynTypography.subtitle.copyWith(
                fontSize: 13.5,
                color: JoynColors.secondaryText,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: () => setState(() => _bottomNavIndex = 0),
              icon: const Icon(Icons.home_rounded, size: 18),
              label: const Text('Back to Home'),
              style: ElevatedButton.styleFrom(
                backgroundColor: JoynColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMoreView() {
    final authState = ref.watch(authProvider);
    final permissions = authState.permissions;
    final userRole = authState.userRole;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.more_horiz_rounded,
              size: 72,
              color: JoynColors.primary,
            ),
            const SizedBox(height: 16),
            Text(
              'More Options',
              style: JoynTypography.titleMedium.copyWith(
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 40),
              child: Text(
                'Settings, Inventory, Parties, Items, and more will appear here.',
                style: JoynTypography.subtitle.copyWith(fontSize: 14),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: () {
                if (!permissions.accessInventory) {
                  _showSnack(
                    'Access Restricted: Your role ($userRole) does not have permission to access Inventory.',
                    isError: true,
                  );
                  return;
                }
                context.push('/manage-inventory');
              },
              icon: Icon(
                permissions.accessInventory
                    ? Icons.inventory_2_outlined
                    : Icons.lock_outline_rounded,
              ),
              label: const Text('Manage Inventory'),
              style: ElevatedButton.styleFrom(
                backgroundColor: JoynColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: () {
                if (!permissions.accessPartyDetails) {
                  _showSnack(
                    'Access Restricted: Your role ($userRole) does not have permission to access Parties.',
                    isError: true,
                  );
                  return;
                }
                context.push('/party-list');
              },
              icon: Icon(
                permissions.accessPartyDetails
                    ? Icons.people_outline_rounded
                    : Icons.lock_outline_rounded,
              ),
              label: const Text('Manage Parties'),
              style: ElevatedButton.styleFrom(
                backgroundColor: JoynColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: () {
                if (!permissions.accessInventory) {
                  _showSnack(
                    'Access Restricted: Your role ($userRole) does not have permission to access Items.',
                    isError: true,
                  );
                  return;
                }
                context.push('/items-list');
              },
              icon: Icon(
                permissions.accessInventory
                    ? Icons.category_outlined
                    : Icons.lock_outline_rounded,
              ),
              label: const Text('Manage Items'),
              style: ElevatedButton.styleFrom(
                backgroundColor: JoynColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: () {
                context.push('/payment-reminders');
              },
              icon: const Icon(Icons.currency_rupee_rounded),
              label: const Text('Payment Reminders & Debtors'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF4338CA),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: () {
                setState(() => _unreadNotifications = 0);
                context
                    .push('/notifications')
                    .then((_) => _fetchUnreadNotifications());
              },
              icon: const Icon(Icons.notifications_outlined),
              label: Text(
                _unreadNotifications > 0
                    ? 'Notifications ($_unreadNotifications new)'
                    : 'Notifications Feed',
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1E293B),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: _showSettingsMenu,
              icon: const Icon(Icons.settings_outlined),
              label: const Text('Settings'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0F172A),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _handleDeleteAccount,
              icon: const Icon(
                Icons.delete_forever_rounded,
                color: JoynColors.error,
              ),
              label: const Text(
                'Delete Account',
                style: TextStyle(
                  color: JoynColors.error,
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: JoynColors.error),
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// PARTY PICKER SHEET
// ============================================================
class _PartyPickerSheet extends StatefulWidget {
  const _PartyPickerSheet({required this.parties, required this.title});

  final List<PartyModel> parties;
  final String title;

  @override
  State<_PartyPickerSheet> createState() => _PartyPickerSheetState();
}

class _PartyPickerSheetState extends State<_PartyPickerSheet> {
  final _searchController = TextEditingController();
  late List<PartyModel> _filtered;

  @override
  void initState() {
    super.initState();
    _filtered = widget.parties;
    _searchController.addListener(_onSearch);
  }

  void _onSearch() {
    final q = _searchController.text.trim().toLowerCase();
    setState(() {
      _filtered = q.isEmpty
          ? widget.parties
          : widget.parties.where((p) {
              return p.name.toLowerCase().contains(q) ||
                  p.contactNumber.toLowerCase().contains(q);
            }).toList();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final maxH = MediaQuery.of(context).size.height * 0.75;
    return SafeArea(
      child: Container(
        constraints: BoxConstraints(maxHeight: maxH),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: JoynColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Text(
              widget.title,
              style: JoynTypography.titleMedium.copyWith(
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search party...',
                prefixIcon: const Icon(Icons.search_rounded),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 4),
              ),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: _filtered.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'No parties found',
                          style: JoynTypography.subtitle.copyWith(fontSize: 14),
                        ),
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      itemCount: _filtered.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, i) {
                        final p = _filtered[i];
                        final phone = p.contactNumber;
                        return ListTile(
                          leading: CircleAvatar(
                            backgroundColor: JoynColors.primary.withValues(
                              alpha: 0.1,
                            ),
                            child: const Icon(
                              Icons.person_outline_rounded,
                              color: JoynColors.primary,
                            ),
                          ),
                          title: Text(
                            p.name,
                            style: JoynTypography.bodyLarge.copyWith(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          subtitle: phone.isNotEmpty ? Text(phone) : null,
                          onTap: () => Navigator.of(context).pop(p),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
