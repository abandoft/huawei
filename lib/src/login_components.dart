import 'dart:async';
import 'package:ohos/ohos.dart';
import 'package:ohos/api/hms_core_account_login_component.dart' as sdk;
import 'package:flutter/services.dart';
import 'errors.dart';
import 'models.dart';
import 'transport.dart';

/// The sign-in flow requested by a native HUAWEI ID button or panel.
enum HuaweiLoginType {
  /// Signs in with the HUAWEI ID associated with the OpenID and UnionID.
  id,

  /// Requests access to the phone number linked to the user's HUAWEI ID.
  phoneNumber,

  /// Prompts for phone number authorization each time the control is used.
  realTimePhoneNumber,

  /// Uses one-tap sign-in with the phone number linked to the HUAWEI ID.
  quickLogin,
}

/// The native appearance of a HUAWEI ID sign-in button.
enum HuaweiLoginStyle {
  /// A red button with a text label.
  buttonRed,

  /// A white button with a text label.
  buttonWhite,

  /// A white button with a border and text label.
  buttonWhiteOutline,

  /// A black button with a text label.
  buttonBlack,

  /// An icon-only button with a red icon.
  iconRed,

  /// An icon-only button with a white icon.
  iconWhite,

  /// An icon-only button with a bordered white icon.
  iconWhiteOutline,

  /// An icon-only button with a black icon.
  iconBlack,

  /// A red icon on a gray background.
  iconGray,

  /// A gray button with a text label.
  buttonGray,

  /// A text button with configurable font and background colors.
  buttonCustom,
}

/// The action label on a [HuaweiLoginType.quickLogin] button.
enum HuaweiLoginButtonText {
  /// Labels the button as one-tap sign-in.
  quickLogin,

  /// Labels the button as one-tap registration.
  quickRegistration,
}

/// Identifies which data a [HuaweiLoginEvent] carries.
enum HuaweiLoginEventType {
  /// Account Kit returned a [HuaweiLoginEvent.credential].
  credential,

  /// The user tapped the sign-in control.
  click,

  /// The user tapped a policy link identified by [HuaweiLoginEvent.tag].
  privacy,

  /// The user chose the panel's alternative sign-in button.
  optionalLogin,

  /// The user tapped an alternative sign-in icon identified by [HuaweiLoginEvent.tag].
  optionalIcon,

  /// The agreement checkbox changed to [HuaweiLoginEvent.agreed].
  agreement,

  /// The user tapped the panel's close button.
  close,

  /// The native panel's visibility changed to [HuaweiLoginEvent.visible].
  visibility,

  /// The control reported a [HuaweiLoginEvent.error].
  error,
}

/// An interaction or result reported by a native HUAWEI ID sign-in control.
///
/// Inspect [type] before reading the corresponding payload.
class HuaweiLoginEvent {
  HuaweiLoginEvent._(
    this.type, {
    this.credential,
    this.tag,
    this.agreed,
    this.visible,
    this.error,
  });

  /// The kind of interaction and the field that contains its result.
  final HuaweiLoginEventType type;

  /// The credential returned for a [HuaweiLoginEventType.credential] event.
  final HuaweiCredential? credential;

  /// Identifies the policy link or alternative sign-in icon the user tapped.
  final String? tag;

  /// The new consent state for a [HuaweiLoginEventType.agreement] event.
  final bool? agreed;

  /// Whether the panel is shown after a [HuaweiLoginEventType.visibility] event.
  final bool? visible;

  /// The failure associated with a [HuaweiLoginEventType.error] event.
  final HuaweiException? error;

