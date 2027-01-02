import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/database/database_helper.dart';
import '../../../core/models/user_business_model.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/file_upload_service.dart';
import '../../../core/services/otp_autofill_service.dart';
import '../../../core/services/local_storage_service.dart';
import '../../../core/services/mobile_attribution_service.dart';
import '../../../core/services/notification_service.dart';
import '../../business_profile/data/business_profile_repository.dart';
import '../../business_profile/models/business_profile_model.dart';
import '../../../core/services/analytics_service.dart';
import '../../../core/services/auth_analytics_resolver.dart';

class AuthState {
  final bool isLoggedIn;
  final String phoneNumber;
  final String userName;
  final String businessName;
  final String email;
  final int resendCountdown;
  final bool isTimerRunning;
  final String? selectedCompany;
  final List<String> createdBusinesses;
  final List<UserBusinessModel> userBusinesses;
  final UserBusinessModel? activeBusiness;

  final String ownerName;
  final String gstNumber;
  final String businessType;
  final String businessCategory;
  final String phone2;
  final String website;
  final String address;
  final String city;
  final String state;
  final String pincode;
  final String country;
  final String description;
  final String booksStartDate;
  final bool hasLogo;
  final bool hasSignature;

  final String? logoImagePath;
  final String? signatureImagePath;
  final bool showGstOnCard;
  final bool showBusinessTypeOnCard;
  final bool showCategoryOnCard;

  // Phase 8: Branding, Bank Details & Invoice Customization
  final String bankName;
  final String accountNumber;
  final String ifscCode;
  final String branchName;
  final String upiId;
  final String invoiceTheme;
  final String invoiceColorHex;
  final String invoiceTerms;
  final bool showUpiQr;
  final String? logoUrl;
  final String? signatureUrl;

  const AuthState({
    this.isLoggedIn = false,
    this.phoneNumber = '',
    this.userName = '',
    this.businessName = '',
    this.email = '',
    this.resendCountdown = 28,
    this.isTimerRunning = false,
    this.selectedCompany,
    this.createdBusinesses = const [],
    this.userBusinesses = const [],
    this.activeBusiness,
    this.ownerName = '',
    this.gstNumber = '',
    this.businessType = 'Retail Business',
    this.businessCategory = 'Kirana/ General Merchant',
    this.phone2 = '',
    this.website = '',
    this.address = '',
    this.city = '',
    this.state = 'Delhi',
    this.pincode = '',
    this.country = 'India',
    this.description = '',
    this.booksStartDate = '',
    this.hasLogo = false,
    this.hasSignature = false,
    this.logoImagePath,
    this.signatureImagePath,
    this.showGstOnCard = false,
    this.showBusinessTypeOnCard = false,
    this.showCategoryOnCard = false,
    this.bankName = '',
    this.accountNumber = '',
    this.ifscCode = '',
    this.branchName = '',
    this.upiId = '',
    this.invoiceTheme = 'classic_blue',
    this.invoiceColorHex = '#4338CA',
    this.invoiceTerms = '',
    this.showUpiQr = true,
    this.logoUrl,
    this.signatureUrl,
  });

  BusinessPermissions get permissions =>
      activeBusiness?.permissions ??
      (isLoggedIn && (activeBusiness?.isOwner ?? true)
          ? BusinessPermissions.allGranted
          : const BusinessPermissions());

  bool get isOwner => activeBusiness?.isOwner ?? true;
  String get userRole => activeBusiness?.userRole ?? 'Owner';

  int get profileCompletionPercentage {
    int score = 0;
    if (businessName.isNotEmpty) score += 20;
    if (phoneNumber.isNotEmpty) score += 10;
    if (email.isNotEmpty) score += 10;
    if (address.isNotEmpty) score += 10;
    if (gstNumber.isNotEmpty) score += 10;
    if (businessType.isNotEmpty) score += 10;
    if (businessCategory.isNotEmpty) score += 10;
    if (hasLogo || (logoImagePath != null && logoImagePath!.isNotEmpty))
      score += 10;
    if (hasSignature ||
        (signatureImagePath != null && signatureImagePath!.isNotEmpty))
      score += 10;
    return score;
  }

  AuthState copyWith({
    bool? isLoggedIn,
    String? phoneNumber,
    String? userName,
    String? businessName,
    String? email,
    int? resendCountdown,
    bool? isTimerRunning,
    String? selectedCompany,
    List<String>? createdBusinesses,
    List<UserBusinessModel>? userBusinesses,
    UserBusinessModel? activeBusiness,
    bool clearActiveBusiness = false,
    // The logo and signature belong to a business: null alone would keep them.
    bool clearBusinessImages = false,
    String? ownerName,
    String? gstNumber,
    String? businessType,
    String? businessCategory,
    String? phone2,
    String? website,
    String? address,
    String? city,
    String? state,
    String? pincode,
    String? country,
    String? description,
    String? booksStartDate,
    bool? hasLogo,
    bool? hasSignature,
    String? logoImagePath,
    String? signatureImagePath,
    bool? showGstOnCard,
    bool? showBusinessTypeOnCard,
    bool? showCategoryOnCard,
    String? bankName,
    String? accountNumber,
    String? ifscCode,
    String? branchName,
    String? upiId,
    String? invoiceTheme,
    String? invoiceColorHex,
    String? invoiceTerms,
    bool? showUpiQr,
    String? logoUrl,
    String? signatureUrl,
  }) {
    return AuthState(
      isLoggedIn: isLoggedIn ?? this.isLoggedIn,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      userName: userName ?? this.userName,
      businessName: businessName ?? this.businessName,
      email: email ?? this.email,
      resendCountdown: resendCountdown ?? this.resendCountdown,
      isTimerRunning: isTimerRunning ?? this.isTimerRunning,
      selectedCompany: clearActiveBusiness
          ? null
          : (selectedCompany ?? this.selectedCompany),
      createdBusinesses: createdBusinesses ?? this.createdBusinesses,
      userBusinesses: userBusinesses ?? this.userBusinesses,
      activeBusiness: clearActiveBusiness
          ? null
          : (activeBusiness ?? this.activeBusiness),
      ownerName: ownerName ?? this.ownerName,
      gstNumber: gstNumber ?? this.gstNumber,
      businessType: businessType ?? this.businessType,
      businessCategory: businessCategory ?? this.businessCategory,
      phone2: phone2 ?? this.phone2,
      website: website ?? this.website,
      address: address ?? this.address,
      city: city ?? this.city,
      state: state ?? this.state,
      pincode: pincode ?? this.pincode,
      country: country ?? this.country,
      description: description ?? this.description,
      booksStartDate: booksStartDate ?? this.booksStartDate,
      hasLogo: hasLogo ?? this.hasLogo,
      hasSignature: hasSignature ?? this.hasSignature,
      logoImagePath: clearBusinessImages ? null : logoImagePath ?? this.logoImagePath,
      signatureImagePath: clearBusinessImages ? null : signatureImagePath ?? this.signatureImagePath,
      showGstOnCard: showGstOnCard ?? this.showGstOnCard,
      showBusinessTypeOnCard:
          showBusinessTypeOnCard ?? this.showBusinessTypeOnCard,
      showCategoryOnCard: showCategoryOnCard ?? this.showCategoryOnCard,
      bankName: bankName ?? this.bankName,
      accountNumber: accountNumber ?? this.accountNumber,
      ifscCode: ifscCode ?? this.ifscCode,
      branchName: branchName ?? this.branchName,
      upiId: upiId ?? this.upiId,
      invoiceTheme: invoiceTheme ?? this.invoiceTheme,
      invoiceColorHex: invoiceColorHex ?? this.invoiceColorHex,
      invoiceTerms: invoiceTerms ?? this.invoiceTerms,
      showUpiQr: showUpiQr ?? this.showUpiQr,
      logoUrl: clearBusinessImages ? null : logoUrl ?? this.logoUrl,
      signatureUrl: clearBusinessImages ? null : signatureUrl ?? this.signatureUrl,
    );
  }
}

