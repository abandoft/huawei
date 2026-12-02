import 'package:ohos/ohos.dart';
import 'package:ohos/api/hms_core_authentication.dart' as auth;
import 'package:ohos/api/hms_core_account_extendservice.dart' as security_sdk;
import 'package:ohos/api/hms_core_account_realname.dart' as face_sdk;
import 'account_events.dart';
import 'errors.dart';
import 'models.dart';
import 'quick_login.dart';
import 'transport.dart';

/// Access to HUAWEI ID sign-in, account security and user-selected account data.
///
/// Call [getCapabilities] before offering an Account Kit feature on this device.
/// Only one account interaction can use the native UI at a time. A competing
/// request reports [HuaweiErrorKind.busy]. If the UIAbility detaches during a
/// request, the operation reports [HuaweiErrorKind.detached].
class HuaweiAccountKit {
  /// Creates the service handles. Device support is checked when a service is used.
  HuaweiAccountKit();

  /// Signs users in and manages the access they grant to this app.
  final authentication = HuaweiAuthentication();

  /// Opens account settings and starts additional identity checks.
  final security = HuaweiAccountSecurity();

  /// Lets the user select a saved shipping address.
  final shippingAddress = HuaweiShippingAddressService();

  /// Lets the user select billing details for an invoice.
  final invoiceAssistant = HuaweiInvoiceService();

  /// Reads minors mode settings and opens the system controls for changing them.
  final minorsProtection = HuaweiMinorsProtection();

  /// Broadcasts system notifications about sign-in, sign-out and minors mode.
  ///
  /// Refresh cached state when a notification arrives or the app resumes.
  Stream<HuaweiAccountChange> get changes => accountChanges;

  /// Returns the device API level and the Account Kit services it supports.
  ///
  /// On a platform without the HarmonyOS bridge, all capability flags are false.
  Future<HuaweiCapabilities> getCapabilities() async {
    try {
      return await accountErrors('capabilities', () async {
        final version = await basicServicesKit.deviceInfo.sdkApiVersion;
        final flags = <String, Object?>{'apiVersion': version.toInt()};
        for (final entry in const {
          'authentication': authCapability,
          'loginComponents': loginCapability,
          'extendService': securityCapability,
          'realName': faceCapability,
          'shippingAddress': addressCapability,
          'minorsProtection': minorsCapability,
          'invoiceAssistant': invoiceCapability,
        }.entries) {
          flags[entry.key] = version >= 12 && await ohosCanIUse(entry.value);
        }
        return HuaweiCapabilities.fromMap(flags);
      });
    } on HuaweiException catch (error) {
      if (error.kind == HuaweiErrorKind.unsupported) {
        return const HuaweiCapabilities.unavailable();
      }
      rethrow;
    }
  }
}

/// Signs in a HUAWEI ID and manages its authorization for this app.
class HuaweiAuthentication {
  /// Creates a sign-in and authorization service.
  HuaweiAuthentication();

  /// Opens the one-tap phone sign-in panel and returns a credential on success.
  ///
  /// The panel displays a nonblank [appName] and links to [termsUri] and [privacyUri].
  /// Both links must be absolute HTTPS URLs without embedded credentials.
  /// Send the returned authorization code to your server for exchange.
  /// Closing the panel or choosing another sign-in method yields
  /// [HuaweiErrorKind.canceled].
  Future<HuaweiCredential> quickLogin({
    required String appName,
    required Uri termsUri,
    required Uri privacyUri,
  }) async {
    requiredValue(appName, 'appName');
    for (final uri in [termsUri, privacyUri]) {
      if (uri.scheme != 'https' ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty) {
        throw ArgumentError('协议地址必须为 HTTPS');
      }
    }
    return accountOperation(
      'quickLogin',
      loginCapability,
      () => showQuickLogin(appName, termsUri, privacyUri),
    );
  }