  static HuaweiLoginEvent? _decode(Object? payload) => decodeAccountResponse(
    'loginComponent',
    () {
      final data = payload as Map<String, Object?>;
      final name = data['type'] as String;
      final type = HuaweiLoginEventType.values
          .where((t) => t.name == name)
          .firstOrNull;
      if (type == null) return null;
      final value = data['value'];
      switch (type) {
        case HuaweiLoginEventType.credential:
          return HuaweiLoginEvent._(
            type,
            credential: HuaweiCredential.fromMap(value as Map<String, Object?>),
          );
        case HuaweiLoginEventType.privacy:
        case HuaweiLoginEventType.optionalIcon:
          return HuaweiLoginEvent._(type, tag: value as String);
        case HuaweiLoginEventType.visibility:
          return HuaweiLoginEvent._(type, visible: value as bool);
        case HuaweiLoginEventType.agreement:
          if (value != 0 && value != 1) throw const FormatException();
          return HuaweiLoginEvent._(type, agreed: value == 1);
        case HuaweiLoginEventType.error:
          return HuaweiLoginEvent._(
            type,
            error: HuaweiException.fromPlatform(
              PlatformException(
                code: data['code'] as String? ?? 'ACCOUNT_KIT',
                details: {'nativeCode': value},
              ),
              'loginComponent',
            ),
          );
        default:
          return HuaweiLoginEvent._(type, tag: value is String ? value : null);
      }
    },
  );

  /// Returns the event type and omits its payload.
  @override
  String toString() => 'HuaweiLoginEvent(${type.name})';
}

/// A plain-text segment or a tappable link in the panel's consent text.
class HuaweiPrivacyText {
  /// Creates a segment. Set [link] and supply a [tag] to handle taps.
  const HuaweiPrivacyText(this.text, {this.tag, this.link = false});

  /// The text shown in the consent area.
  final String text;

  /// The value delivered in [HuaweiLoginEvent.tag] when the link is tapped.
  final String? tag;

  /// Whether the native panel renders [text] as a link.
  final bool link;

  /// Encodes this segment for the native panel's privacy text list.
  Map<String, Object?> toMap() => {
    'text': text,
    'type': link ? 1 : 0,
    if (tag != null) 'tag': tag,
  };
}

/// An icon for an alternative sign-in option on the native panel.
class HuaweiLoginIcon {
  /// Associates an image [icon] with the [tag] reported when it is tapped.
  const HuaweiLoginIcon({required this.icon, required this.tag});

  /// An image URI accepted by the native ArkUI resource API.
  final String icon;

  /// The identifier delivered in [HuaweiLoginEvent.tag] for this icon.
  final String tag;

  /// Encodes the image URI and event tag for an optional native sign-in icon.
  Map<String, Object?> toMap() => {'icon': icon, 'tag': tag};
}

/// Appearance, sign-in flow and verification options for a native login button.
class HuaweiLoginButtonOptions {
  /// Configures a button. The defaults use a red HUAWEI ID sign-in button.
  const HuaweiLoginButtonOptions({
    this.style = HuaweiLoginStyle.buttonRed,
    this.loginType = HuaweiLoginType.id,
    this.borderRadius,
    this.iconRadius,
    this.supportDarkMode = true,
    this.textAndIconStyle,
    this.verifyPhoneNumber,
    this.riskLevel,
    this.securityVerification,
    this.textType,
    this.customFontWhite,
    this.customBackgroundColor,
    this.nativeOptions = const {},
  });

  /// The button's native color, outline and icon or text layout.
  final HuaweiLoginStyle style;

  /// The type of credential the button requests.
  final HuaweiLoginType loginType;

  /// The corner radius for a text button.
  final double? borderRadius;

  /// The radius of the button's icon.
  final double? iconRadius;

  /// Whether the button adjusts to the system's dark mode.
  final bool supportDarkMode;

  /// Whether supported text button styles show both a label and an icon.
  final bool? textAndIconStyle;

  /// Whether to request SMS verification if the linked number has not been
  /// verified by SMS in the past 90 days.
  final bool? verifyPhoneNumber;

  /// Whether to request the user's risk level for one-tap sign-in.
  /// Supplying this option requires HarmonyOS API 18 or later.
  final bool? riskLevel;

  /// Whether the one-tap button requests the user's identity verification setting.
  /// Supplying this option requires HarmonyOS API 20 or later.
  final bool? securityVerification;

  /// Whether a [HuaweiLoginStyle.buttonCustom] button uses white text (true)
  /// or black text (false). Omit to use the native default.
  final bool? customFontWhite;

  /// The label displayed for [HuaweiLoginType.quickLogin].
  final HuaweiLoginButtonText? textType;

  /// The background of a custom button as an ArkUI color, such as `#FF112233`.
  final String? customBackgroundColor;

  /// Additional native button parameters. Matching keys override typed options.
  final Map<String, Object?> nativeOptions;

