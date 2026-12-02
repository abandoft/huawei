import 'dart:async';
import 'account_sdk_fixture.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huawei/huawei.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = AccountSdkFixture.channel;
  late AccountSdkFixture sdk;
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late HuaweiAccountKit kit;
  final calls = <MethodCall>[];
  Object? Function(MethodCall)? response;

  setUp(() {
    calls.clear();
    response = null;
    kit = HuaweiAccountKit();
    sdk = AccountSdkFixture((call) {
      calls.add(call);
      return response?.call(call);
    })..attach();
  });
  tearDown(() => sdk.detach());

  test('独立登录面板返回、重入和再次打开', () async {
    final shown = Completer<void>();
    sdk.onOpen = shown.complete;
    Future<HuaweiCredential> open() => kit.authentication.quickLogin(
      appName: 'Demo',
      termsUri: Uri.parse('https://example.com/terms'),
      privacyUri: Uri.parse('https://example.com/privacy'),
    );
    final canceled = expectLater(
      open(),
      throwsA(
        isA<HuaweiException>().having(
          (e) => e.kind,
          'kind',
          HuaweiErrorKind.canceled,
        ),
      ),
    );
    await shown.future;
    await expectLater(
      HuaweiAccountKit().authentication.login(),
      throwsA(
        isA<HuaweiException>().having(
          (e) => e.kind,
          'kind',
          HuaweiErrorKind.busy,
        ),
      ),
    );
    await sdk.closePage();
    await canceled;
    response = (c) => {
      'state': c.arguments['state'],
      'data': {'authorizationCode': 'next'},
    };
    expect(
      (await kit.authentication.login()).credential.authorizationCode,
      'next',
    );
  });

  test('账户功能保留设备能力与版本限制', () async {
    sdk.version = 12;
    await expectLater(
      kit.authentication.authorize(scopes: [], supportAtomicService: true),
      throwsA(
        isA<HuaweiException>().having(
          (e) => e.kind,
          'kind',
          HuaweiErrorKind.unsupported,
        ),
      ),
    );
    sdk.supported = false;
    expect((await kit.getCapabilities()).loginComponents, false);
    expect(calls, isEmpty);
  });

  test('面板显示失败或快速开关后可继续使用其他账号服务', () async {
    final panel = HuaweiLoginController();
    addTearDown(panel.dispose);
    await panel.prepare(
      const HuaweiLoginPanelOptions(appName: 'Test', appIcon: 'icon').toMap(),
    );
    sdk.rejectLinkedWrite = true;
    await expectLater(panel.showPanel(), throwsA(isA<HuaweiException>()));
    await kit.security.openAccountCenter();
    sdk.rejectLinkedWrite = false;
    await Future.wait([panel.showPanel(), panel.hidePanel()]);
    await kit.security.openAccountCenter();
    expect(
      calls.where((call) => call.method == 'openAccountCenter'),
      hasLength(2),
    );
  });

  test('原生一键登录面板返回授权码，协议只接受 HTTPS', () async {
    sdk.onOpen = () => unawaited(
      sdk.event('onClickLoginWithHuaweiIDButton', [
        null,
        {'authorizationCode': 'secret-code', 'openID': 'identity'},
      ]),
    );
    final result = await kit.authentication.quickLogin(
      appName: 'Example',
      termsUri: Uri.parse('https://example.com/terms'),
      privacyUri: Uri.parse('https://example.com/privacy'),
    );
    expect(
      sdk.controls
          .where((c) => c.method == 'setAgreementStatus')
          .first
          .arguments,
      0,
    );
    expect(result.authorizationCode, 'secret-code');
    expect(result.toString(), isNot(contains('secret-code')));
    await expectLater(
      kit.authentication.quickLogin(
        appName: 'Example',
        termsUri: Uri.parse('http://example.com/terms'),
        privacyUri: Uri.parse('https://example.com/privacy'),
      ),
      throwsArgumentError,
    );
    sdk.onOpen = () => unawaited(
      sdk.event('onClickLoginWithHuaweiIDButton', [
        null,
        {'openID': 'identity'},
      ]),
    );
    await expectLater(
      kit.authentication.quickLogin(
        appName: 'Example',
        termsUri: Uri.parse('https://example.com/terms'),
        privacyUri: Uri.parse('https://example.com/privacy'),
      ),
      throwsA(
        isA<HuaweiException>().having(
          (e) => e.kind,
          'kind',
          HuaweiErrorKind.invalidResponse,
        ),
      ),
    );
  });

  test('登录生成独立 state/nonce，支持服务器 nonce 和静默登录', () async {
    response = (call) => {
      'state': call.arguments['state'],
      'data': {
        'authorizationCode': 'secret-code',
        'idToken': 'secret-token',
        'openID': 'id',
        'unionID': 'uid',
      },
    };
    final first = await kit.authentication.login();
    final second = await kit.authentication.login(
      forceLogin: false,
      nonce: 'server-nonce',
    );
    expect(first.state, isNot(second.state));
    expect(first.state, isNot(first.nonce));
    expect(first.state.length, greaterThanOrEqualTo(32));
    expect(second.nonce, 'server-nonce');
    expect(calls.last.arguments['forceLogin'], false);
    expect(calls.last.arguments['algorithm'], 1);
    expect(first.credential.toString(), isNot(contains('secret')));
    expect(first.toString(), isNot(contains('secret')));
  });

  test('授权范围完整传递，失败或缺少 state 时不释放凭据', () async {
    response = (call) => {
      'state': call.arguments['state'],
      'data': {
        'authorizationCode': 'code',
        'authorizedScopes': ['phone'],
        'extraInfo': {'custom': 'value'},
      },
    };
    final value = await kit.authentication.authorize(
      scopes: ['phone'],
      permissions: ['serviceauthcode'],
      forceAuthorization: false,
      supportAtomicService: true,
      algorithm: HuaweiTokenAlgorithm.rs256,
    );
    expect(value.credential.authorizedScopes, ['phone']);
    expect(value.credential.extraInfo, {'custom': 'value'});
    expect(calls.single.arguments, containsPair('scopes', ['phone']));
    expect(
      calls.single.arguments,
      containsPair('permissions', ['serviceauthcode']),
    );
    expect(calls.single.arguments, containsPair('algorithm', 2));
    expect(calls.single.arguments, containsPair('supportAtomicService', true));
    for (final state in [null, 'other']) {
      response = (_) => {
        'state': state,
        'data': {'authorizationCode': 'do-not-release'},
      };
      await expectLater(
        kit.authentication.login(),
        throwsA(
          isA<HuaweiException>().having(
            (e) => e.kind,
            'kind',
            HuaweiErrorKind.stateMismatch,
          ),
        ),
      );
    }
  });

  test('校验无效参数、空凭据与未知原生状态，不伪造成功', () async {
    await expectLater(
      kit.authentication.login(state: 'not valid'),
      throwsArgumentError,
    );
    expect(calls, isEmpty);
    response = (call) => {'state': call.arguments['state'], 'data': {}};
    await expectLater(
      kit.authentication.login(),
      throwsA(
        isA<HuaweiException>().having(
          (e) => e.kind,
          'kind',
          HuaweiErrorKind.invalidResponse,
        ),
      ),
    );
    response = (_) => {'state': 99};
    await expectLater(
      kit.authentication.getState(idType: HuaweiIdType.openId, id: 'id'),
      throwsA(
        isA<HuaweiException>().having(
          (e) => e.kind,
          'kind',
          HuaweiErrorKind.invalidResponse,
        ),
      ),
    );
  });

  test('撤销授权、状态、手机号一致性保留原生语义', () async {
    response = (call) => {
      'state': call.method == 'cancelAuthorization'
          ? call.arguments['state']
          : 1,
    };
    await kit.authentication.cancelAuthorization(state: 'cancel-state');
    expect(
      await kit.authentication.getState(
        idType: HuaweiIdType.unionId,
        id: 'uid',
      ),
      HuaweiAccountState.authorized,
    );
    expect(calls.last.arguments, {'idType': 3, 'idValue': 'uid'});
    expect(
      await kit.authentication.checkPhoneConsistency(
        idType: HuaweiIdType.userId,
        id: 'user',
        mobileNumber: '+86123',
      ),
      HuaweiPhoneConsistency.inconsistentWithDevices,
    );
    expect(calls.last.arguments['mobileNumber'], '+86123');
  });

  test('通道及模型格式错误返回操作名，并隐藏原始数据', () async {
    Matcher invalid(String operation) => throwsA(
      isA<HuaweiException>()
          .having((e) => e.kind, 'kind', HuaweiErrorKind.invalidResponse)
          .having((e) => e.operation, 'operation', operation)
          .having((e) => e.toString(), 'message', isNot(contains('private'))),
    );
    response = (call) => {
      'state': call.arguments['state'],
      'data': {
        'authorizationCode': 'private',
        'authorizedScopes': [42],
      },
    };
    await expectLater(kit.authentication.login(), invalid('login'));
    response = (_) => {'userName': 'private'};
    await expectLater(
      kit.shippingAddress.chooseAddress(),
      invalid('chooseAddress'),
    );
    response = (_) => {'minorsProtectionMode': 'private'};
    await expectLater(kit.minorsProtection.getInfo(), invalid('getMinorsInfo'));
    for (final raw in <Object>[42, 'invalid private JSON']) {
      messenger.setMockMethodCallHandler(channel, (_) async => raw);
      await expectLater(kit.getCapabilities(), invalid('capabilities'));
    }
  });

  test('安全服务完整传参，人脸返回核对 state，令牌不出现在日志字符串', () async {
    response = (call) => call.method == 'verifyAccount'
        ? {'verifyToken': 'secret'}
        : call.method == 'verifyFace'
        ? {
            'state': call.arguments['state'],
            'facialRecognitionVerificationToken': 'secret',
          }
        : null;
    final verification = await kit.security.verifyAccount(
      idType: HuaweiIdType.openId,
      id: 'id',
      sceneId: 'scene',
      riskLevel: HuaweiRiskLevel.high,
      nonce: 'server-nonce',
    );
    expect(calls.last.arguments, {
      'idType': 2,
      'idValue': 'id',
      'sceneId': 'scene',
      'riskLevel': 2,
      'nonce': 'server-nonce',
    });
    expect(verification.token, 'secret');
    expect(verification.toString(), isNot(contains('secret')));
    await expectLater(
      kit.security.verifyAccount(
        idType: HuaweiIdType.openId,
        id: 'id',
        sceneId: 'scene',
        riskLevel: HuaweiRiskLevel.high,
        nonce: 'a' * 65,
      ),
      throwsArgumentError,
    );
    expect(
      (await kit.security.verifyFace(verificationToken: 'server-token')).token,
      'secret',
    );
    expect(calls.last.arguments['verificationToken'], 'server-token');
    await kit.security.openAccountCenter();
    expect(calls.last.method, 'openAccountCenter');
  });

  test('地址、发票、未成年人模式字段和六个操作没有遗漏', () async {
    response = (call) => switch (call.method) {
      'chooseAddress' => {
        'userName': 'name',
        'mobileNumber': 'phone',
        'countryCode': 'CN',
        'provinceName': 'province',
        'cityName': 'city',
        'districtName': 'district',
        'streetName': 'street',
        'detailedAddress': 'address',
      },
      'selectInvoiceTitle' => {
        'type': '1',
        'title': 'title',
        'taxNumber': 'tax',
        'companyAddress': 'address',
        'telephone': 'phone',
        'bankName': 'bank',
        'bankAccount': 'account',
      },
      'supportMinorsMode' || 'verifyMinorsCredential' => true,
      'getMinorsInfo' || 'getMinorsInfoSync' => {
        'minorsProtectionMode': true,
        'ageGroup': {'lowerAge': 12, 'upperAge': 15},
      },
      _ => null,
    };
    final address = await kit.shippingAddress.chooseAddress();
    expect(address.detailedAddress, 'address');
    expect(address.zipCode, isNull);
    expect(address.toString(), isNot(contains('phone')));
    expect((await kit.invoiceAssistant.selectTitle()).bankAccount, 'account');
    expect(await kit.minorsProtection.isSupported(), true);
    expect((await kit.minorsProtection.getInfo()).ageGroup?.upperAge, 15);
    expect((await kit.minorsProtection.getInfoFromNativeSync()).enabled, true);
    expect(await kit.minorsProtection.verifyCredential(), true);
    await kit.minorsProtection.requestEnable();
    await kit.minorsProtection.requestDisable();
    expect(calls.map((v) => v.method), [
      'chooseAddress',
      'selectInvoiceTitle',
      'supportMinorsMode',
      'getMinorsInfo',
      'getMinorsInfoSync',
      'verifyMinorsCredential',
      'enableMinorsMode',
      'disableMinorsMode',
    ]);
  });

  test('错误保留原生码并分类，不泄露原生错误中的个人信息', () async {
    for (final pair in <int, HuaweiErrorKind>{
      1001502012: HuaweiErrorKind.canceled,
      1001500001: HuaweiErrorKind.configuration,
      1008100002: HuaweiErrorKind.network,
      1002500004: HuaweiErrorKind.notAuthorized,
      1010060004: HuaweiErrorKind.restricted,
    }.entries) {
      response = (_) => throw PlatformException(
        code: 'ACCOUNT_KIT',
        message: 'token=secret;phone=123',
        details: {'nativeCode': pair.key},
      );
      try {
        await kit.security.openAccountCenter();
        fail('应抛出错误');
      } on HuaweiException catch (e) {
        expect(e.kind, pair.value);
        expect(e.nativeCode, pair.key);
        expect(e.toString(), isNot(contains('secret')));
      }
    }
    messenger.setMockMethodCallHandler(channel, null);
    expect((await kit.getCapabilities()).authentication, false);
    await expectLater(
      kit.authentication.login(),
      throwsA(
        isA<HuaweiException>().having(
          (e) => e.kind,
          'kind',
          HuaweiErrorKind.unsupported,
        ),
      ),
    );
  });

  test('账号变化按需订阅，多实例共享监听，不暴露广播中的个人信息', () async {
    final streamCalls = sdk.subscriptions;
    final first = <HuaweiAccountChange>[], second = <HuaweiAccountChange>[];
    expect(streamCalls, isEmpty);
    final one = kit.changes.listen(first.add);
    final two = HuaweiAccountKit().changes.listen(second.add);
    await Future<void>.delayed(Duration.zero);
    expect(streamCalls, ['listen']);
    await sdk.event('subscribe', [
      null,
      {'event': 'common.event.DISTRIBUTED_ACCOUNT_LOGOUT'},
    ]);
    await Future<void>.delayed(Duration.zero);
    expect(first, [HuaweiAccountChange.accountSignedOut]);
    expect(second, first);
    await one.cancel();
    expect(streamCalls, ['listen']);
    await two.cancel();
    await Future<void>.delayed(Duration.zero);
    expect(streamCalls, ['listen', 'cancel']);
  });

  test('原生组件不默认同意协议，支持控制器预配置和销毁时结束等待', () async {
    final controller = HuaweiLoginController();
    await controller.prepare(const HuaweiLoginButtonOptions().toMap());
    expect(
      sdk.controls
          .firstWhere((c) => c.method == 'setAgreementStatus')
          .arguments,
      0,
    );
    await controller.setAgreementAccepted(true);
    await controller.setEnabled(false);
    expect(sdk.controls.last.arguments, false);
    final pending = controller.continueLogin();
    final check = expectLater(
      pending,
      throwsA(
        isA<HuaweiException>().having(
          (e) => e.kind,
          'kind',
          HuaweiErrorKind.detached,
        ),
      ),
    );
    controller.dispose();
    await check;
  });

  test('原生组件所有事件转换，凭据与错误都不丢失', () async {
    final controller = HuaweiLoginController();
    final events = <HuaweiLoginEvent>[];
    final subscription = controller.events.listen(events.add);
    await controller.prepare(
      const HuaweiLoginPanelOptions(
        appName: 'Example',
        appIcon: 'icon',
      ).toMap(),
    );
    Future<void> send(String type, Object? value) async {
      if (type == 'visibility') {
        await sdk.event('setLinkListener', ['show', value]);
        return;
      }
      if (type == 'error') {
        await sdk.event('onClickEvent', [
          {'code': value},
          null,
        ]);
        return;
      }
      final method = const {
        'credential': 'onClickLoginWithHuaweiIDButton',
        'privacy': 'onClickPrivacyText',
        'agreement': 'onChangeAgreementStatus',
        'optionalLogin': 'onClickOptionalLoginButton',
        'optionalIcon': 'onClickOptionalLoginIcon',
        'click': 'onClickEvent',
        'close': 'onClickCloseButton',
      }[type];
      if (method != null) await sdk.event(method, [null, value]);
    }

    await send('credential', {
      'authorizationCode': 'code',
      'openID': 'id',
      'unionID': 'uid',
    });
    await send('privacy', 'privacy-tag');
    await send('agreement', 1);
    await send('optionalLogin', null);
    await send('optionalIcon', 'mail');
    await send('click', 0);
    await send('close', null);
    await send('visibility', false);
    await send('error', 1001502012);
    await send('newEventFromSdk', 2);
    await send('credential', {'openID': 42});
    await send('agreement', 0);
    await Future<void>.delayed(Duration.zero);
    expect(events.length, 11);
    expect(events.first.credential?.authorizationCode, 'code');
    expect(events[1].tag, 'privacy-tag');
    expect(events[2].agreed, true);
    expect(events[7].visible, false);
    expect(events[8].error?.kind, HuaweiErrorKind.canceled);
    expect(events[9].error?.kind, HuaweiErrorKind.invalidResponse);
    expect(events.last.agreed, isFalse);
    await subscription.cancel();
    controller.dispose();
  });
}