class AuthNotifier extends StateNotifier<AuthState> {
  Timer? _timer;
  LocalStorageService? _storage;
  final BusinessProfileRepository _businessProfileRepository =
      BusinessProfileRepository();

  AuthNotifier() : super(const AuthState()) {
    _initStorage();
  }

  /// Call only after a successful auth response. Sets the Firebase user ID to
  /// the backend user ID, then fires exactly one of `sign_up` or `login`.
  Future<void> _recordAuthAnalytics({
    required Map<String, dynamic> result,
    required String method,
  }) async {
    final decision = resolveAuthAnalytics(result);
    if (decision.warning != null) {
      debugPrint('[Auth Analytics] method=$method ${decision.warning}');
    }

    await AnalyticsService.setUserId(decision.userId);

    switch (decision.event) {
      case AuthAnalyticsEvent.signUp:
        await AnalyticsService.logSignUp(
          method: method,
          userId: decision.userId,
        );
      case AuthAnalyticsEvent.login:
        await AnalyticsService.logLogin(
          method: method,
          userId: decision.userId,
        );
      case AuthAnalyticsEvent.none:
        break;
    }
  }

  Future<void> _initStorage() async {
    _storage = await LocalStorageService.getInstance();

    state = state.copyWith(
      isLoggedIn: _storage!.isLoggedIn,
      phoneNumber: _storage!.phoneNumber,
      userName: _storage!.userName,
      businessName: _storage!.businessName,
      email: _storage!.email,
      selectedCompany: _storage!.businessName.isNotEmpty
          ? _storage!.businessName
          : null,
      createdBusinesses: _storage!.businessesList,
      ownerName: _storage!.ownerName,
      gstNumber: _storage!.gstNumber,
      businessType: _storage!.businessType,
      businessCategory: _storage!.businessCategory,
      phone2: _storage!.phone2,
      website: _storage!.website,
      address: _storage!.address,
      city: _storage!.city,
      state: _storage!.state,
      pincode: _storage!.pincode,
      country: _storage!.country,
      description: _storage!.description,
      booksStartDate: _storage!.booksStartDate,
      hasLogo: _storage!.hasLogo,
      hasSignature: _storage!.hasSignature,
      logoImagePath: _storage!.logoImagePath,
      signatureImagePath: _storage!.signatureImagePath,
      showGstOnCard: _storage!.showGstOnCard,
      showBusinessTypeOnCard: _storage!.showBusinessTypeOnCard,
      showCategoryOnCard: _storage!.showCategoryOnCard,
    );

    await _loadFromDatabase();
  }

  Future<void> _loadFromDatabase() async {
    try {
      final dbProfile = await _businessProfileRepository.getBusinessProfile();
      if (dbProfile != null) {
        state = state.copyWith(
          businessName: dbProfile.businessName.isNotEmpty
              ? dbProfile.businessName
              : state.businessName,
          ownerName: dbProfile.ownerName.isNotEmpty
              ? dbProfile.ownerName
              : state.ownerName,
          gstNumber: dbProfile.gstNumber,
          businessType: dbProfile.businessType,
          businessCategory: dbProfile.businessCategory,
          phoneNumber: dbProfile.phone1.isNotEmpty
              ? dbProfile.phone1
              : state.phoneNumber,
          phone2: dbProfile.phone2,
          email: dbProfile.email.isNotEmpty ? dbProfile.email : state.email,
          website: dbProfile.website,
          address: dbProfile.address,
          city: dbProfile.city,
          state: dbProfile.state,
          pincode: dbProfile.pincode,
          country: dbProfile.country,
          description: dbProfile.description,
          booksStartDate: dbProfile.booksStartDate,
          logoImagePath: dbProfile.logoPath ?? state.logoImagePath,
          signatureImagePath:
              dbProfile.signaturePath ?? state.signatureImagePath,
          showGstOnCard: dbProfile.showGstOnCard,
          showBusinessTypeOnCard: dbProfile.showBusinessTypeOnCard,
          showCategoryOnCard: dbProfile.showCategoryOnCard,
          bankName: dbProfile.bankName,
          accountNumber: dbProfile.accountNumber,
          ifscCode: dbProfile.ifscCode,
          branchName: dbProfile.branchName,
          upiId: dbProfile.upiId,
          invoiceTheme: dbProfile.invoiceTheme,
          invoiceColorHex: dbProfile.invoiceColorHex,
          invoiceTerms: dbProfile.invoiceTerms,
          showUpiQr: dbProfile.showUpiQr,
          logoUrl: dbProfile.logoUrl,
          signatureUrl: dbProfile.signatureUrl,
        );
      }
    } catch (e) {
      debugPrint('Error loading from database: $e');
    }
  }

