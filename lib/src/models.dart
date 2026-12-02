/// Identifies which HUAWEI ID identifier a request supplies.
enum HuaweiIdType {
  /// The user ID (UID) assigned to the HUAWEI ID.
  userId,

  /// The OpenID assigned to this account for one app.
  openId,

  /// The UnionID shared across apps in the same developer account.
  unionId,
}

/// The account's sign-in and authorization state for this app.
enum HuaweiAccountState {
  /// Account Kit found no sign-in relationship with the specified HUAWEI ID.
  notSignedIn,

  /// The account has authorized this app.
  authorized,

  /// The specified account's authorization for this app has been revoked.
  unauthorized,
}

/// The result of checking a number against this device and a HUAWEI ID.
enum HuaweiPhoneConsistency {
  /// The supplied number matches both the device and the account.
  consistent,

  /// The supplied number differs from the number on the device.
  inconsistentWithDevices,

  /// The supplied number differs from the number linked to the account.
  inconsistent,
}

/// The signature algorithm requested for an ID token.
enum HuaweiTokenAlgorithm {
  /// RSA-PSS with SHA-256.
  ps256,

  /// RSA PKCS#1 v1.5 with SHA-256.
  rs256,
}

/// The risk of the operation for which account verification is requested.
enum HuaweiRiskLevel {
  /// Requests verification for a low-risk operation.
  low,

  /// Requests verification for a high-risk operation.
  high,
}

/// A system change that can invalidate the app's cached account or minors mode data.
enum HuaweiAccountChange {
  /// A HUAWEI ID signed in on the device.
  accountSignedIn,

  /// A HUAWEI ID signed out on the device.
  accountSignedOut,

  /// The device entered minors mode.
  minorsModeEnabled,

  /// The device left minors mode.
  minorsModeDisabled,
}

/// Availability of individual Account Kit services on the current device.
class HuaweiCapabilities {
  /// Reads the device API level and service flags from [data].
  ///
  /// A missing service flag is treated as false.
  HuaweiCapabilities.fromMap(Map<String, Object?> data)
    : apiVersion = data['apiVersion'] as int,
      authentication = data['authentication'] as bool? ?? false,
      loginComponents = data['loginComponents'] as bool? ?? false,
      extendService = data['extendService'] as bool? ?? false,
      realName = data['realName'] as bool? ?? false,
      shippingAddress = data['shippingAddress'] as bool? ?? false,
      minorsProtection = data['minorsProtection'] as bool? ?? false,
      invoiceAssistant = data['invoiceAssistant'] as bool? ?? false;

  /// Creates a result with an unknown API level and every service disabled.
  const HuaweiCapabilities.unavailable()
    : apiVersion = 0,
      authentication = false,
      loginComponents = false,
      extendService = false,
      realName = false,
      shippingAddress = false,
      minorsProtection = false,
      invoiceAssistant = false;

  /// The device's HarmonyOS API level, or zero when it could not be queried.
  final int apiVersion;

  /// Whether the device supports HUAWEI ID authentication and authorization.
  final bool authentication;

  /// Whether the native login button and panel are available.
  final bool loginComponents;

  /// Whether account center and secondary account verification are available.
  final bool extendService;

  /// Whether the device supports facial identity verification.
  final bool realName;

  /// Whether the user can select a saved shipping address.
  final bool shippingAddress;

  /// Whether the device exposes the minors protection service.
  final bool minorsProtection;

  /// Whether the user can select a saved invoice title.
  final bool invoiceAssistant;
}

/// Account identifiers, credentials and profile fields returned by Account Kit.
///
/// Available fields depend on the request and the access the user granted.
/// Establish the app's session after the server verifies the ID token or
/// exchanges the authorization code.
class HuaweiCredential {
  /// Reads a native credential record, including any granted scopes and extra data.
  HuaweiCredential.fromMap(Map<String, Object?> data)
    : openId = data['openID'] as String?,
      unionId = data['unionID'] as String?,
      authorizationCode = data['authorizationCode'] as String?,
      idToken = data['idToken'] as String?,
      avatarUri = data['avatarUri'] as String?,
      nickName = data['nickName'] as String?,
      email = data['email'] as String?,
      authorizedScopes = List.unmodifiable(
        (data['authorizedScopes'] as List? ?? const []).cast<String>(),
      ),
      extraInfo = Map.unmodifiable(
        (data['extraInfo'] as Map? ?? const {}).cast<String, Object?>(),
      ),
      enableSecurityVerification = data['enableSecurityVerification'] as bool?;

  /// The account identifier scoped to this app.
  final String? openId;

  /// The account identifier shared across apps in the same developer account.
  final String? unionId;

  /// The authorization code your server can exchange with Huawei.
  final String? authorizationCode;

  /// The signed ID token your server can verify against the sign-in request.
  final String? idToken;

  /// The user's profile image URI, when shared.
  final String? avatarUri;

  /// The user's display name, when shared.
  final String? nickName;

  /// The email address returned when the user grants access to it.
  final String? email;

  /// The scopes Account Kit reports the user actually granted.
  final List<String> authorizedScopes;

  /// Additional values returned for the requested scopes, keyed by native name.
  final Map<String, Object?> extraInfo;