  /// Encodes the button parameters for [HuaweiLoginController.prepare].
  Map<String, Object?> toMap() => {
    'style': style.index,
    'loginType': loginType.index,
    'supportDarkMode': supportDarkMode,
    if (borderRadius != null) 'borderRadius': borderRadius,
    if (iconRadius != null) 'iconRadius': iconRadius,
    if (textAndIconStyle != null) 'textAndIconStyle': textAndIconStyle,
    if (verifyPhoneNumber != null) 'verifyPhoneNumber': verifyPhoneNumber,
    if (riskLevel != null) 'riskLevel': riskLevel,
    if (securityVerification != null)
      'securityVerification': securityVerification,
    if (textType != null) 'loginButtonTextType': textType!.index,
    if (customFontWhite != null || customBackgroundColor != null)
      'customButtonParams': {
        if (customFontWhite != null) 'fontColor': customFontWhite! ? 0 : 1,
        if (customBackgroundColor != null)
          'backgroundColor': customBackgroundColor,
      },
    ...nativeOptions,
    'kind': 'button',
  };
}

/// Branding, consent text and sign-in choices displayed on a native login panel.
class HuaweiLoginPanelOptions {
  /// Configures a panel displaying [appName] and [appIcon].
  const HuaweiLoginPanelOptions({
    required this.appName,
    required this.appIcon,
    this.appDescription,
    this.privacyText = const [],
    this.loginType = HuaweiLoginType.id,
    this.optionalLoginText,
    this.optionalIcons = const [],
    this.nativeOptions = const {},
    this.anonymousPhoneNumber,
    this.verifyPhoneNumber,
    this.riskLevel,
    this.securityVerification,
  });

  /// The application name shown in the panel.
  final String appName;

  /// The app icon as an image URI, ArkUI resource record or native resource.
  final Object appIcon;

  /// Optional description shown with the app's name and icon.
  final String? appDescription;

  /// The label on the button for an alternative sign-in method.
  final String? optionalLoginText;

  /// The masked phone number returned for the `quickLoginAnonymousPhone` scope.
  final String? anonymousPhoneNumber;

  /// Consent text and links, in display order.
  final List<HuaweiPrivacyText> privacyText;

  /// Icons for alternative sign-in methods, in display order.
  final List<HuaweiLoginIcon> optionalIcons;

  /// The sign-in flow performed by the panel's primary button.
  final HuaweiLoginType loginType;

  /// Whether to request SMS verification if the linked number has not been
  /// verified by SMS in the past 90 days.
  final bool? verifyPhoneNumber;

  /// Whether to request the user's risk level for one-tap sign-in.
  /// Supplying this option requires HarmonyOS API 18 or later.
  final bool? riskLevel;

  /// The panel's identity verification option for one-tap sign-in. On API 22,
  /// false requests the user's verification setting in the credential.
  /// Supplying this option requires HarmonyOS API 20 or later.
  final bool? securityVerification;

  /// Additional native panel parameters. Matching keys override typed options.
  final Map<String, Object?> nativeOptions;

  /// Encodes the panel parameters for [HuaweiLoginController.prepare].
  Map<String, Object?> toMap() => {
    'appInfo': {
      'appName': appName,
      'appIcon': appIcon,
      if (appDescription != null) 'appDescription': appDescription,
    },
    'privacyText': privacyText.map((v) => v.toMap()).toList(),
    'loginType': loginType.index,
    if (optionalLoginText != null)
      'optionalLoginButtonAttr': {'text': optionalLoginText},
    if (optionalIcons.isNotEmpty)
      'optionalLoginAreaAttr': {
        'iconArray': optionalIcons.map((v) => v.toMap()).toList(),
      },
    if (anonymousPhoneNumber != null)
      'anonymousPhoneNumber': anonymousPhoneNumber,
    if (verifyPhoneNumber != null) 'verifyPhoneNumber': verifyPhoneNumber,
    if (riskLevel != null) 'riskLevel': riskLevel,
    if (securityVerification != null)
      'securityVerification': securityVerification,
    ...nativeOptions,
    'kind': 'panel',
  };
}

/// Controls one native sign-in button or panel and broadcasts its events.
///
/// Give each control its own instance. Native controls do not take a request
/// state or nonce. Send the authorization code from a credential event to your
/// server for exchange and verification. Call [dispose] when leaving the page.
class HuaweiLoginController {
  /// Creates a controller with an unchecked agreement and a hidden panel.
  HuaweiLoginController();