  Future<void> setPhoneNumber(String phone) async {
    state = state.copyWith(phoneNumber: phone);
    await _storage?.setPhoneNumber(phone);
  }

  Future<void> completeLogin() async {
    state = state.copyWith(isLoggedIn: true);
    await _storage?.setLoggedIn(true);
  }

  /// Phase 1 API Integration: Dispatch SMS OTP via 2Factor.in Gateway
  Future<Map<String, dynamic>> sendOtpApi(String phone) async {
    await setPhoneNumber(phone);
    startOtpTimer();
    OtpAutoFillService.instance.startListening(forceRestart: true);
    return await ApiService.sendOtp(phone);
  }

  /// Phase 1 API Integration: Verify OTP & Sync JWT Session
  Future<Map<String, dynamic>> verifyOtpApi(
    String otp, {
    bool isSignUp = false,
  }) async {
    debugPrint('VERIFY OTP METHOD CALLED');

    final attribution = await MobileAttributionService.instance.getPayload();
    final analytics = await AnalyticsService.appInstanceIdPayload();
    final result = await ApiService.verifyOtp(
      state.phoneNumber,
      otp,
      platform: MobileAttributionService.platformForCurrentDevice(),
      attribution: attribution,
      analytics: analytics,
    );

    if (result['success'] == true) {
      // Backend isNewUser decides; only a genuinely new user clears attribution.
      await MobileAttributionService.instance.clearIfNewUser(result);
      await _recordAuthAnalytics(result: result, method: 'phone_otp');

      await completeLogin();

      // Clear any cached session businesses and SQLite tables from a previous user
      await _storage?.clearUserSession();
      await DatabaseHelper().clearUserData();

      final List<dynamic> rawBusinesses = result['businesses'] ?? [];
      final List<UserBusinessModel> parsedBusinesses = rawBusinesses
          .map(
            (b) =>
                UserBusinessModel.fromJson(Map<String, dynamic>.from(b as Map)),
          )
          .toList();

      final List<String> userBizNames = parsedBusinesses
          .map((b) => b.businessName)
          .where((n) => n.isNotEmpty)
          .toList();

      // Set ONLY the authenticated user's business list
      await _storage?.setBusinessesList(userBizNames);

      UserBusinessModel? firstBiz = parsedBusinesses.isNotEmpty
          ? parsedBusinesses.first
          : null;
      if (firstBiz != null) {
        await ApiService.saveActiveBusinessId(firstBiz.id);
        await _storage?.setBusinessName(firstBiz.businessName);
      } else {
        await _storage?.setBusinessName('');
      }

      state = state.copyWith(
        createdBusinesses: userBizNames,
        userBusinesses: parsedBusinesses,
        activeBusiness: firstBiz,
        businessName: firstBiz?.businessName ?? '',
        selectedCompany: firstBiz?.businessName,
      );

      // Phase 9: Sync FCM Push Token with authenticated user
      NotificationService.syncTokenWithBackend();
    }
    return result;
  }

  /// Phase 1 API Integration: Google Login & Sync JWT Session
  Future<Map<String, dynamic>> googleLoginApi({
    required String email,
    String? displayName,
    String? photoUrl,
    String? idToken,
    bool isSignUp = false,
  }) async {
    final attribution = await MobileAttributionService.instance.getPayload();
    final analytics = await AnalyticsService.appInstanceIdPayload();
    final result = await ApiService.googleAuth(
      email: email,
      displayName: displayName,
      photoUrl: photoUrl,
      idToken: idToken,
      platform: MobileAttributionService.platformForCurrentDevice(),
      attribution: attribution,
      analytics: analytics,
    );
    if (result['success'] == true) {
      // Backend isNewUser decides; only a genuinely new user clears attribution.
      await MobileAttributionService.instance.clearIfNewUser(result);
      await _recordAuthAnalytics(result: result, method: 'google');
      await completeLogin();

      await ApiService.clearActiveBusinessId();
      await _storage?.clearUserSession();
      await _storage?.setPhoneNumber('');
      await DatabaseHelper().clearUserData();
      await _storage?.setEmail(email);

      final List<dynamic> rawBusinesses = result['businesses'] ?? [];
      final List<UserBusinessModel> parsedBusinesses = rawBusinesses
          .map(
            (b) =>
                UserBusinessModel.fromJson(Map<String, dynamic>.from(b as Map)),
          )
          .toList();

      final List<String> userBizNames = parsedBusinesses
          .map((b) => b.businessName)
          .where((n) => n.isNotEmpty)
          .toList();

      await _storage?.setBusinessesList(userBizNames);

      UserBusinessModel? firstBiz = parsedBusinesses.isNotEmpty
          ? parsedBusinesses.first
          : null;
      if (firstBiz != null) {
        await ApiService.saveActiveBusinessId(firstBiz.id);
        await _storage?.setBusinessName(firstBiz.businessName);
      } else {
        await ApiService.clearActiveBusinessId();
        await _storage?.setBusinessName('');
      }

      state = state.copyWith(
        email: email,
        phoneNumber: '',
        userName: displayName ?? '',
        createdBusinesses: userBizNames,
        userBusinesses: parsedBusinesses,
        clearActiveBusiness: firstBiz == null,
        activeBusiness: firstBiz,
        businessName: firstBiz?.businessName ?? '',
        selectedCompany: firstBiz?.businessName,
      );

      if (firstBiz != null) {
        await syncBusinessProfileFromBackend(firstBiz.id);
      }

      NotificationService.syncTokenWithBackend();
    }
    return result;
  }

