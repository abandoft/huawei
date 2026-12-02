import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huawei/huawei_ohos.dart';
import 'package:ohos/ohos.dart' show OhosViewContent;

import 'account_sdk_fixture.dart';

void main() {
  final hasNativeHost = TargetPlatform.values.any((p) => p.name == 'ohos');
  final controls = <String, Widget Function(HuaweiLoginController)>{
    '登录按钮': (controller) => HuaweiLoginButton(controller: controller),
    '登录面板': (controller) => HuaweiLoginPanel(
      controller: controller,
      options: const HuaweiLoginPanelOptions(appName: 'Demo', appIcon: 'icon'),
    ),
  };

  for (final entry in controls.entries) {
    testWidgets('${entry.key}使用当前 Flutter SDK 的视图宿主', (tester) async {
      final sdk = AccountSdkFixture((_) => null)..attach();
      addTearDown(sdk.detach);
      final controller = HuaweiLoginController();
      addTearDown(controller.dispose);

      final calls = <MethodCall>[];
      const views = SystemChannels.platform_views;
      sdk.messenger.setMockMethodCallHandler(views, (call) async {
        calls.add(call);
        if (call.method == 'create') return call.arguments['id'];
        return null;
      });
      addTearDown(() => sdk.messenger.setMockMethodCallHandler(views, null));

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(child: entry.value(controller)),
        ),
      );
      await tester.runAsync(() => sdk.messenger.platformMessagesFinished);
      await tester.pumpAndSettle();
      final creates = calls.where((c) => c.method == 'create');
      if (hasNativeHost) {
        expect(tester.takeException(), isNull);
        final args = creates.single.arguments as Map;
        expect(args['viewType'], OhosViewContent.viewType);
        final params = ByteData.sublistView(args['params'] as Uint8List);
        expect(const StandardMessageCodec().decodeMessage(params), [
          'handle',
          'fixture',
          isA<int>(),
        ]);

        await tester.pumpWidget(const SizedBox.shrink());
        final dispose = calls.singleWhere((c) => c.method == 'dispose');
        expect(dispose.arguments['id'], args['id']);
      } else {
        expect(tester.takeException(), isA<UnsupportedError>());
        expect(creates, isEmpty);
      }
    });
  }

  testWidgets('缺少登录组件能力时通过控制器报告错误', (tester) async {
    final sdk = AccountSdkFixture((_) => null)
      ..supported = false
      ..attach();
    addTearDown(sdk.detach);
    final controller = HuaweiLoginController();
    addTearDown(controller.dispose);
    final events = <HuaweiLoginEvent>[];
    final subscription = controller.events.listen(events.add);
    addTearDown(subscription.cancel);

    await tester.pumpWidget(HuaweiLoginButton(controller: controller));
    await tester.runAsync(() => sdk.messenger.platformMessagesFinished);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(events.single.error?.kind, HuaweiErrorKind.unsupported);
  });
}