  /// Whether the user enabled identity verification for one-tap sign-in,
  /// when Account Kit returns this setting.
  final bool? enableSecurityVerification;

  /// Returns the type name with all credential values redacted.
  @override
  String toString() => 'HuaweiCredential(<redacted>)';
}

/// The credential and request values for a HUAWEI ID sign-in or authorization.
class HuaweiAuthResult {
  /// Pairs [credential] with the [state] and [nonce] used for the request.
  const HuaweiAuthResult({
    required this.credential,
    required this.state,
    required this.nonce,
  });

  /// The credential and profile data returned by Account Kit.
  final HuaweiCredential credential;

  /// The request state the sign-in or authorization service matched to the response.
  final String state;

  /// The request nonce for the server to compare with the ID token's nonce claim.
  final String nonce;

  /// Returns the type name with the credential and request values redacted.
  @override
  String toString() => 'HuaweiAuthResult(<redacted>)';
}

/// The recipient and delivery address selected in the system address picker.
class HuaweiShippingAddress {
  /// Reads the native shipping address record returned by the picker.
  HuaweiShippingAddress.fromMap(Map<String, Object?> data)
    : userName = data['userName'] as String,
      mobileNumber = data['mobileNumber'] as String,
      telNumber = data['telNumber'] as String?,
      zipCode = data['zipCode'] as String?,
      countryCode = data['countryCode'] as String,
      provinceName = data['provinceName'] as String,
      cityName = data['cityName'] as String,
      districtName = data['districtName'] as String,
      streetName = data['streetName'] as String,
      detailedAddress = data['detailedAddress'] as String;

  /// The recipient's name.
  final String userName;

  /// The recipient's mobile phone number.
  final String mobileNumber;

  /// The country or region code of the delivery address.
  final String countryCode;

  /// The province or equivalent administrative area.
  final String provinceName;

  /// The city in the delivery address.
  final String cityName;

  /// The district within the city.
  final String districtName;

  /// The street name recorded for the delivery address.
  final String streetName;

  /// The detailed address line, such as the building and apartment number.
  final String detailedAddress;

  /// The recipient's landline number, if supplied.
  final String? telNumber;

  /// The postal code, if supplied.
  final String? zipCode;

  /// Returns the type name with all contact and address fields redacted.
  @override
  String toString() => 'HuaweiShippingAddress(<redacted>)';
}

/// Billing details selected in the HUAWEI ID invoice title picker.
class HuaweiInvoiceTitle {
  /// Reads the native invoice title record returned by the picker.
  HuaweiInvoiceTitle.fromMap(Map<String, Object?> data)
    : type = data['type'] as String,
      title = data['title'] as String,
      taxNumber = data['taxNumber'] as String,
      companyAddress = data['companyAddress'] as String,
      telephone = data['telephone'] as String,
      bankName = data['bankName'] as String,
      bankAccount = data['bankAccount'] as String;

  /// The invoice title type reported by Huawei.
  final String type;

  /// The person or company name to print on the invoice.
  final String title;

  /// The recipient's tax identification number.
  final String taxNumber;

  /// The company address recorded for billing.
  final String companyAddress;

  /// The billing telephone number.
  final String telephone;

  /// The name of the company's bank.
  final String bankName;

  /// The bank account number recorded for billing.
  final String bankAccount;

  /// Returns the type name with all billing fields redacted.
  @override
  String toString() => 'HuaweiInvoiceTitle(<redacted>)';
}

/// The device's current minors mode settings.
class HuaweiMinorsProtectionInfo {
  /// Reads the mode setting and optional age group from the native record.
  HuaweiMinorsProtectionInfo.fromMap(Map<String, Object?> data)
    : enabled = data['minorsProtectionMode'] as bool,
      ageGroup = data['ageGroup'] == null
          ? null
          : HuaweiAgeGroup.fromMap(
              (data['ageGroup'] as Map).cast<String, Object?>(),
            );

  /// Whether minors mode is enabled.
  final bool enabled;

  /// The configured age range, when supplied by the system.
  final HuaweiAgeGroup? ageGroup;

  /// Returns the type name with the user's settings redacted.
  @override
  String toString() => 'HuaweiMinorsProtectionInfo(<redacted>)';
}

/// The age range reported by minors mode, in years.
class HuaweiAgeGroup {
  /// Reads the lower and upper limits from a native age-group record.
  HuaweiAgeGroup.fromMap(Map<String, Object?> data)
    : lowerAge = data['lowerAge'] as int,
      upperAge = data['upperAge'] as int;

  /// The lower age limit in years.
  final int lowerAge;

  /// The upper age limit in years.
  final int upperAge;

  /// Returns the type name with the age range redacted.
  @override
  String toString() => 'HuaweiAgeGroup(<redacted>)';
}

/// An account or facial verification token to pass to your server.
class HuaweiVerificationToken {
  /// Wraps the [token] returned by Account Kit.
  const HuaweiVerificationToken(this.token);

  /// The opaque token your server uses to verify the outcome of the operation.
  final String token;

  /// Returns the type name with the token redacted.
  @override
  String toString() => 'HuaweiVerificationToken(<redacted>)';
}
