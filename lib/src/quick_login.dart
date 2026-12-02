import 'dart:async';
import 'package:ohos/ohos.dart';
import 'package:ohos/api/ohos_app_ability_want.dart';
import 'package:ohos/api/ohos_prompt_action.dart';
import 'errors.dart';
import 'login_components.dart';
import 'models.dart';
import 'transport.dart';

const _huaweiTerms =
    'https://privacy.consumer.huawei.com/legal/id/authentication-terms.htm?code=CN&language=zh-CN';

Future<Map<String, Object?>> _appIcon() async {
  final info = await ohosAbilityContext.asContext.applicationInfo;
  try {
    final module = await ohosAbilityContext.currentHapModuleInfo;
    try {
      return {
        'id': await info.iconId,
        'type': 20000,
        'bundleName': await info.name,
        'moduleName': await module.name,
      };
    } finally {
      await module.$dispose();
    }
  } finally {
    await info.$dispose();
  }
}

Future<void> _toast(String text) async {
  final window = await arkUI.window.getLastWindow(
    ohosAbilityContext.asContext.asBaseContext,
  );
  try {
    final ui = await window.getUIContext();
    try {
      final prompt = await ui.getPromptAction();
      try {
        await prompt.showToast(OhosShowToastOptions.options(message: text));
      } finally {
        await prompt.$dispose();
      }
    } finally {
      await ui.$dispose();
    }
  } finally {
    await window.$dispose();
  }
}

/// Opens the one-tap sign-in page after obtaining the account's masked phone number.
///
/// Supplies [terms] and [privacy] as consent links and closes the page when the
/// user completes or cancels the request.
Future<HuaweiCredential> showQuickLogin(
  String appName,
  Uri terms,
  Uri privacy,
) async {
  if (!await ohosCanIUse(authCapability)) {
    throw const HuaweiException(HuaweiErrorKind.unsupported, 'quickLogin');
  }
  final state = challenge(null, 'state');
  final response =
      await executeAccountRequest((provider) async {
        final request = await provider.createAuthorizationWithHuaweiIDRequest();
        await request.setScopes(['quickLoginAnonymousPhone']);
        await request.setForceAuthorization(false);
        await request.setState(state);
        return request.asAuthenticationRequest;
      }).timeout(
        const Duration(seconds: 5),
        onTimeout: () => throw const HuaweiException(
          HuaweiErrorKind.network,
          'quickLogin',
          nativeCode: 1001502005,
        ),
      );
  checkState(response, state, 'quickLogin');
  final extra = (response['data'] as Map?)?['extraInfo'] as Map?;
  final phone = extra?['quickLoginAnonymousPhone'];
  if (phone is! String || phone.isEmpty) {
    throw const HuaweiException(
      HuaweiErrorKind.notAuthorized,
      'quickLogin',
      nativeCode: 1001502002,
    );
  }

  final options = HuaweiLoginPanelOptions(
    appName: appName,
    appIcon: await _appIcon(),
    loginType: HuaweiLoginType.quickLogin,
    verifyPhoneNumber: true,
    anonymousPhoneNumber: phone,
    optionalLoginText: '其他登录方式',
    privacyText: [
      HuaweiPrivacyText('已阅读并同意'),
      HuaweiPrivacyText('《用户协议》', link: true, tag: terms.toString()),
      HuaweiPrivacyText('《隐私政策》', link: true, tag: privacy.toString()),
      HuaweiPrivacyText('及'),
      HuaweiPrivacyText('《华为账号用户认证协议》', link: true, tag: _huaweiTerms),
    ],
  );
  final controller = HuaweiLoginController();
  final result = Completer<HuaweiCredential>();
  OhosPage? page;
  void canceled() {
    if (!result.isCompleted) {
      result.completeError(
        const HuaweiException(
          HuaweiErrorKind.canceled,
          'quickLogin',
          nativeCode: 1001502012,
        ),
      );
    }
  }

  final subscription = controller.events.listen((event) async {
    if (result.isCompleted) return;
    switch (event.type) {
      case HuaweiLoginEventType.credential:
        final credential = event.credential;
        if (credential?.authorizationCode?.isNotEmpty == true) {
          result.complete(credential!);
        } else {
          result.completeError(
            const HuaweiException(
              HuaweiErrorKind.invalidResponse,
              'quickLogin',
            ),
          );
        }
      case HuaweiLoginEventType.privacy:
        final uri = event.tag;
        if (uri != null &&
            [
              terms.toString(),
              privacy.toString(),
              _huaweiTerms,
            ].contains(uri)) {
          try {
            await ohosAbilityContext.startAbility(
              OhosWant.options(action: 'ohos.want.action.viewData', uri: uri),
            );
          } catch (_) {
            await _toast('无法打开协议，请稍后重试').catchError((Object _) {});
          }
        }
      case HuaweiLoginEventType.error:
        final error = event.error!;
        if (error.kind == HuaweiErrorKind.consentRequired) {
          await _toast('请先阅读并同意相关协议').catchError((Object _) {});
        } else {
          result.completeError(
            HuaweiException(
              error.kind,
              'quickLogin',
              nativeCode: error.nativeCode,
            ),
          );
        }
      case HuaweiLoginEventType.optionalLogin || HuaweiLoginEventType.close:
        canceled();
      case HuaweiLoginEventType.visibility:
        if (event.visible == false) canceled();
      default:
        break;
    }
  });
  // Errors may arrive while preparing the page, before awaiting the result below.
  result.future.ignore();
  try {
    await controller.showPanel();
    final content = await prepareQuickLoginPanel(controller, options);
    page = await content.openPage();
    unawaited(
      page.closed.then((reason) {
        if (reason == OhosPageCloseReason.detached && !result.isCompleted) {
          result.completeError(
            const HuaweiException(HuaweiErrorKind.detached, 'quickLogin'),
          );
        } else {
          canceled();
        }
      }),
    );
    return await result.future;
  } finally {
    await subscription.cancel();
    controller.dispose();
    await page?.close();
  }
}