  final _events = StreamController<HuaweiLoginEvent>.broadcast();

  /// Broadcasts user interactions, credentials and [HuaweiLoginEventType.error]
  /// events from the attached control. Subscribe before showing the control.
  Stream<HuaweiLoginEvent> get events => _events.stream;
  bool _agreed = false,
      _enabled = true,
      _visible = false,
      _optionalAgreement = false,
      _disposed = false;
  _LoginBinding? _binding;
  void _check() {
    if (_disposed) throw StateError('HuaweiLoginController 已销毁');
  }

  /// Sets the agreement state on the button or panel.
  ///
  /// Pass the checkbox value when your Flutter page collects consent.
  Future<void> setAgreementAccepted(bool value) async {
    _check();
    _agreed = value;
    await _binding?.update('agreement');
  }

  /// Enables or disables the native sign-in button.
  ///
  /// An attached panel reports [HuaweiErrorKind.unsupported].
  Future<void> setEnabled(bool value) async {
    _check();
    _enabled = value;
    await _binding?.update('enabled');
  }

  /// Shows the panel, or requests that it appear once its host is ready.
  ///
  /// A competing account interaction can cause [HuaweiErrorKind.busy].
  Future<void> showPanel() async {
    _check();
    _visible = true;
    try {
      await _binding?.update('visible');
    } catch (_) {
      _visible = false;
      rethrow;
    }
  }

  /// Hides the panel so it can be shown again using the same host.
  Future<void> hidePanel() async {
    _check();
    _visible = false;
    await _binding?.update('visible');
  }

  /// Enables the panel's native agreement prompt for alternative sign-in.
  Future<void> requireAgreementForOptionalLogin() async {
    _check();
    _optionalAgreement = true;
    await _binding?.update('optionalAgreement');
  }

  /// Resumes the native button's sign-in flow after a click.
  ///
  /// The button must be attached and ready. An attached panel reports
  /// [HuaweiErrorKind.unsupported], and a concurrent call reports
  /// [HuaweiErrorKind.busy]. Listen to [events] for the credential.
  Future<void> continueLogin() async {
    _check();
    final binding = _binding;
    if (binding == null || !binding.ready) {
      throw const HuaweiException(HuaweiErrorKind.unavailable, 'continueLogin');
    }
    await binding.resume();
  }

  /// Prepares the native component and returns its embeddable view content.
  ///
  /// For [options], pass the map returned by [HuaweiLoginButtonOptions.toMap]
  /// or [HuaweiLoginPanelOptions.toMap]. Call [detach] before preparing
  /// another view with this controller. An attached or disposed controller
  /// throws [StateError].
  Future<OhosViewContent> prepare(Map<String, Object?> options) =>
      _prepare(options, page: false);

  Future<OhosViewContent> _prepare(
    Map<String, Object?> options, {
    required bool page,
  }) async {
    _check();
    if (_binding != null) throw StateError('A controller is already attached');
    final binding = _LoginBinding(this, options, page);
    _binding = binding;
    try {
      return await accountErrors(
        'loginComponent',
        () => withOhosAbility(() => binding.guard(binding.open)),
      );
    } catch (error) {
      if (identical(_binding, binding)) {
        if (error is HuaweiException) _error(error);
        detach();
      }
      rethrow;
    }
  }

  void _error(HuaweiException error) {
    if (!_disposed) {
      _events.add(HuaweiLoginEvent._(HuaweiLoginEventType.error, error: error));
    }
  }

  /// Releases the current native view and keeps this controller available for reuse.
  void detach() {
    final old = _binding;
    _binding = null;
    old?.close();
  }

  /// Detaches the view and closes [events]. Repeated calls are harmless.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    detach();
    _events.close();
  }
}

/// Prepares the panel for a one-tap sign-in page that already owns the account interaction.
Future<OhosViewContent> prepareQuickLoginPanel(
  HuaweiLoginController controller,
  HuaweiLoginPanelOptions options,
) => controller._prepare(options.toMap(), page: true);