  /// Apple Login / SignUp & Sync JWT Session
  Future<Map<String, dynamic>> appleLoginApi({
    required String appleUserId,
    String? email,
    String? displayName,
    String? idToken,
    bool isSignUp = false,
  }) async {
    final result = await ApiService.appleAuth(
      appleUserId: appleUserId,
      email: email,
      displayName: displayName,
      idToken: idToken,
      mode: isSignUp ? 'signup' : 'login',
    );
    if (result['success'] == true) {
      await _recordAuthAnalytics(result: result, method: 'apple');
      await completeLogin();

      final userMap = result['user'] is Map
          ? Map<String, dynamic>.from(result['user'])
          : <String, dynamic>{};
      final resolvedEmail = (email ?? userMap['email'] ?? '').toString();
      final resolvedName = (displayName ?? userMap['fullName'] ?? '')
          .toString();

      await ApiService.clearActiveBusinessId();
      await _storage?.clearUserSession();
      await _storage?.setPhoneNumber('');
      await DatabaseHelper().clearUserData();
      await _storage?.setEmail(resolvedEmail);

      final List<dynamic> rawBusinesses = result['businesses'] ?? [];
      final List<UserBusinessModel> parsedBusinesses = rawBusinesses
          .map(
            (b) =>
                UserBusinessModel.fromJson(Map<String, dynamic>.from(b as Map)),
          )
          .toList();

      final List<String> userBizNames = parsedBusinesses
          .map((b) => b.businessName)
          .where((n) => n.isNotEmpty)
          .toList();

      await _storage?.setBusinessesList(userBizNames);

      UserBusinessModel? firstBiz = parsedBusinesses.isNotEmpty
          ? parsedBusinesses.first
          : null;
      if (firstBiz != null) {
        await ApiService.saveActiveBusinessId(firstBiz.id);
        await _storage?.setBusinessName(firstBiz.businessName);
      } else {
        await ApiService.clearActiveBusinessId();
        await _storage?.setBusinessName('');
      }

      state = state.copyWith(
        email: resolvedEmail,
        phoneNumber: '',
        userName: resolvedName,
        createdBusinesses: userBizNames,
        userBusinesses: parsedBusinesses,
        clearActiveBusiness: firstBiz == null,
        activeBusiness: firstBiz,
        businessName: firstBiz?.businessName ?? '',
        selectedCompany: firstBiz?.businessName,
      );

      if (firstBiz != null) {
        await syncBusinessProfileFromBackend(firstBiz.id);
      }

      NotificationService.syncTokenWithBackend();
    }
    return result;
  }

  /// Phase 1 API Integration: Fetch User Businesses from Backend
  Future<bool> fetchUserBusinessesApi() async {
    final result = await ApiService.fetchMyBusinesses();
    if (result['success'] == true && result['businesses'] is List) {
      final List<dynamic> rawBusinesses = result['businesses'];
      final List<UserBusinessModel> parsedBusinesses = rawBusinesses
          .map(
            (b) =>
                UserBusinessModel.fromJson(Map<String, dynamic>.from(b as Map)),
          )
          .toList();

      final List<String> userBizNames = parsedBusinesses
          .map((b) => b.businessName)
          .where((n) => n.isNotEmpty)
          .toList();

      UserBusinessModel? activeBiz = state.activeBusiness;
      if (parsedBusinesses.isNotEmpty) {
        if (activeBiz != null) {
          final matched = parsedBusinesses.where((b) => b.id == activeBiz!.id);
          if (matched.isNotEmpty) {
            activeBiz = matched.first;
          } else {
            activeBiz = parsedBusinesses.first;
          }
        } else {
          activeBiz = parsedBusinesses.first;
        }
        await ApiService.saveActiveBusinessId(activeBiz.id);
        await _storage?.setBusinessName(activeBiz.businessName);
      } else {
        await _storage?.setBusinessName('');
        activeBiz = null;
      }

      await _storage?.setBusinessesList(userBizNames);
      state = state.copyWith(
        createdBusinesses: userBizNames,
        userBusinesses: parsedBusinesses,
        activeBusiness: activeBiz,
        businessName: activeBiz?.businessName ?? '',
        selectedCompany: activeBiz?.businessName,
      );
      return true;
    }
    return false;
  }

  Future<void> clearDeletedBusiness({
    required String businessId,
    required String businessName,
  }) async {
    await ApiService.clearActiveBusinessId();
    await _storage?.clearActiveBusinessData(businessName);
    await DatabaseHelper().clearUserData();

    final remainingBusinesses = state.userBusinesses
        .where((b) => b.id != businessId)
        .toList();
    final remainingNames = remainingBusinesses.isNotEmpty
        ? remainingBusinesses
              .map((b) => b.businessName)
              .where((n) => n.isNotEmpty)
              .toList()
        : state.createdBusinesses.where((n) => n != businessName).toList();

    state = state.copyWith(
      clearActiveBusiness: true,
      businessName: '',
      userBusinesses: remainingBusinesses,
      createdBusinesses: remainingNames,
      ownerName: '',
      gstNumber: '',
      phone2: '',
      website: '',
      address: '',
      city: '',
      pincode: '',
      description: '',
      hasLogo: false,
      hasSignature: false,
      clearBusinessImages: true,
    );
  }

  Future<void> updateBusinessInfo({
    String? name,
    String? businessName,
    String? email,
  }) async {
    final newName = name != null && name.isNotEmpty ? name : state.userName;
    final newBusiness = businessName != null && businessName.isNotEmpty
        ? businessName
        : state.businessName;
    final newEmail = email ?? state.email;

    if (newName.isNotEmpty) {
      await _storage?.setUserName(newName);
      await _storage?.setOwnerName(newName);
    }
    if (newBusiness.isNotEmpty) await _storage?.setBusinessName(newBusiness);
    if (newEmail.isNotEmpty) await _storage?.setEmail(newEmail);

    List<UserBusinessModel> updatedUserBusinesses = List.from(
      state.userBusinesses,
    );
    UserBusinessModel? createdBizModel;

    if (newBusiness.isNotEmpty) {
      try {
        final res = await ApiService.createBusiness({
          'businessName': newBusiness,
          'ownerName': newName,
          'email': newEmail,
          'phone1': state.phoneNumber,
          'businessType': state.businessType,
          'businessCategory': state.businessCategory,
          'state': state.state,
        });
        if (res['success'] == true && res['business'] is Map) {
          createdBizModel = UserBusinessModel.fromJson(
            Map<String, dynamic>.from(res['business'] as Map),
          );
          await ApiService.saveActiveBusinessId(createdBizModel.id);
          await DatabaseHelper().clearUserData();
          updatedUserBusinesses.insert(0, createdBizModel);
        }
      } catch (e) {
        debugPrint('Create Business API error: $e');
      }

      await _businessProfileRepository.saveBusinessProfile(
        BusinessProfileModel(
          businessName: newBusiness,
          ownerName: newName,
          gstNumber: '',
          email: newEmail,
          phone1: state.phoneNumber,
          phone2: '',
          website: '',
          address: '',
          city: '',
          pincode: '',
          description: '',
          booksStartDate: '',
          businessType: state.businessType,
          businessCategory: state.businessCategory,
          state: state.state,
          country: state.country,
          showGstOnCard: state.showGstOnCard,
          showBusinessTypeOnCard: state.showBusinessTypeOnCard,
          showCategoryOnCard: state.showCategoryOnCard,
          updatedAt: DateTime.now(),
        ),
      );
    }

    final updatedBusinesses = updatedUserBusinesses.isNotEmpty
        ? updatedUserBusinesses
              .map((b) => b.businessName)
              .where((n) => n.isNotEmpty)
              .toList()
        : (_storage?.businessesList ?? state.createdBusinesses);
    if (updatedBusinesses.isNotEmpty) {
      await _storage?.setBusinessesList(updatedBusinesses);
    }

    state = state.copyWith(
      userName: newName,
      ownerName: newName,
      businessName: newBusiness,
      email: newEmail,
      selectedCompany: newBusiness.isNotEmpty ? newBusiness : null,
      createdBusinesses: updatedBusinesses,
      userBusinesses: updatedUserBusinesses,
      activeBusiness: createdBizModel ?? state.activeBusiness,
      isLoggedIn: true,
    );
    await _storage?.setLoggedIn(true);
  }

