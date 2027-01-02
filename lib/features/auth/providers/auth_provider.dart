import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import '../../../core/database/database_helper.dart';
import '../../../core/models/user_business_model.dart';
import '../../../core/services/api_service.dart';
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
      logoImagePath: logoImagePath ?? this.logoImagePath,
      signatureImagePath: signatureImagePath ?? this.signatureImagePath,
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
      logoUrl: logoUrl ?? this.logoUrl,
      signatureUrl: signatureUrl ?? this.signatureUrl,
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
  Future<void> fetchUserBusinessesApi() async {
    final result = await ApiService.fetchMyBusinesses();
    if (result['success'] == true && result['businesses'] != null) {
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
    }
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
      logoImagePath: null,
      signatureImagePath: null,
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

    String? resolvedLogoUrl = logoUrl ?? state.logoUrl;
    if (logoImagePath != null && logoImagePath.isNotEmpty) {
      final encodedLogo = await _encodeFileToDataUri(logoImagePath);
      if (encodedLogo != null) {
        resolvedLogoUrl = encodedLogo;
        await ApiService.uploadBusinessLogo(logoData: encodedLogo);
      }
    }

    String? resolvedSignatureUrl = signatureUrl ?? state.signatureUrl;
    if (signatureImagePath != null && signatureImagePath.isNotEmpty) {
      final encodedSig = await _encodeFileToDataUri(signatureImagePath);
      if (encodedSig != null) {
        resolvedSignatureUrl = encodedSig;
        await ApiService.uploadBusinessSignature(signatureData: encodedSig);
      }
    }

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
      logoUrl: resolvedLogoUrl,
      signatureUrl: resolvedSignatureUrl,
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
        if (resolvedLogoUrl != null && resolvedLogoUrl.isNotEmpty)
          'logoUrl': resolvedLogoUrl,
        if (resolvedSignatureUrl != null && resolvedSignatureUrl.isNotEmpty)
          'signatureUrl': resolvedSignatureUrl,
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
      logoUrl: resolvedLogoUrl,
      signatureUrl: resolvedSignatureUrl,
    );
  }

  Future<String?> _encodeFileToDataUri(String? filePath) async {
    if (filePath == null || filePath.isEmpty) return null;
    try {
      final file = File(filePath);
      if (!file.existsSync()) return null;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) return null;
      final lower = filePath.toLowerCase();
      final mime = (lower.endsWith('.jpg') || lower.endsWith('.jpeg'))
          ? 'image/jpeg'
          : 'image/png';
      return 'data:$mime;base64,${base64Encode(bytes)}';
    } catch (_) {
      return null;
    }
  }

  Future<String?> _materializeDataUriToFile(
    String? dataUri,
    String fileName,
  ) async {
    if (dataUri == null || !dataUri.startsWith('data:image')) return null;
    try {
      final commaIndex = dataUri.indexOf(',');
      if (commaIndex < 0) return null;
      final base64Part = dataUri.substring(commaIndex + 1);
      final bytes = base64Decode(base64Part);
      if (bytes.isEmpty) return null;
      final dir = await getApplicationDocumentsDirectory();
      final outFile = File('${dir.path}/$fileName');
      await outFile.writeAsBytes(bytes, flush: true);
      return outFile.path;
    } catch (_) {
      return null;
    }
  }

  Future<bool> uploadSignatureToBackend(String filePath) async {
    await _storage?.setSignatureImagePath(filePath);
    await _storage?.setHasSignature(true);

    final encoded = await _encodeFileToDataUri(filePath);
    state = state.copyWith(
      signatureImagePath: filePath,
      hasSignature: true,
      signatureUrl: encoded ?? state.signatureUrl,
    );

    if (encoded == null) return false;
    final res = await ApiService.uploadBusinessSignature(
      signatureData: encoded,
    );
    return res['success'] == true;
  }

  Future<bool> uploadLogoToBackend(String filePath) async {
    await _storage?.setLogoImagePath(filePath);
    await _storage?.setHasLogo(true);

    final encoded = await _encodeFileToDataUri(filePath);
    state = state.copyWith(
      logoImagePath: filePath,
      hasLogo: true,
      logoUrl: encoded ?? state.logoUrl,
    );

    if (encoded == null) return false;
    final res = await ApiService.uploadBusinessLogo(logoData: encoded);
    return res['success'] == true;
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

    String? localLogoPath = state.logoImagePath;
    if ((localLogoPath == null || !File(localLogoPath).existsSync()) &&
        remoteLogoUrl != null &&
        remoteLogoUrl.isNotEmpty) {
      localLogoPath = await _materializeDataUriToFile(
        remoteLogoUrl,
        'business_logo_$targetBizId.png',
      );
    }

    String? localSigPath = state.signatureImagePath;
    if ((localSigPath == null || !File(localSigPath).existsSync()) &&
        remoteSigUrl != null &&
        remoteSigUrl.isNotEmpty) {
      localSigPath = await _materializeDataUriToFile(
        remoteSigUrl,
        'business_signature_$targetBizId.png',
      );
    }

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
      logoImagePath: isSwitchingBusiness ? null : state.logoImagePath,
      signatureImagePath: isSwitchingBusiness ? null : state.signatureImagePath,
      bankName: isSwitchingBusiness ? '' : state.bankName,
      accountNumber: isSwitchingBusiness ? '' : state.accountNumber,
      ifscCode: isSwitchingBusiness ? '' : state.ifscCode,
      branchName: isSwitchingBusiness ? '' : state.branchName,
      upiId: isSwitchingBusiness ? '' : state.upiId,
      invoiceTerms: isSwitchingBusiness ? '' : state.invoiceTerms,
      logoUrl: isSwitchingBusiness ? null : state.logoUrl,
      signatureUrl: isSwitchingBusiness ? null : state.signatureUrl,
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
      logoImagePath: null,
      signatureImagePath: null,
      bankName: '',
      accountNumber: '',
      ifscCode: '',
      branchName: '',
      upiId: '',
      invoiceTerms: '',
      logoUrl: null,
      signatureUrl: null,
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