  /// Signs in with HUAWEI ID and returns the credential, request state and nonce.
  ///
  /// Set [forceLogin] to false to try silent sign-in. If no account is signed in,
  /// the request fails with [HuaweiErrorKind.notSignedIn]. The response must
  /// match [state]. Supply a [nonce] from your server so it can verify the ID
  /// token signed with [algorithm]. Omitted state and nonce are generated.
  /// When supplied, each must contain 1–255 ASCII letters, digits or any of
  /// `:`, `/`, `.`, `-` and `_`.
  Future<HuaweiAuthResult> login({
    bool forceLogin = true,
    String? state,
    String? nonce,
    HuaweiTokenAlgorithm algorithm = HuaweiTokenAlgorithm.ps256,
  }) => _request('login', state, nonce, (provider, s, n) async {
    final request = await provider.createLoginWithHuaweiIDRequest();
    await request.setForceLogin(forceLogin);
    await request.setState(s);
    await request.setNonce(n);
    await request.setIdTokenSignAlgorithm(algorithm.index + 1);
    return request.asAuthenticationRequest;
  });

  /// Requests the specified [scopes] and [permissions] for the signed-in account.
  ///
  /// For example, request the `phone` scope and `serviceauthcode` permission
  /// to obtain a code your server can exchange. Each entry must be nonblank.
  /// Set [forceAuthorization] to false to try silent authorization. Supplying
  /// [supportAtomicService] requires HarmonyOS API 19 or later.
  ///
  /// As with [login], [state] associates the response with the request,
  /// [nonce] lets your server verify the ID token, and [algorithm] selects
  /// the requested signature algorithm.
  Future<HuaweiAuthResult> authorize({
    required List<String> scopes,
    List<String> permissions = const [],
    bool forceAuthorization = true,
    bool? supportAtomicService,
    String? state,
    String? nonce,
    HuaweiTokenAlgorithm algorithm = HuaweiTokenAlgorithm.ps256,
  }) {
    if ([...scopes, ...permissions].any((s) => s.trim().isEmpty)) {
      throw ArgumentError('scopes/permissions 不得包含空值');
    }
    final requestedScopes = List.of(scopes),
        requestedPermissions = List.of(permissions);
    return _request('authorize', state, nonce, (provider, s, n) async {
      final request = await provider.createAuthorizationWithHuaweiIDRequest();
      await request.setScopes(requestedScopes);
      await request.setPermissions(requestedPermissions);
      await request.setForceAuthorization(forceAuthorization);
      await request.setState(s);
      await request.setNonce(n);
      await request.setIdTokenSignAlgorithm(algorithm.index + 1);
      if (supportAtomicService != null) {
        await request.setSupportAtomicService(supportAtomicService);
      }
      return request.asAuthenticationRequest;
    }, minimum: supportAtomicService == null ? 12 : 19);
  }

  Future<HuaweiAuthResult> _request(
    String operation,
    String? state,
    String? nonce,
    Future<auth.OhosAuthenticationRequest> Function(
      auth.OhosHuaweiIDProvider,
      String,
      String,
    )
    create, {
    int minimum = 12,
  }) async {
    final s = challenge(state, 'state'), n = challenge(nonce, 'nonce');
    return accountOperation(operation, authCapability, () async {
      final result = await executeAccountRequest(
        (provider) => create(provider, s, n),
      );
      checkState(result, s, operation);
      final credential = HuaweiCredential.fromMap(
        result['data'] as Map<String, Object?>,
      );
      if ([
        credential.authorizationCode,
        credential.idToken,
        credential.openId,
      ].every((v) => v == null || v.isEmpty)) {
        throw HuaweiException(HuaweiErrorKind.invalidResponse, operation);
      }
      return HuaweiAuthResult(credential: credential, state: s, nonce: n);
    }, minimum: minimum);
  }

  /// Revokes the current HUAWEI ID's authorization for this app.
  ///
  /// The response must match [state], which is generated when omitted.
  /// Manage the app's own server session separately when signing a user out.
  Future<void> cancelAuthorization({String? state}) async {
    final s = challenge(state, 'state');
    return accountOperation('cancelAuthorization', authCapability, () async {
      final result = await executeAccountRequest((provider) async {
        final request = await provider.createCancelAuthorizationRequest();
        await request.setState(s);
        return request.asAuthenticationRequest;
      });
      checkState(result, s, 'cancelAuthorization');
    });
  }