  Future<void> saveFullBusinessProfile({
    required String businessName,
    required String ownerName,
    required String gstNumber,
    required String businessType,
    required String businessCategory,
    required String phone1,
    required String phone2,
    required String email,
    required String website,
    required String address,
    required String city,
    required String stateName,
    required String pincode,
    required String country,
    required String description,
    required String booksStartDate,
    bool? hasLogo,
    bool? hasSignature,
    String? logoImagePath,
    String? signatureImagePath,
    bool? showGstOnCard,
    bool? showBusinessTypeOnCard,
    bool? showCategoryOnCard,
    String? bankName,
    String? accountNumber,
    String? ifscCode,
    String? branchName,
    String? upiId,
    String? invoiceTheme,
    String? invoiceColorHex,
    String? invoiceTerms,
    bool? showUpiQr,
    String? logoUrl,
    String? signatureUrl,
  }) async {
    await _storage?.setBusinessName(businessName);
    await _storage?.setOwnerName(ownerName);
    await _storage?.setGstNumber(gstNumber);
    await _storage?.setBusinessType(businessType);
    await _storage?.setBusinessCategory(businessCategory);
    await _storage?.setPhoneNumber(phone1);
    await _storage?.setPhone2(phone2);
    await _storage?.setEmail(email);
    await _storage?.setWebsite(website);
    await _storage?.setAddress(address);
    await _storage?.setCity(city);
    await _storage?.setState(stateName);
    await _storage?.setPincode(pincode);
    await _storage?.setCountry(country);
    await _storage?.setDescription(description);
    await _storage?.setBooksStartDate(booksStartDate);
    if (hasLogo != null) await _storage?.setHasLogo(hasLogo);
    if (hasSignature != null) await _storage?.setHasSignature(hasSignature);

    if (logoImagePath != null) await _storage?.setLogoImagePath(logoImagePath);
    if (signatureImagePath != null)
      await _storage?.setSignatureImagePath(signatureImagePath);
    if (showGstOnCard != null) await _storage?.setShowGstOnCard(showGstOnCard);
    if (showBusinessTypeOnCard != null)
      await _storage?.setShowBusinessTypeOnCard(showBusinessTypeOnCard);
    if (showCategoryOnCard != null)
      await _storage?.setShowCategoryOnCard(showCategoryOnCard);

    // Picked images are uploaded when they are chosen. What is left here is an
    // image from before that worked, or one chosen before the business existed.
    final sendLogo = await _needsUpload('logo', logoImagePath);
    final sendSignature = await _needsUpload('signature', signatureImagePath);

    final profile = BusinessProfileModel(
      businessName: businessName,
      ownerName: ownerName,
      gstNumber: gstNumber,
      businessType: businessType,
      businessCategory: businessCategory,
      phone1: phone1,
      phone2: phone2,
      email: email,
      website: website,
      address: address,
      city: city,
      state: stateName,
      pincode: pincode,
      country: country,
      description: description,
      booksStartDate: booksStartDate,
      logoPath: logoImagePath,
      signaturePath: signatureImagePath,
      showGstOnCard: showGstOnCard ?? state.showGstOnCard,
      showBusinessTypeOnCard:
          showBusinessTypeOnCard ?? state.showBusinessTypeOnCard,
      showCategoryOnCard: showCategoryOnCard ?? state.showCategoryOnCard,
      updatedAt: DateTime.now(),
      bankName: bankName ?? state.bankName,
      accountNumber: accountNumber ?? state.accountNumber,
      ifscCode: ifscCode ?? state.ifscCode,
      branchName: branchName ?? state.branchName,
      upiId: upiId ?? state.upiId,
      invoiceTheme: invoiceTheme ?? state.invoiceTheme,
      invoiceColorHex: invoiceColorHex ?? state.invoiceColorHex,
      invoiceTerms: invoiceTerms ?? state.invoiceTerms,
      showUpiQr: showUpiQr ?? state.showUpiQr,
      logoUrl: logoUrl ?? state.logoUrl,
      signatureUrl: signatureUrl ?? state.signatureUrl,
    );

    await _businessProfileRepository.saveBusinessProfile(profile);

    // Sync Business Profile & Branding with Cloud Backend API (Phase 1 & Phase 8)
    final activeBizId =
        state.activeBusiness?.id ?? await ApiService.getActiveBusinessId();
    UserBusinessModel? syncedBiz;
    try {
      final res = await ApiService.createBusiness({
        if (activeBizId != null && activeBizId.isNotEmpty) 'id': activeBizId,
        'businessName': businessName,
        'ownerName': ownerName,
        'gstNumber': gstNumber,
        'businessType': businessType,
        'businessCategory': businessCategory,
        'phone1': phone1,
        'email': email,
        'address': address,
        'state': stateName,
      });
      if (res['success'] == true && res['business'] is Map) {
        syncedBiz = UserBusinessModel.fromJson(
          Map<String, dynamic>.from(res['business'] as Map),
        );
        await ApiService.saveActiveBusinessId(syncedBiz.id);
      }
    } catch (_) {}

    await ApiService.updateBusinessBranding(
      businessId: syncedBiz?.id ?? activeBizId,
      brandingData: {
        'businessName': businessName,
        'ownerName': ownerName,
        'gstNumber': gstNumber,
        'businessType': businessType,
        'businessCategory': businessCategory,
        'phone1': phone1,
        'phone2': phone2,
        'email': email,
        'website': website,
        'address': address,
        'city': city,
        'state': stateName,
        'pincode': pincode,
        'country': country,
        'description': description,
        'booksStartDate': booksStartDate,
        'bankName': bankName ?? state.bankName,
        'accountNumber': accountNumber ?? state.accountNumber,
        'ifscCode': ifscCode ?? state.ifscCode,
        'branchName': branchName ?? state.branchName,
        'upiId': upiId ?? state.upiId,
        'invoiceTheme': invoiceTheme ?? state.invoiceTheme,
        'invoiceColorHex': invoiceColorHex ?? state.invoiceColorHex,
        'invoiceTerms': invoiceTerms ?? state.invoiceTerms,
        'showUpiQr': showUpiQr ?? state.showUpiQr,
      },
    );

    List<UserBusinessModel> updatedUserBusinesses = List.from(
      state.userBusinesses,
    );
    if (syncedBiz != null) {
      final idx = updatedUserBusinesses.indexWhere(
        (b) => b.id == syncedBiz!.id,
      );
      if (idx >= 0) {
        updatedUserBusinesses[idx] = syncedBiz;
      } else {
        updatedUserBusinesses.insert(0, syncedBiz);
      }
    }

    final updatedBusinesses = updatedUserBusinesses.isNotEmpty
        ? updatedUserBusinesses
              .map((b) => b.businessName)
              .where((n) => n.isNotEmpty)
              .toList()
        : (_storage?.businessesList ?? state.createdBusinesses);
    if (updatedBusinesses.isNotEmpty) {
      await _storage?.setBusinessesList(updatedBusinesses);
    }

    state = state.copyWith(
      businessName: businessName,
      ownerName: ownerName,
      userName: ownerName.isNotEmpty ? ownerName : state.userName,
      gstNumber: gstNumber,
      businessType: businessType,
      businessCategory: businessCategory,
      phoneNumber: phone1,
      phone2: phone2,
      email: email,
      website: website,
      address: address,
      city: city,
      state: stateName,
      pincode: pincode,
      country: country,
      description: description,
      booksStartDate: booksStartDate,
      hasLogo: hasLogo ?? state.hasLogo,
      hasSignature: hasSignature ?? state.hasSignature,
      logoImagePath: logoImagePath ?? state.logoImagePath,
      signatureImagePath: signatureImagePath ?? state.signatureImagePath,
      showGstOnCard: showGstOnCard ?? state.showGstOnCard,
      showBusinessTypeOnCard:
          showBusinessTypeOnCard ?? state.showBusinessTypeOnCard,
      showCategoryOnCard: showCategoryOnCard ?? state.showCategoryOnCard,
      selectedCompany: businessName.isNotEmpty
          ? businessName
          : state.selectedCompany,
      createdBusinesses: updatedBusinesses,
      userBusinesses: updatedUserBusinesses,
      activeBusiness: syncedBiz ?? state.activeBusiness,
      bankName: bankName ?? state.bankName,
      accountNumber: accountNumber ?? state.accountNumber,
      ifscCode: ifscCode ?? state.ifscCode,
      branchName: branchName ?? state.branchName,
      upiId: upiId ?? state.upiId,
      invoiceTheme: invoiceTheme ?? state.invoiceTheme,
      invoiceColorHex: invoiceColorHex ?? state.invoiceColorHex,
      invoiceTerms: invoiceTerms ?? state.invoiceTerms,
      showUpiQr: showUpiQr ?? state.showUpiQr,
      logoUrl: logoUrl ?? state.logoUrl,
      signatureUrl: signatureUrl ?? state.signatureUrl,
    );

    try {
      if (sendLogo) await uploadLogoToBackend(logoImagePath!);
      if (sendSignature) await uploadSignatureToBackend(signatureImagePath!);
    } on UploadException catch (e) {
      debugPrint('Logo or signature not uploaded: $e');
    }
  }

