import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/services.dart';
import 'package:ohos/ohos.dart';
import 'package:ohos/api/hms_core_authentication.dart' as auth;
import 'errors.dart';

/// The system capability for account sign-in, authorization and state checks.
const authCapability = 'SystemCapability.AuthenticationServices.HuaweiID.Auth';

/// The system capability for native HUAWEI ID buttons and panels.
const loginCapability =
    'SystemCapability.AuthenticationServices.HuaweiID.UIComponent';

/// The system capability for the account center and secondary verification.
const securityCapability =
    'SystemCapability.AuthenticationServices.HuaweiID.ExtendService';

/// The system capability for facial identity verification.
const faceCapability =
    'SystemCapability.AuthenticationServices.HuaweiID.RealNameVerify';

/// The system capability for the shipping address picker.
const addressCapability =
    'SystemCapability.AuthenticationServices.HuaweiID.ShippingAddress';

/// The system capability for reading and changing minors mode.
const minorsCapability =
    'SystemCapability.AuthenticationServices.HuaweiID.MinorsProtection';

/// The system capability for the invoice title picker.
const invoiceCapability = 'SystemCapability.HuaweiID.InvoiceAssistant';

/// One account interaction per engine, shared by the services and native widgets.
class AccountInteraction {
  static Object? _owner;

  /// Refreshes the native controls whenever an interaction is reserved or released.
  static final listeners = <Future<void> Function()>{};

  /// Whether another caller currently owns the account interaction.
  static bool blocked(Object owner) =>
      _owner != null && !identical(_owner, owner);

  /// Reserves the interaction for [owner] or reports [HuaweiErrorKind.busy].
  static Future<void> reserve(Object owner, String operation) async {
    if (blocked(owner)) throw HuaweiException(HuaweiErrorKind.busy, operation);
    _owner = owner;
    try {
      await _refresh();
    } catch (_) {
      release(owner);
      rethrow;
    }
  }

  /// Releases the interaction if [owner] still holds it and refreshes the controls.
  static void release(Object owner) {
    if (!identical(_owner, owner)) return;
    _owner = null;
    unawaited(_refresh().catchError((Object _) {}));
  }

  static Future<void> _refresh() =>
      Future.wait(listeners.toList().map((f) => f()));
}

/// Translates platform and malformed-response errors from [action] into [HuaweiException]s.
Future<T> accountErrors<T>(
  String operation,
  Future<T> Function() action,
) async {
  try {
    return await action();
  } on MissingPluginException {
    throw HuaweiException(HuaweiErrorKind.unsupported, operation);
  } on PlatformException catch (e) {
    throw HuaweiException.fromPlatform(e, operation);
  } on FormatException {
    throw HuaweiException(HuaweiErrorKind.invalidResponse, operation);
  } on TypeError {
    throw HuaweiException(HuaweiErrorKind.invalidResponse, operation);
  }
}

/// Checks [capability] and the [minimum] API level before running [action].
///
/// Interactive operations reserve the shared account UI while the action runs.
Future<T> accountOperation<T>(
  String operation,
  String capability,
  Future<T> Function() action, {
  bool interactive = true,
  int minimum = 12,
}) async {
  final owner = Object();
  try {
    return await accountErrors(
      operation,
      () => withOhosAbility(() async {
        if (!await ohosCanIUse(capability) ||
            await basicServicesKit.deviceInfo.sdkApiVersion < minimum) {
          throw HuaweiException(HuaweiErrorKind.unsupported, operation);
        }
        if (!interactive) return action();
        await AccountInteraction.reserve(owner, operation);
        return action();
      }),
    );
  } finally {
    AccountInteraction.release(owner);
  }
}

/// Builds and executes a native authentication request, then copies its result.
Future<Map<String, Object?>> executeAccountRequest(
  Future<auth.OhosAuthenticationRequest> Function(auth.OhosHuaweiIDProvider)
  create,
) async {
  final sdk = accountKit.authentication;
  final provider = await sdk.HuaweiIDProvider.construct();
  try {
    final request = await create(provider);
    try {
      final controller = await sdk.AuthenticationController.construct(
        ohosAbilityContext.asContext,
      );
      try {
        return await accountRecord(await controller.executeRequest(request));
      } finally {
        await controller.$dispose();
      }
    } finally {
      await request.$dispose();
    }
  } finally {
    await provider.$dispose();
  }
}

/// Extracts a nonzero native error code from a callback handle or decoded record.
Future<int?> callbackError(Object? value) async {
  if (value == null) return null;
  final Object? code;
  if (value is OhosTarget) {
    try {
      code = await value.$getOptional<Object?>('code');
    } finally {
      await value.$dispose();
    }
  } else {
    code = (value as Map)['code'];
  }
  return code is int && code != 0 ? code : null;
}

/// SDK objects are handles. Copy their public record fields before releasing them.
Future<Map<String, Object?>> accountRecord(OhosTarget target) async {
  try {
    return Map<String, Object?>.from(await target.$snapshot() as Map);
  } finally {
    await target.$dispose();
  }
}

/// Decodes an account response and redacts malformed data from reported errors.
T decodeAccountResponse<T>(String operation, T Function() decode) {
  try {
    return decode();
  } on FormatException {
    throw HuaweiException(HuaweiErrorKind.invalidResponse, operation);
  } on TypeError {
    throw HuaweiException(HuaweiErrorKind.invalidResponse, operation);
  }
}

/// Validates a request state or nonce, generating a random value when omitted.
String challenge(String? value, String field) {
  final random = value == null ? Random.secure() : null;
  final result =
      value ??
      base64UrlEncode(
        List<int>.generate(32, (_) => random!.nextInt(256)),
      ).replaceAll('=', '');
  if (!RegExp(r'^[0-9a-zA-Z:/\.\-_]{1,255}$').hasMatch(result)) {
    throw ArgumentError.value(
      '<redacted>',
      field,
      '须为 1–255 个合法的 state/nonce 字符',
    );
  }
  return result;
}

/// Returns [value] if it contains at least one non-whitespace character.
String requiredValue(String value, String name) {
  if (value.trim().isEmpty) throw ArgumentError('$name 不能为空');
  return value;
}

/// Validates the nonblank nonce of up to 64 characters used in secondary verification.
String verificationNonce(String value) {
  requiredValue(value, 'nonce');
  if (value.length > 64) throw ArgumentError('账号二次验证 nonce 最多 64 个字符');
  return value;
}

/// Reports [HuaweiErrorKind.stateMismatch] if the response does not echo [state].
void checkState(Map<String, Object?> response, String state, String operation) {
  if (response['state'] != state) {
    throw HuaweiException(HuaweiErrorKind.stateMismatch, operation);
  }
}