class _LoginBinding {
  _LoginBinding(this.owner, this.options, this.page);
  final HuaweiLoginController owner;
  final Map<String, Object?> options;
  final bool page;
  bool get panel => options['kind'] == 'panel';
  bool get active => identical(owner._binding, this);
  bool ready = false, continuing = false, clicked = false;
  final closed = Completer<void>();
  final callbacks = <OhosCallback>[];
  sdk.OhosLoginWithHuaweiIDButtonController? button;
  sdk.OhosLoginPanelController? panelCtrl;
  OhosViewContent? content;
  StreamSubscription<int>? detachment;
  Future<void> delivery = Future.value();
  Future<void> visibility = Future.value();
  late final Future<void> Function() refresh = refreshEnabled;

  void check() {
    if (!active) {
      throw const HuaweiException(HuaweiErrorKind.detached, 'loginComponent');
    }
  }

  Future<T> guard<T>(Future<T> Function() action) {
    check();
    return Future.any([
      action(),
      closed.future.then<T>(
        (_) => throw const HuaweiException(
          HuaweiErrorKind.detached,
          'loginComponent',
        ),
      ),
    ]);
  }

  Future<void> register(
    String event,
    Future<OhosTarget> Function(OhosCallable) install,
  ) async {
    check();
    final cb = OhosCallback.notification((args) {
      delivery = delivery.then((_) => receive(event, args)).catchError((
        Object error,
      ) {
        if (active) {
          owner._error(
            error is HuaweiException
                ? error
                : const HuaweiException(
                    HuaweiErrorKind.invalidResponse,
                    'loginComponent',
                  ),
          );
        }
      });
      return delivery;
    });
    callbacks.add(cb);
    await (await install(cb)).$dispose();
  }

  Future<void> receive(String event, List<Object?> args) async {
    if (!active) return;
    final code = await callbackError(args.firstOrNull);
    if (!active) return;
    Object? value = args.length > 1 ? args[1] : null;
    if (code != null) {
      clicked = false;
      if (!page && !owner._visible) AccountInteraction.release(this);
      owner._error(
        HuaweiException.fromPlatform(
          PlatformException(code: '$code'),
          'loginComponent',
        ),
      );
      return;
    }
    if (event == 'click') {
      if (!page) await AccountInteraction.reserve(this, 'loginComponent');
      clicked = true;
      await refreshEnabled();
    } else if (event == 'credential' || event == 'close') {
      clicked = false;
      if (event == 'close' && panel) {
        owner._visible = false;
        await update('visible');
      }
      if (!page && !owner._visible) AccountInteraction.release(this);
      if (event == 'credential' && value is OhosTarget) {
        value = await accountRecord(value);
      }
    } else if (event == 'agreement') {
      owner._agreed = value == 1;
    }
    if (!active) return;
    final decoded = HuaweiLoginEvent._decode({'type': event, 'value': value});
    if (decoded != null) owner._events.add(decoded);
  }

  Future<OhosViewContent> open() async {
    detachment = ohosAbilityDetachments.listen((_) {
      if (active) {
        owner._error(
          const HuaweiException(HuaweiErrorKind.detached, 'loginComponent'),
        );
        owner.detach();
      }
    });
    final min = options.containsKey('securityVerification')
        ? 20
        : options.containsKey('riskLevel')
        ? 18
        : 12;
    if (!await ohosCanIUse(loginCapability) ||
        await basicServicesKit.deviceInfo.sdkApiVersion < min) {
      throw const HuaweiException(
        HuaweiErrorKind.unsupported,
        'loginComponent',
      );
    }
    final params = Map.of(options)..remove('kind');
    final manager = accountKit.loginComponentManager;
    try {
      check();
      if (panel) {
        final ctrl = await manager.LoginPanelController.construct();
        panelCtrl = ctrl;
        await register('credential', ctrl.onClickLoginWithHuaweiIDButton);
        await register('optionalLogin', ctrl.onClickOptionalLoginButton);
        await register('privacy', ctrl.onClickPrivacyText);
        await register('close', ctrl.onClickCloseButton);
        await register('optionalIcon', ctrl.onClickOptionalLoginIcon);
        await register('agreement', ctrl.onChangeAgreementStatus);
        await register('click', ctrl.onClickEvent);
        content = await accountKit.LoginPanel.buildView({
          'show': false,
          'params': params,
          'controller': ctrl,
        });
        check();
        final listener = OhosCallback.notification((args) {
          if (!active || args[0] != 'show') return;
          final visible = args[1] as bool;
          owner._visible = visible;
          if (!page && !visible && !clicked) AccountInteraction.release(this);
          owner._events.add(
            HuaweiLoginEvent._(
              HuaweiLoginEventType.visibility,
              visible: visible,
            ),
          );
        });
        callbacks.add(listener);
        await content!.setLinkListener(listener);
      } else {
        final ctrl =
            await manager.LoginWithHuaweiIDButtonController.construct();
        button = ctrl;
        await register('credential', ctrl.onClickLoginWithHuaweiIDButton);
        await register('click', ctrl.onClickEvent);
        content = await accountKit.LoginWithHuaweiIDButton.buildView({
          'params': params,
          'controller': ctrl,
        });
      }
      check();
      ready = true;
      AccountInteraction.listeners.add(refresh);
      await update('agreement');
      if (panel) {
        if (owner._optionalAgreement) await update('optionalAgreement');
        await update('visible');
      } else {
        await refreshEnabled();
      }
      check();
      return content!;
    } finally {
      if (!active) await clean();
    }
  }