  /// Checks the sign-in and authorization state of [id] without opening a page.
  ///
  /// [idType] identifies the kind of account identifier held by the app.
  Future<HuaweiAccountState> getState({
    required HuaweiIdType idType,
    required String id,
  }) {
    final request = auth.OhosStateRequest.options(
      idType: idType.index + 1,
      idValue: requiredValue(id, 'id'),
    );
    return accountOperation('getState', authCapability, () async {
      final provider = await accountKit.authentication.HuaweiIDProvider
          .construct();
      try {
        final result = await provider.getHuaweiIDState(request);
        try {
          return _enumValue(
            HuaweiAccountState.values,
            await result.state,
            'getState',
          );
        } finally {
          await result.$dispose();
        }
      } finally {
        await provider.$dispose();
      }
    }, interactive: false);
  }

  /// Compares [mobileNumber] with the numbers linked to the account and device.
  ///
  /// Pass an account identifier in [id] and its kind in [idType]. The result
  /// distinguishes a device mismatch from a HUAWEI ID mismatch.
  Future<HuaweiPhoneConsistency> checkPhoneConsistency({
    required HuaweiIdType idType,
    required String id,
    required String mobileNumber,
  }) {
    final request = auth.OhosConsistencyRequest.options(
      idType: idType.index + 1,
      idValue: requiredValue(id, 'id'),
      mobileNumber: requiredValue(mobileNumber, 'mobileNumber'),
    );
    return accountOperation('checkPhoneConsistency', authCapability, () async {
      final provider = await accountKit.authentication.HuaweiIDProvider
          .construct();
      try {
        final result = await provider.getMobileNumberConsistency(request);
        try {
          return _enumValue(
            HuaweiPhoneConsistency.values,
            await result.state,
            'checkPhoneConsistency',
          );
        } finally {
          await result.$dispose();
        }
      } finally {
        await provider.$dispose();
      }
    }, interactive: false);
  }
}

T _enumValue<T extends Enum>(List<T> values, num index, String operation) {
  if (index is! int || index < 0 || index >= values.length) {
    throw HuaweiException(HuaweiErrorKind.invalidResponse, operation);
  }
  return values[index];
}

/// Opens account settings and requests verification for sensitive actions.
class HuaweiAccountSecurity {
  /// Creates a service for HUAWEI ID settings and verification.
  HuaweiAccountSecurity();

  /// Opens the system account center for the current HUAWEI ID.
  Future<void> openAccountCenter() => accountOperation(
    'openAccountCenter',
    securityCapability,
    () => accountKit.extendService.startAccountCenter(
      ohosAbilityContext.asContext,
    ),
  );

  /// Requests secondary verification for [id] in the scenario [sceneId].
  ///
  /// Supply its [idType], the [riskLevel] for this action and a nonblank
  /// server-generated [nonce] of up to 64 characters. Send the returned token
  /// to your server for verification before completing the action.
  Future<HuaweiVerificationToken> verifyAccount({
    required HuaweiIdType idType,
    required String id,
    required String sceneId,
    required HuaweiRiskLevel riskLevel,
    required String nonce,
  }) async {
    final request = security_sdk.OhosVerifyRequest.options(
      idType: idType.index + 1,
      idValue: requiredValue(id, 'id'),
      sceneId: requiredValue(sceneId, 'sceneId'),
      riskLevel: riskLevel.index + 1,
      nonce: verificationNonce(nonce),
    );
    return accountOperation('verifyAccount', securityCapability, () async {
      final data = await accountRecord(
        await accountKit.extendService.verifyAccount(
          ohosAbilityContext.asContext,
          request,
        ),
      );
      return _token(data['verifyToken'], 'verifyAccount');
    });
  }

  /// Starts facial identity verification with a server-issued [verificationToken].
  ///
  /// The response must match [state], which is generated when omitted. Send
  /// the returned token to your server to obtain the verification result.
  Future<HuaweiVerificationToken> verifyFace({
    required String verificationToken,
    String? state,
  }) async {
    final s = challenge(state, 'state');
    final request = face_sdk.OhosFacialRecognitionVerificationRequest.options(
      verificationToken: requiredValue(verificationToken, 'verificationToken'),
      state: s,
    );
    return accountOperation('verifyFace', faceCapability, () async {
      final data = await accountRecord(
        await accountKit.realName.startFacialRecognitionVerification(
          ohosAbilityContext.asContext,
          request,
        ),
      );
      checkState(data, s, 'verifyFace');
      return _token(data['facialRecognitionVerificationToken'], 'verifyFace');
    });
  }