  static const _keyUnsentImages = 'business_images_without_business';

  /// Whether the server has never been given this logo or signature.
  Future<bool> _needsUpload(String kind, String? path) async {
    if (path == null || path.isEmpty || !File(path).existsSync()) return false;
    final prefs = await SharedPreferences.getInstance();
    final unsent = prefs.getStringList(_keyUnsentImages) ?? const [];
    return !path.endsWith('.img') || unsent.contains(kind);
  }

  Future<void> _setUnsent(String kind, bool unsent) async {
    final prefs = await SharedPreferences.getInstance();
    final kinds = {...?prefs.getStringList(_keyUnsentImages)};
    unsent ? kinds.add(kind) : kinds.remove(kind);
    await prefs.setStringList(_keyUnsentImages, kinds.toList());
  }

  Future<UploadResult> _uploadBusinessImage(String kind, String path) async {
    final bizId =
        state.activeBusiness?.id ?? await ApiService.getActiveBusinessId();
    if (bizId == null || bizId.isEmpty) {
      await _setUnsent(kind, true);
      return UploadResult.waiting;
    }
    await _setUnsent(kind, false);
    return FileUploadService.upload(
      owner: FileOwner.business,
      id: bizId,
      kind: kind,
      path: path,
      businessId: bizId,
    );
  }

  /// Compresses, shows and uploads the signature. Throws an [UploadException]
  /// if the image cannot be used.
  Future<UploadResult> uploadSignatureToBackend(String filePath) async {
    final path = await FileUploadService.storePhoto(
      filePath,
      ImageRules.logo,
    );
    await _storage?.setSignatureImagePath(path);
    await _storage?.setHasSignature(true);
    state = state.copyWith(
      signatureImagePath: path,
      hasSignature: true,
      signatureUrl: await FileUploadService.dataUriOf(path),
    );
    return _uploadBusinessImage('signature', path);
  }