  Future<void> refreshEnabled() async {
    final ctrl = button;
    if (active && ready && ctrl != null) {
      await (await ctrl.setEnabled(
        owner._enabled && !clicked && !AccountInteraction.blocked(this),
      )).$dispose();
    }
  }

  Future<void> update(String field) async {
    if (!ready) return;
    await accountErrors(
      field,
      () => guard(() async {
        switch (field) {
          case 'agreement':
            final value = owner._agreed ? 1 : 0;
            await (await (panel
                    ? panelCtrl!.setAgreementStatus(value)
                    : button!.setAgreementStatus(value)))
                .$dispose();
          case 'enabled':
            if (panel) {
              throw HuaweiException(HuaweiErrorKind.unsupported, field);
            }
            await refreshEnabled();
          case 'visible':
            if (!panel) {
              throw HuaweiException(HuaweiErrorKind.unsupported, field);
            }
            final visible = owner._visible;
            final next = visibility.then((_) => _setVisible(visible));
            visibility = next.catchError((Object _) {});
            await next;
          case 'optionalAgreement':
            if (!panel) {
              throw HuaweiException(HuaweiErrorKind.unsupported, field);
            }
            await (await panelCtrl!.setShowAgreementForOptionalLogin())
                .$dispose();
        }
      }),
    );
  }

  Future<void> _setVisible(bool visible) async {
    check();
    var shown = false;
    try {
      if (visible && !page) await AccountInteraction.reserve(this, 'visible');
      check();
      await content!.setLinkedValue('show', visible);
      shown = visible;
    } finally {
      if (!page && !shown && !clicked) AccountInteraction.release(this);
    }
  }

  Future<void> resume() async {
    if (panel) {
      throw const HuaweiException(HuaweiErrorKind.unsupported, 'continueLogin');
    }
    if (continuing) {
      throw const HuaweiException(HuaweiErrorKind.busy, 'continueLogin');
    }
    continuing = true;
    final result = Completer<int?>();
    final cb = OhosCallback.notification((args) async {
      if (!result.isCompleted) result.complete(callbackError(args.firstOrNull));
    });
    try {
      await accountErrors(
        'continueLogin',
        () => guard(() async {
          await (await button!.continueLogin(cb)).$dispose();
          final code = await result.future;
          if (code != null) throw PlatformException(code: '$code');
        }),
      );
    } finally {
      continuing = false;
      if (!result.isCompleted) result.complete(null);
      await cb.dispose();
    }
  }

  void close() {
    ready = false;
    closed.complete();
    AccountInteraction.listeners.remove(refresh);
    if (!page) AccountInteraction.release(this);
    unawaited(detachment?.cancel());
    unawaited(clean().catchError((Object _) {}));
  }

  Future<void> clean() async {
    final jobs = <Future<void>>[
      for (final cb in callbacks) cb.dispose(),
      if (content case final view?) view.dispose(),
      if (panelCtrl case final ctrl?) ctrl.$dispose(),
      if (button case final ctrl?) ctrl.$dispose(),
    ];
    callbacks.clear();
    content = null;
    panelCtrl = null;
    button = null;
    await Future.wait(jobs);
  }
}
