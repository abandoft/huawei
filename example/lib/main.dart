import 'package:ohos/ohos.dart' show OhosTarget;
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:huawei/huawei_ohos.dart';

void main() => runApp(
  MaterialApp(
    title: 'Account Kit 示例',
    theme: ThemeData(
      colorSchemeSeed: const Color(0xff943b46),
      useMaterial3: true,
    ),
    home: const AccountExample(),
  ),
);

class AccountExample extends StatefulWidget {
  const AccountExample({super.key});
  @override
  State<AccountExample> createState() => _AccountExampleState();
}

class _AccountExampleState extends State<AccountExample> {
  final kit = HuaweiAccountKit();
  final loginButton = HuaweiLoginController();
  late final StreamSubscription<HuaweiLoginEvent> subscription;
  HuaweiCapabilities? capabilities;
  HuaweiCredential? credential;
  String result = '请先按 README 配置包名、签名、Client ID 及申请所需服务权限。';
  bool agreed = false, busy = false;

  @override
  void initState() {
    super.initState();
    subscription = loginButton.events.listen((event) {
      if (!mounted) return;
      if (event.credential != null) received(event.credential!);
      if (event.error != null) setState(() => result = event.error.toString());
    });
    kit.getCapabilities().then((value) {
      if (mounted) setState(() => capabilities = value);
    });
  }

  @override
  void dispose() {
    subscription.cancel();
    loginButton.dispose();
    super.dispose();
  }

  void received(HuaweiCredential value) {
    credential = value;
    setState(
      () => result =
          '已收到凭据（未建立业务会话）。'
          '授权码：${value.authorizationCode?.isNotEmpty == true ? "有" : "无"}，'
          'ID Token：${value.idToken?.isNotEmpty == true ? "有" : "无"}。不显示或保存凭据。',
    );
  }