  /// Compresses, shows and uploads the logo. Throws an [UploadException] if
  /// the image cannot be used.
  Future<UploadResult> uploadLogoToBackend(String filePath) async {
    final path = await FileUploadService.storePhoto(
      filePath,
      ImageRules.logo,
    );
    await _storage?.setLogoImagePath(path);
    await _storage?.setHasLogo(true);
    state = state.copyWith(
      logoImagePath: path,
      hasLogo: true,
      logoUrl: await FileUploadService.dataUriOf(path),
    );
    return _uploadBusinessImage('logo', path);
  }

  /// This phone's copy of a server logo or signature. Keeps [local] while a
  /// newer one is waiting to upload, or if the server has none.
  Future<String?> _localBusinessImage(
    String kind,
    String bizId,
    String? remote,
    String? local,
  ) async {
    if (await FileUploadService.isWaiting(FileOwner.business, bizId, kind)) {
      return local;
    }
    return await FileUploadService.storeDataUri(remote) ?? local;
  }

  Future<void> syncBusinessProfileFromBackend([String? businessId]) async {
    final targetBizId =
        businessId ??
        state.activeBusiness?.id ??
        await ApiService.getActiveBusinessId();
    if (targetBizId == null || targetBizId.isEmpty) return;

    final res = await ApiService.getBusinessProfile(businessId: targetBizId);
    if (res['success'] != true || res['business'] is! Map) return;

    final b = Map<String, dynamic>.from(res['business'] as Map);
    final bName = (b['businessName'] ?? '').toString();
    final oName = (b['ownerName'] ?? '').toString();
    final gst = (b['gstNumber'] ?? '').toString();
    final bType = (b['businessType'] ?? '').toString().isNotEmpty
        ? b['businessType'].toString()
        : state.businessType;
    final bCat = (b['businessCategory'] ?? '').toString().isNotEmpty
        ? b['businessCategory'].toString()
        : state.businessCategory;
    final phone1 = (b['phone1'] ?? '').toString();
    final phone2 = (b['phone2'] ?? '').toString();
    final email = (b['email'] ?? '').toString();
    final website = (b['website'] ?? '').toString();
    final address = (b['address'] ?? '').toString();
    final city = (b['city'] ?? '').toString();
    final stateName = (b['state'] ?? '').toString().isNotEmpty
        ? b['state'].toString()
        : state.state;
    final pincode = (b['pincode'] ?? '').toString();
    final country = (b['country'] ?? '').toString().isNotEmpty
        ? b['country'].toString()
        : state.country;
    final description = (b['description'] ?? '').toString();
    final booksStartDate = (b['booksStartDate'] ?? '').toString();
    final bankName = (b['bankName'] ?? '').toString();
    final accountNumber = (b['accountNumber'] ?? '').toString();
    final ifscCode = (b['ifscCode'] ?? '').toString();
    final branchName = (b['branchName'] ?? '').toString();
    final upiId = (b['upiId'] ?? '').toString();
    final invoiceTheme = (b['invoiceTheme'] ?? '').toString().isNotEmpty
        ? b['invoiceTheme'].toString()
        : 'classic_blue';
    final invoiceColorHex = (b['invoiceColorHex'] ?? '').toString().isNotEmpty
        ? b['invoiceColorHex'].toString()
        : '#4338CA';
    final invoiceTerms = (b['invoiceTerms'] ?? '').toString();
    final showUpiQr = b['showUpiQr'] == true || b['showUpiQr'] == 1;
    final remoteLogoUrl = b['logoUrl']?.toString();
    final remoteSigUrl = b['signatureUrl']?.toString();

    final localLogoPath = await _localBusinessImage(
      'logo',
      targetBizId,
      remoteLogoUrl,
      state.logoImagePath,
    );
    final localSigPath = await _localBusinessImage(
      'signature',
      targetBizId,
      remoteSigUrl,
      state.signatureImagePath,
    );

    final hasLogo =
        (localLogoPath != null && File(localLogoPath).existsSync()) ||
        (remoteLogoUrl != null && remoteLogoUrl.isNotEmpty);
    final hasSig =
        (localSigPath != null && File(localSigPath).existsSync()) ||
        (remoteSigUrl != null && remoteSigUrl.isNotEmpty);

    if (bName.isNotEmpty) await _storage?.setBusinessName(bName);
    await _storage?.setOwnerName(oName);
    if (oName.isNotEmpty) await _storage?.setUserName(oName);
    await _storage?.setGstNumber(gst);
    await _storage?.setBusinessType(bType);
    await _storage?.setBusinessCategory(bCat);
    await _storage?.setPhone2(phone2);
    if (email.isNotEmpty) await _storage?.setEmail(email);
    await _storage?.setWebsite(website);
    await _storage?.setAddress(address);
    await _storage?.setCity(city);
    await _storage?.setState(stateName);
    await _storage?.setPincode(pincode);
    await _storage?.setCountry(country);
    await _storage?.setDescription(description);
    if (booksStartDate.isNotEmpty) {
      await _storage?.setBooksStartDate(booksStartDate);
    }
    await _storage?.setHasLogo(hasLogo);
    await _storage?.setHasSignature(hasSig);
    if (localLogoPath != null) await _storage?.setLogoImagePath(localLogoPath);
    if (localSigPath != null)
      await _storage?.setSignatureImagePath(localSigPath);

    final profile = BusinessProfileModel(
      businessName: bName,
      ownerName: oName,
      gstNumber: gst,
      businessType: bType,
      businessCategory: bCat,
      phone1: phone1,
      phone2: phone2,
      email: email,
      website: website,
      address: address,
      city: city,
      state: stateName,
      pincode: pincode,
      country: country,
      description: description,
      booksStartDate: booksStartDate,
      logoPath: localLogoPath,
      signaturePath: localSigPath,
      showGstOnCard: state.showGstOnCard,
      showBusinessTypeOnCard: state.showBusinessTypeOnCard,
      showCategoryOnCard: state.showCategoryOnCard,
      updatedAt: DateTime.now(),
      bankName: bankName,
      accountNumber: accountNumber,
      ifscCode: ifscCode,
      branchName: branchName,
      upiId: upiId,
      invoiceTheme: invoiceTheme,
      invoiceColorHex: invoiceColorHex,
      invoiceTerms: invoiceTerms,
      showUpiQr: showUpiQr,
      logoUrl: remoteLogoUrl,
      signatureUrl: remoteSigUrl,
    );
    await _businessProfileRepository.saveBusinessProfile(profile);

    state = state.copyWith(
      businessName: bName.isNotEmpty ? bName : state.businessName,
      ownerName: oName,
      userName: oName.isNotEmpty ? oName : state.userName,
      gstNumber: gst,
      businessType: bType,
      businessCategory: bCat,
      phoneNumber: phone1.isNotEmpty ? phone1 : state.phoneNumber,
      phone2: phone2,
      email: email.isNotEmpty ? email : state.email,
      website: website,
      address: address,
      city: city,
      state: stateName,
      pincode: pincode,
      country: country,
      description: description,
      booksStartDate: booksStartDate,
      hasLogo: hasLogo,
      hasSignature: hasSig,
      logoImagePath: localLogoPath ?? state.logoImagePath,
      signatureImagePath: localSigPath ?? state.signatureImagePath,
      bankName: bankName,
      accountNumber: accountNumber,
      ifscCode: ifscCode,
      branchName: branchName,
      upiId: upiId,
      invoiceTheme: invoiceTheme,
      invoiceColorHex: invoiceColorHex,
      invoiceTerms: invoiceTerms,
      showUpiQr: showUpiQr,
      logoUrl: remoteLogoUrl ?? state.logoUrl,
      signatureUrl: remoteSigUrl ?? state.signatureUrl,
    );
  }