  HuaweiVerificationToken _token(Object? value, String op) {
    if (value is! String || value.isEmpty) {
      throw HuaweiException(HuaweiErrorKind.invalidResponse, op);
    }
    return HuaweiVerificationToken(value);
  }
}

/// Provides access to the HUAWEI ID shipping address picker.
class HuaweiShippingAddressService {
  /// Creates a service for choosing a shipping address.
  HuaweiShippingAddressService();

  /// Opens the system picker and returns the address selected by the user.
  Future<HuaweiShippingAddress> chooseAddress() => accountOperation(
    'chooseAddress',
    addressCapability,
    () async => HuaweiShippingAddress.fromMap(
      await accountRecord(
        await accountKit.shippingAddress.chooseAddress(
          ohosAbilityContext.asContext,
        ),
      ),
    ),
  );
}

/// Provides access to the system invoice title picker.
class HuaweiInvoiceService {
  /// Creates a service for choosing invoice details.
  HuaweiInvoiceService();

  /// Opens the system picker and returns the selected recipient's billing details.
  Future<HuaweiInvoiceTitle> selectTitle() => accountOperation(
    'selectInvoiceTitle',
    invoiceCapability,
    () async => HuaweiInvoiceTitle.fromMap(
      await accountRecord(
        await accountKit.invoiceAssistant.selectInvoiceTitle(
          ohosAbilityContext.asContext,
        ),
      ),
    ),
  );
}

/// Reads minors mode settings and requests changes through system UI.
class HuaweiMinorsProtection {
  /// Creates a service for working with minors mode on the current device.
  HuaweiMinorsProtection();

  /// Returns whether this device supports minors mode.
  Future<bool> isSupported() => accountOperation(
    'supportMinorsMode',
    minorsCapability,
    accountKit.minorsProtection.supportMinorsMode,
    interactive: false,
  );

  /// Reads the current mode and the age group supplied by the system.
  Future<HuaweiMinorsProtectionInfo> getInfo() => accountOperation(
    'getMinorsInfo',
    minorsCapability,
    () async => HuaweiMinorsProtectionInfo.fromMap(
      await accountRecord(
        await accountKit.minorsProtection.getMinorsProtectionInfo(),
      ),
    ),
    interactive: false,
  );

  /// Reads the same settings as [getInfo] using the synchronous native getter.
  ///
  /// The Dart call returns a [Future] because it crosses the platform bridge.
  Future<HuaweiMinorsProtectionInfo> getInfoFromNativeSync() =>
      accountOperation(
        'getMinorsInfoSync',
        minorsCapability,
        () async => HuaweiMinorsProtectionInfo.fromMap(
          await accountRecord(
            await accountKit.minorsProtection.getMinorsProtectionInfoSync(),
          ),
        ),
        interactive: false,
      );

  /// Opens the system credential check and returns whether verification succeeded.
  Future<bool> verifyCredential() => accountOperation(
    'verifyMinorsCredential',
    minorsCapability,
    () => accountKit.minorsProtection.verifyMinorsProtectionCredential(
      ohosAbilityContext.asContext,
    ),
  );

  /// Opens the system flow for enabling minors mode. Read [getInfo] for its state.
  Future<void> requestEnable() => accountOperation(
    'enableMinorsMode',
    minorsCapability,
    () => accountKit.minorsProtection.leadToTurnOnMinorsMode(
      ohosAbilityContext.asContext,
    ),
  );

  /// Opens the system flow for disabling minors mode. Read [getInfo] for its state.
  Future<void> requestDisable() => accountOperation(
    'disableMinorsMode',
    minorsCapability,
    () => accountKit.minorsProtection.leadToTurnOffMinorsMode(
      ohosAbilityContext.asContext,
    ),
  );
}