  Future<void> run(Future<Object?> Function() action) async {
    if (busy) return;
    if (!agreed) {
      setState(() => result = '请先阅读并同意示例数据使用说明。');
      return;
    }
    setState(() => busy = true);
    try {
      final value = await action();
      if (!mounted) return;
      if (value is HuaweiAuthResult) {
        received(value.credential);
      } else if (value is HuaweiCredential) {
        received(value);
      } else {
        setState(() => result = value == null ? '操作完成' : '$value');
      }
    } on HuaweiException catch (error) {
      if (mounted) setState(() => result = error.toString());
    } catch (_) {
      if (mounted) setState(() => result = '输入或配置不正确，请检查 README（不输出敏感内容）。');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<List<String>?> input(List<String> labels) => showDialog<List<String>>(
    context: context,
    builder: (_) => ParameterDialog(labels: labels),
  );
  Widget action(
    String text,
    Future<Object?> Function() operation, {
    bool available = true,
  }) => FilledButton.tonal(
    onPressed: busy || !available ? null : () => run(operation),
    child: Text(text),
  );

  @override
  Widget build(BuildContext context) {
    final caps = capabilities;
    return Scaffold(
      appBar: AppBar(title: const Text('Huawei Account Kit')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            '仅用于验证插件。敏感功能按按钮明确调用，结果只留在内存；'
            '不上传业务服务器，不记录日志，不保存身份、地址或令牌。真实业务必须补充自己的隐私政策和服务端校验。',
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('我理解并同意上述示例数据使用方式'),
            value: agreed,
            onChanged: (value) async {
              setState(() => agreed = value ?? false);
              await loginButton.setAgreementAccepted(agreed);
            },
          ),
          Text(
            caps == null
                ? '正在读取系统能力…'
                : 'API ${caps.apiVersion} · 设备能力不代表应用已获服务权限',
          ),
          const SizedBox(height: 16),
          SelectableText(result),
          if (busy) const LinearProgressIndicator(),
          const SizedBox(height: 24),
          const Text('登录 / 授权'),
          if (caps?.loginComponents == true) ...[
            const SizedBox(height: 12),
            HuaweiLoginButton(controller: loginButton),
            action(
              '打开系统登录面板',
              () => Navigator.of(context).push<HuaweiCredential>(
                MaterialPageRoute(builder: (_) => const PanelExample()),
              ),
            ),
          ],
          Wrap(
            spacing: 8,
            children: [
              action(
                '账号登录',
                () => kit.authentication.login(),
                available: caps?.authentication == true,
              ),
              action(
                '静默查询登录凭据',
                () => kit.authentication.login(forceLogin: false),
                available: caps?.authentication == true,
              ),
              action(
                '昵称头像授权',
                () => kit.authentication.authorize(
                  scopes: ['profile'],
                  permissions: ['serviceauthcode'],
                ),
                available: caps?.authentication == true,
              ),
              action(
                '手机号授权',
                () => kit.authentication.authorize(
                  scopes: ['phone'],
                  permissions: ['serviceauthcode'],
                ),
                available: caps?.authentication == true,
              ),
              action(
                '邮箱授权',
                () => kit.authentication.authorize(
                  scopes: ['email'],
                  permissions: ['serviceauthcode'],
                ),
                available: caps?.authentication == true,
              ),
              action(
                '查询授权状态',
                () => kit.authentication.getState(
                  idType: HuaweiIdType.openId,
                  id: credential?.openId ?? '',
                ),
                available: credential?.openId != null,
              ),
              action('手机号一致性', () async {
                final value = await input(['要核对的手机号']);
                if (value == null) return '已取消';
                return kit.authentication.checkPhoneConsistency(
                  idType: HuaweiIdType.openId,
                  id: credential?.openId ?? '',
                  mobileNumber: value[0],
                );
              }, available: credential?.openId != null),
              action('撤销授权', () async {
                final accepted = await showDialog<bool>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('撤销此示例的华为账号授权？'),
                    content: const Text('这不是退出设备账号，也不处理业务服务器会话。'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('取消'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('撤销'),
                      ),
                    ],
                  ),
                );
                if (accepted != true) return '已取消';
                await kit.authentication.cancelAuthorization();
                credential = null;
                return '已撤销';
              }, available: caps?.authentication == true),
            ],
          ),
          const SizedBox(height: 24),
          const Text('安全服务'),
          Wrap(
            spacing: 8,
            children: [
              action(
                '账号中心',
                kit.security.openAccountCenter,
                available: caps?.extendService == true,
              ),
              action(
                '二次身份验证',
                () async {
                  final values = await input(['服务端场景 ID', '服务端 nonce']);
                  if (values == null) return '已取消';
                  await kit.security.verifyAccount(
                    idType: HuaweiIdType.openId,
                    id: credential?.openId ?? '',
                    sceneId: values[0],
                    nonce: values[1],
                    riskLevel: HuaweiRiskLevel.high,
                  );
                  return '收到验证令牌；正式接入时交给服务端核验。';
                },
                available:
                    caps?.extendService == true && credential?.openId != null,
              ),
              action('人脸实名验证', () async {
                final values = await input(['服务端 verificationToken']);
                if (values == null) return '已取消';
                await kit.security.verifyFace(verificationToken: values[0]);
                return '收到人脸验证令牌；尚未服务端核验。';
              }, available: caps?.realName == true),
            ],
          ),
          const SizedBox(height: 24),
          const Text('地址 / 发票（不会显示或保存详情）'),
          Wrap(
            spacing: 8,
            children: [
              action('选择收货地址', () async {
                await kit.shippingAddress.chooseAddress();
                return '已收到所选地址';
              }, available: caps?.shippingAddress == true),
              action('选择发票抬头', () async {
                await kit.invoiceAssistant.selectTitle();
                return '已收到所选发票抬头';
              }, available: caps?.invoiceAssistant == true),
            ],
          ),
          const SizedBox(height: 24),
          const Text('未成年人模式'),
          Wrap(
            spacing: 8,
            children: [
              action(
                '查询支持情况',
                kit.minorsProtection.isSupported,
                available: caps?.minorsProtection == true,
              ),
              action(
                '查询状态',
                () async =>
                    '模式开启：${(await kit.minorsProtection.getInfo()).enabled}',
                available: caps?.minorsProtection == true,
              ),
              action(
                '查询状态（原生同步）',
                () async =>
                    '模式开启：${(await kit.minorsProtection.getInfoFromNativeSync()).enabled}',
                available: caps?.minorsProtection == true,
              ),
              action(
                '验证保护凭据',
                kit.minorsProtection.verifyCredential,
                available: caps?.minorsProtection == true,
              ),
              action(
                '引导开启',
                kit.minorsProtection.requestEnable,
                available: caps?.minorsProtection == true,
              ),
              action(
                '引导关闭',
                kit.minorsProtection.requestDisable,
                available: caps?.minorsProtection == true,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class ParameterDialog extends StatefulWidget {
  const ParameterDialog({super.key, required this.labels});
  final List<String> labels;
  @override
  State<ParameterDialog> createState() => _ParameterDialogState();
}

class _ParameterDialogState extends State<ParameterDialog> {
  late final fields = widget.labels
      .map((_) => TextEditingController())
      .toList();
  @override
  void dispose() {
    for (final field in fields) {
      field.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('验证参数（不会持久化）'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < fields.length; i++)
            TextField(
              controller: fields[i],
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              enableIMEPersonalizedLearning: false,
              decoration: InputDecoration(labelText: widget.labels[i]),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(
        onPressed: () =>
            Navigator.pop(context, fields.map((v) => v.text).toList()),
        child: const Text('执行'),
      ),
    ],
  );
}

class PanelExample extends StatefulWidget {
  const PanelExample({super.key});
  @override
  State<PanelExample> createState() => _PanelExampleState();
}

class _PanelExampleState extends State<PanelExample> {
  final controller = HuaweiLoginController();
  final options = HuaweiLoginPanelOptions(
    appName: 'Account Kit 示例',
    appIcon: OhosTarget.host('example.accountIcon'),
    privacyText: const [
      HuaweiPrivacyText('我已阅读并同意'),
      HuaweiPrivacyText('示例数据使用说明', tag: 'privacy', link: true),
    ],
  );
  late final StreamSubscription<HuaweiLoginEvent> subscription;
  @override
  void initState() {
    super.initState();
    subscription = controller.events.listen((event) {
      if (!mounted) return;
      if (event.type == HuaweiLoginEventType.close) Navigator.pop(context);
      if (event.credential != null) Navigator.pop(context, event.credential);
      if (event.type == HuaweiLoginEventType.privacy) {
        showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('示例数据使用说明'),
            content: const Text('授权数据只保留在内存，不记录、不上传、不持久化。此说明不是商业应用的隐私政策。'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('关闭'),
              ),
            ],
          ),
        );
      }
      if (event.error != null)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(event.error.toString())));
    });
    controller.showPanel();
  }

  @override
  void dispose() {
    subscription.cancel();
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('系统登录面板')),
    body: HuaweiLoginPanel(controller: controller, options: options),
  );
}