  void toggleLogo(bool value) async {
    await _storage?.setHasLogo(value);
    state = state.copyWith(hasLogo: value);
  }

  void toggleSignature(bool value) async {
    await _storage?.setHasSignature(value);
    state = state.copyWith(hasSignature: value);
  }

  void startOtpTimer() {
    _timer?.cancel();
    state = state.copyWith(resendCountdown: 28, isTimerRunning: true);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (state.resendCountdown > 0) {
        state = state.copyWith(resendCountdown: state.resendCountdown - 1);
      } else {
        _timer?.cancel();
        state = state.copyWith(isTimerRunning: false);
      }
    });
  }

  Future<void> selectCompany(
    String companyName, [
    UserBusinessModel? business,
  ]) async {
    UserBusinessModel? target = business;
    if (target == null && state.userBusinesses.isNotEmpty) {
      try {
        target = state.userBusinesses.firstWhere(
          (b) => b.businessName == companyName,
        );
      } catch (_) {
        target = null;
      }
    }

    final previousBizId = await ApiService.getActiveBusinessId();
    final isSwitchingBusiness = target != null && target.id != previousBizId;

    if (target != null) {
      await ApiService.saveActiveBusinessId(target.id);
    }

    if (isSwitchingBusiness) {
      await _storage?.clearActiveBusinessData(state.businessName);
      await DatabaseHelper().clearUserData();
    }

    await _storage?.setBusinessName(companyName);
    if (isSwitchingBusiness && target.ownerName.isNotEmpty) {
      await _storage?.setUserName(target.ownerName);
      await _storage?.setOwnerName(target.ownerName);
    }
    state = state.copyWith(
      selectedCompany: companyName,
      businessName: companyName,
      activeBusiness: target ?? state.activeBusiness,
      isLoggedIn: true,
      userName: isSwitchingBusiness && target.ownerName.isNotEmpty
          ? target.ownerName
          : state.userName,
      ownerName: isSwitchingBusiness
          ? (target.ownerName.isNotEmpty ? target.ownerName : '')
          : state.ownerName,
      gstNumber: isSwitchingBusiness ? target.gstNumber : state.gstNumber,
      phone2: isSwitchingBusiness ? '' : state.phone2,
      website: isSwitchingBusiness ? '' : state.website,
      address: isSwitchingBusiness ? target.address : state.address,
      city: isSwitchingBusiness ? '' : state.city,
      pincode: isSwitchingBusiness ? '' : state.pincode,
      description: isSwitchingBusiness ? '' : state.description,
      hasLogo: isSwitchingBusiness ? false : state.hasLogo,
      hasSignature: isSwitchingBusiness ? false : state.hasSignature,
      clearBusinessImages: isSwitchingBusiness,
      bankName: isSwitchingBusiness ? '' : state.bankName,
      accountNumber: isSwitchingBusiness ? '' : state.accountNumber,
      ifscCode: isSwitchingBusiness ? '' : state.ifscCode,
      branchName: isSwitchingBusiness ? '' : state.branchName,
      upiId: isSwitchingBusiness ? '' : state.upiId,
      invoiceTerms: isSwitchingBusiness ? '' : state.invoiceTerms,
    );
    await _storage?.setLoggedIn(true);
    await syncBusinessProfileFromBackend(target?.id);
  }

  Future<void> logout() async {
    await ApiService.logoutBackend();
    await _clearLocalSessionOnLogout();
  }

  Future<Map<String, dynamic>> deleteAccountApi() async {
    final res = await ApiService.deleteAccount();
    if (res['success'] == true) {
      await _clearLocalSessionOnLogout();
    }
    return res;
  }

  Future<void> _clearLocalSessionOnLogout() async {
    await ApiService.clearToken();
    await ApiService.clearActiveBusinessId();
    await _storage?.clearActiveBusinessData(state.businessName);
    await _storage?.clearUserSession();
    await _storage?.setPhoneNumber('');
    await DatabaseHelper().clearUserData();
    await _storage?.setLoggedIn(false);
    await AnalyticsService.setUserId(null);
    state = state.copyWith(
      isLoggedIn: false,
      clearActiveBusiness: true,
      phoneNumber: '',
      userName: '',
      email: '',
      userBusinesses: const [],
      createdBusinesses: const [],
      businessName: '',
      ownerName: '',
      gstNumber: '',
      phone2: '',
      website: '',
      address: '',
      city: '',
      pincode: '',
      description: '',
      hasLogo: false,
      hasSignature: false,
      clearBusinessImages: true,
      bankName: '',
      accountNumber: '',
      ifscCode: '',
      branchName: '',
      upiId: '',
      invoiceTerms: '',
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  return AuthNotifier();
});
