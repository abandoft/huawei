# Huawei

[English](https://github.com/abandoft/huawei) · 中文文档

在 Flutter 应用中接入华为账号服务。

## 配置华为应用

1. 在华为开发者后台选择自己的 HarmonyOS 应用，开通账号服务。需要手机号或实名验证时，为应用申请对应能力。[华为账号服务](https://developer.huawei.com/consumer/cn/doc/harmonyos-Guides/account-introduction)
2. 确认 `ohos/AppScope/app.json5` 的 `bundleName` 与后台登记的一致。登记实际用于签名的证书公钥指纹。调试和发布使用不同证书时，分别登记。
3. 在 `ohos/entry/src/main/module.json5` 中合并以下条目，保留已有的元数据和权限。填入**应用级 OAuth 2.0 Client ID**，Client Secret 由服务端保管。

```json5
{
  "module": {
    "metadata": [{ "name": "client_id", "value": "<Client ID>" }],
    "requestPermissions": [{ "name": "ohos.permission.INTERNET" }]
  }
}
```

### 检查设备能力

下文使用同一个 `HuaweiAccountKit` 实例。

```dart
import 'package:huawei/huawei.dart';

final kit = HuaweiAccountKit();
```

本包的账号服务从 HarmonyOS API 12 起可用。显示入口前调用 `await kit.getCapabilities()`，用 `authentication` 判断是否支持账号登录与授权，用 `loginComponents` 判断能否显示原生登录组件。在其他平台上，各项能力均为 `false`。

## 账号登录

由服务端为本次登录生成并保存 `nonce`，再传给 `login`。下面的函数在用户取消时返回 `null`，其余错误交给调用方处理。

```dart
Future<HuaweiAuthResult?> requestLogin(String serverNonce) async {
  try {
    return await kit.authentication.login(nonce: serverNonce);
  } on HuaweiException catch (error) {
    if (error.kind == HuaweiErrorKind.canceled) return null;
    rethrow;
  }
}
```

要尝试静默登录，传入 `forceLogin: false`。如果设备尚未登录华为账号，会收到 `HuaweiErrorKind.notSignedIn`，此时可以显示登录按钮。

### 在服务端建立会话

插件会核对登录响应的 `state`。将登录结果中的 `credential.authorizationCode` 或 `credential.idToken` 发给发起本次登录的服务端。服务端兑换授权码，或校验 ID Token 的签名、签发者、受众、有效期和本次登录的 `nonce`，再用已验证的 OpenID 或 UnionID 建立业务会话。

## 授权手机号和账号资料

用户绑定手机号时，用 `authorize` 请求手机号访问权限和供服务端兑换的授权码。

```dart
final result = await kit.authentication.authorize(
  scopes: ['phone'],
  permissions: ['serviceauthcode'],
);
```

用户同意后，将 `result.credential.authorizationCode` 发给服务端，换取 Access Token 后获取手机号。要请求昵称和头像或邮箱，分别使用 `profile` 或 `email` 范围。显式设置 `supportAtomicService` 需要 API 19 或更高版本。[华为手机号授权指南](https://developer.huawei.com/consumer/cn/doc/harmonyOS-guides/account-get-phonenumber)

### 核对已有手机号

调用 `kit.authentication.checkPhoneConsistency`，传入账号标识类型 `idType`、标识 `id` 和待核对的 `mobileNumber`。返回值可区分号码一致、与设备号码不一致、与华为账号绑定号码不一致三种情况。

## 手机号一键登录

要让用户在系统面板中用手机号登录，应用需先获批一键登录能力。该服务面向中国大陆用户。传入自己的应用名称，以及用户协议和隐私政策的 HTTPS 地址。协议初始为未勾选状态。

```dart
final credential = await kit.authentication.quickLogin(
  appName: '示例应用',
  termsUri: Uri.https('example.com', '/terms'),
  privacyUri: Uri.https('example.com', '/privacy'),
);
```

将 `credential.authorizationCode` 发给服务端，调用一键登录专用接口获取手机号和账号标识。用户关闭面板或选择其他登录方式时会收到 `HuaweiErrorKind.canceled`，可返回应用自己的登录页。[一键登录授权码兑换接口](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/account-api-get-user-info-quicklogin-by-code)

## 嵌入原生登录组件

在鸿蒙页面导入 `package:huawei/huawei_ohos.dart`。每个按钮或面板各用一个 `HuaweiLoginController`，在页面中订阅 `controller.events`。收到 `credential` 事件时，将 `event.credential?.authorizationCode` 交给服务端兑换。收到 `error` 事件时，读取 `event.error`。页面销毁时取消订阅并调用 `controller.dispose()`。[完整组件示例](example/lib/main.dart)

### 登录按钮

将 `HuaweiLoginButton(controller: controller)` 放在登录页。如果协议勾选框由 Flutter 绘制，在用户更改勾选状态时调用 `controller.setAgreementAccepted(checked)`，把选择同步给按钮。

### 登录面板

在页面 `Stack` 的顶层用 `Positioned.fill` 放置面板，再用 `controller.showPanel()` 和 `controller.hidePanel()` 控制显示。下面的 `iconUri` 是应用图标的图片 URI。

```dart
HuaweiLoginPanel(
  controller: controller,
  options: HuaweiLoginPanelOptions(
    appName: '示例应用',
    appIcon: iconUri,
    privacyText: const [
      HuaweiPrivacyText('隐私政策', tag: 'privacy', link: true),
    ],
  ),
)
```

用户点击协议链接后，从 `privacy` 事件的 `event.tag` 判断要打开哪份协议。若面板独占一页，可在 `close` 事件中返回上一页。按钮和面板的可选参数 `riskLevel` 需要 API 18，`securityVerification` 需要 API 20。

## 查询与撤销授权

用已验证的 OpenID 查询当前账号对本应用的授权状态。

```dart
final state = await kit.authentication.getState(
  idType: HuaweiIdType.openId,
  id: openId,
);
```

结果分为 `authorized`、`unauthorized` 和 `notSignedIn`。收到 `kit.changes` 的 `accountSignedIn`、`accountSignedOut` 事件或应用回到前台时，可重新查询。要撤销本应用的华为账号授权，调用 `kit.authentication.cancelAuthorization()`。应用自己的登录会话由业务服务端管理。

## 账号安全

要让用户管理华为账号，可以调用 `kit.security.openAccountCenter()` 打开系统账号中心。

### 二次身份验证

在敏感操作前，调用 `kit.security.verifyAccount`。传入已验证的账号标识、业务场景 ID、风险等级和服务端为本次验证生成的 `nonce`（最多 64 个字符）。将 `verification.token` 交回服务端核验，通过后再继续操作。

```dart
final verification = await kit.security.verifyAccount(
  idType: HuaweiIdType.openId,
  id: openId,
  sceneId: sceneId,
  riskLevel: HuaweiRiskLevel.high,
  nonce: serverNonce,
);
```

### 人脸实名验证

先由服务端取得本次人脸验证的 `verificationToken`。客户端调用 `kit.security.verifyFace(verificationToken: verificationToken)` 打开系统验证流程，再将返回的 `token` 交回服务端查询核验结果。

## 选择收货地址

在收货地址表单中调用 `await kit.shippingAddress.chooseAddress()` 打开系统地址选择器。用户选择后，用 `userName` 和 `mobileNumber` 回填收件人和电话，结合省、市、区、街道和 `detailedAddress` 填写地址。

## 选择发票抬头

调用 `await kit.invoiceAssistant.selectTitle()` 打开系统发票抬头选择器。用结果的 `title` 回填抬头名称，企业抬头还可以读取 `taxNumber`。

## 未成年人模式

在支持 `minorsProtection` 的设备上，用 `kit.minorsProtection.isSupported()` 检查能否开启此模式。`getInfo()` 返回当前的 `enabled` 状态，以及可选的年龄段 `ageGroup`。收到 `kit.changes` 的 `minorsModeEnabled` 或 `minorsModeDisabled` 事件时，重新读取状态。

调用 `requestEnable()` 或 `requestDisable()` 引导用户前往系统界面更改设置。需要验证未成年人保护凭据时，调用 `verifyCredential()` 并检查返回的布尔值。

## 处理调用失败

`HuaweiException.kind` 给出失败原因，`operation` 和可选的 `nativeCode` 可用于定位问题。

- `busy` 表示已有账号操作在进行，等它结束后再试。
- `notAuthorized` 表示本次操作缺少授权。检查用户授予的权限范围，以及应用是否已开通对应能力。
- `configuration` 通常与应用配置有关。核对当前安装包的包名、Client ID 和签名证书公钥指纹。
