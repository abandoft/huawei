import 'package:flutter/services.dart';

/// A category an app can use to handle an Account Kit failure.
enum HuaweiErrorKind {
  /// The user dismissed the flow or selected another sign-in method.
  canceled,

  /// The current platform, device or API level lacks the requested capability.
  unsupported,

  /// The requested service, UI host or login control is unavailable.
  unavailable,

  /// Another account interaction is already in progress.
  busy,

  /// The host UIAbility or native login control detached during the operation.
  detached,

  /// Account Kit or the platform bridge rejected an argument.
  invalidArgument,

  /// The operation requires a HUAWEI ID signed in on the device.
  notSignedIn,

  /// The app lacks authorization for the requested account data or operation.
  notAuthorized,

  /// Account Kit rejected the app's configuration, identity or signing details.
  configuration,

  /// A network request failed or timed out.
  network,

  /// An account or service restriction prevented the operation.
  restricted,

  /// The account or identity verification failed.
  verificationFailed,

  /// The response was incomplete or contained a value of an unexpected type.
  invalidResponse,

  /// The response state did not match the state sent with the request.
  stateMismatch,

  /// The user must accept the agreement before continuing.
  consentRequired,

  /// The requested flow needs further interaction from the user.
  interactionRequired,

  /// A platform error without a more specific category. See [HuaweiException.nativeCode].
  native,
}

/// An Account Kit failure with its category, operation and optional native code.
///
/// The message omits credentials, phone numbers and raw platform error text.
class HuaweiException implements Exception {
  /// Creates an error for [operation], optionally preserving its [nativeCode].
  const HuaweiException(this.kind, this.operation, {this.nativeCode});

  /// The category to inspect when choosing how to handle the failure.
  final HuaweiErrorKind kind;

  /// The name of the Account Kit operation that failed, such as `quickLogin`.
  final String operation;

  /// The numeric error code returned by the SDK, when available.
  final int? nativeCode;

  /// Maps a platform exception [e] to an Account Kit error for [operation].
  ///
  /// Unrecognized codes map to [HuaweiErrorKind.native].
  factory HuaweiException.fromPlatform(PlatformException e, String operation) {
    final details = e.details;
    final value = details is Map ? details['nativeCode'] : null;
    final code = value is int ? value : int.tryParse(e.code);
    final kind = switch (e.code) {
      'BUSY' => HuaweiErrorKind.busy,
      'DETACHED' => HuaweiErrorKind.detached,
      'NO_ABILITY' => HuaweiErrorKind.unavailable,
      'UNSUPPORTED' => HuaweiErrorKind.unsupported,
      'INVALID_ARGUMENT' => HuaweiErrorKind.invalidArgument,
      'STATE_MISMATCH' => HuaweiErrorKind.stateMismatch,
      _ => _nativeKind(code),
    };
    return HuaweiException(kind, operation, nativeCode: code);
  }

  static HuaweiErrorKind _nativeKind(int? code) => switch (code) {
    1005300001 => HuaweiErrorKind.consentRequired,
    1005300002 => HuaweiErrorKind.interactionRequired,
    1001502012 ||
    1001600005 ||
    1002500005 ||
    1008100006 ||
    1009900003 ||
    1010060001 => HuaweiErrorKind.canceled,
    1001502001 ||
    1001600002 ||
    1002500002 ||
    1008100003 ||
    1010060006 => HuaweiErrorKind.notSignedIn,
    1001502002 ||
    1001502014 ||
    1001600004 ||
    1002500004 ||
    1008100005 ||
    1010060003 => HuaweiErrorKind.notAuthorized,
    1001500001 ||
    1001600003 ||
    1002500003 ||
    1008100004 => HuaweiErrorKind.configuration,
    1001502005 ||
    1001600001 ||
    1002500001 ||
    1008100002 ||
    1010060005 => HuaweiErrorKind.network,
    1001500003 ||
    1001500004 ||
    1002500008 ||
    1002500016 ||
    1008100007 ||
    1010060008 => HuaweiErrorKind.unsupported,
    1001500002 => HuaweiErrorKind.busy,
    1001500005 || 1002500014 || 1010060004 => HuaweiErrorKind.restricted,
    401 || 1001502003 => HuaweiErrorKind.invalidArgument,
    1002500009 ||
    1002500011 ||
    1002500012 ||
    1002500013 ||
    1002500015 => HuaweiErrorKind.verificationFailed,
    1009900011 => HuaweiErrorKind.unavailable,
    _ => HuaweiErrorKind.native,
  };

  /// Describes the failure using only [kind], [operation] and [nativeCode].
  @override
  String toString() =>
      'HuaweiException(${kind.name}, operation: $operation, '
      'nativeCode: $nativeCode)';
}
