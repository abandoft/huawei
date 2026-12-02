# Huawei

English · [中文文档](https://github.com/abandoft/huawei/blob/main/README-ZH.md)

Use Huawei Account Kit in your Flutter app.

## Configuring your Huawei app

1. Select your HarmonyOS app in the Huawei developer console and enable Account Kit. Request the corresponding capabilities if your app needs phone numbers or identity verification. [Huawei Account Kit](https://developer.huawei.com/consumer/en/doc/harmonyos-guides/account-introduction)
2. Match `bundleName` in `ohos/AppScope/app.json5` to the registered app. Register the public-key fingerprint of the certificate that signs the installed build. Register each certificate if debug and release builds use different ones.
3. Merge the following entries into `ohos/entry/src/main/module.json5`, keeping existing metadata and permissions. Use the **app-level OAuth 2.0 Client ID**. Keep the client secret on your server.

```json5
{
  "module": {
    "metadata": [{ "name": "client_id", "value": "<Client ID>" }],
    "requestPermissions": [{ "name": "ohos.permission.INTERNET" }]
  }
}
```

### Check device support

The examples below share a `HuaweiAccountKit` instance.

```dart
import 'package:huawei/huawei.dart';

final kit = HuaweiAccountKit();
```

These services require HarmonyOS API 12 or later. Before showing a sign-in option, call `await kit.getCapabilities()`. Check `authentication` for account sign-in and authorization, or `loginComponents` for the native controls. On other platforms, all capability flags are `false`.

## Sign in with HUAWEI ID

Have your server generate and store a `nonce` for this sign-in, then pass it to `login`. This function returns `null` if the user cancels and lets the caller handle other errors.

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

For silent sign-in, pass `forceLogin: false`. If the device has no signed-in HUAWEI ID, the call reports `HuaweiErrorKind.notSignedIn`. You can then show a sign-in button.

### Create a session on your server

The package checks the `state` in the sign-in response. Send `credential.authorizationCode` or `credential.idToken` from the result to the server that initiated the sign-in. Have the server exchange the code or verify the ID token's signature, issuer, audience, expiry and `nonce`. Use the verified OpenID or UnionID to establish the user's session.

## Request phone or profile access

When a user links a phone number to their account, call `authorize` to request access to the number and an authorization code for your server.

```dart
final result = await kit.authentication.authorize(
  scopes: ['phone'],
  permissions: ['serviceauthcode'],
);
```

After the user agrees, send `result.credential.authorizationCode` to your server. Exchange the code for an access token, then retrieve the phone number. Use the `profile` scope for a nickname and avatar, or `email` for an email address. Setting `supportAtomicService` requires API 19 or later. [Huawei phone number authorization guide](https://developer.huawei.com/consumer/en/doc/harmonyos-guides/account-get-phonenumber)

### Check an existing phone number

Pass the account identifier type (`idType`), its value (`id`) and the `mobileNumber` to `kit.authentication.checkPhoneConsistency`. The result distinguishes a match, a mismatch with the device's number, and a mismatch with the number linked to the HUAWEI ID.

## One-tap phone sign-in

To let users sign in with a phone number from the system panel, first obtain Huawei's approval for one-tap sign-in. This service is available to users in mainland China. Supply your app name and the HTTPS URLs for your terms and privacy policy. The consent checkbox starts unchecked.

```dart
final credential = await kit.authentication.quickLogin(
  appName: 'Example app',
  termsUri: Uri.https('example.com', '/terms'),
  privacyUri: Uri.https('example.com', '/privacy'),
);
```

Send `credential.authorizationCode` to your server. Exchange it at the one-tap sign-in endpoint to get the phone number and account identifiers. If the user closes the panel or chooses another sign-in method, the call reports `HuaweiErrorKind.canceled` and your app can show its own sign-in page. [One-tap code exchange](https://developer.huawei.com/consumer/en/doc/harmonyos-references/account-api-get-user-info-quicklogin-by-code)

## Embed native sign-in controls

Import `package:huawei/huawei_ohos.dart` in your HarmonyOS page. Give each button or panel its own `HuaweiLoginController` and subscribe to `controller.events`. On a `credential` event, send `event.credential?.authorizationCode` to your server for exchange. On an `error` event, read `event.error`. When the page is disposed, cancel the subscription and call `controller.dispose()`. [Complete button and panel example](example/lib/main.dart)

### Sign-in button

Place `HuaweiLoginButton(controller: controller)` on the sign-in page. If Flutter renders the consent checkbox, call `controller.setAgreementAccepted(checked)` when the user changes it so the native button receives their choice.

### Sign-in panel

Place the panel in a `Positioned.fill` as the last child of the page's `Stack`. Call `controller.showPanel()` and `controller.hidePanel()` to control visibility. Here, `iconUri` is the image URI for your app icon.

```dart
HuaweiLoginPanel(
  controller: controller,
  options: HuaweiLoginPanelOptions(
    appName: 'Example app',
    appIcon: iconUri,
    privacyText: const [
      HuaweiPrivacyText('Privacy policy', tag: 'privacy', link: true),
    ],
  ),
)
```

When the user taps a policy link, use `event.tag` from the `privacy` event to open the corresponding document. If the panel has its own page, use the `close` event to return to the previous page. For both controls, the optional `riskLevel` setting requires API 18 and `securityVerification` requires API 20.

## Check or revoke authorization

Use a verified OpenID to check the current account's authorization for your app.

```dart
final state = await kit.authentication.getState(
  idType: HuaweiIdType.openId,
  id: openId,
);
```

The result is `authorized`, `unauthorized` or `notSignedIn`. Refresh it when `kit.changes` emits `accountSignedIn` or `accountSignedOut`, or when your app returns to the foreground. Call `kit.authentication.cancelAuthorization()` to revoke your app's HUAWEI ID authorization. Your server manages your app's own session.

## Account security

Call `kit.security.openAccountCenter()` to let users manage their HUAWEI ID in the system account center.

### Secondary verification

Before a sensitive action, call `kit.security.verifyAccount` with the verified account identifier, your scene ID, the risk level and a server-generated `nonce` of up to 64 characters. Send `verification.token` back to your server and verify it before continuing the action.

```dart
final verification = await kit.security.verifyAccount(
  idType: HuaweiIdType.openId,
  id: openId,
  sceneId: sceneId,
  riskLevel: HuaweiRiskLevel.high,
  nonce: serverNonce,
);
```

### Facial identity verification

Have your server obtain a `verificationToken` for this verification. Call `kit.security.verifyFace(verificationToken: verificationToken)` to open the system verification flow. Send the returned `token` back to your server to obtain the verification result.

## Choose a shipping address

Call `await kit.shippingAddress.chooseAddress()` from a shipping form to open the system address picker. Use `userName` and `mobileNumber` for the recipient and phone fields. Combine the province, city, district and street with `detailedAddress` to fill in the address.

## Choose an invoice title

Call `await kit.invoiceAssistant.selectTitle()` to open the system invoice title picker. Use `title` for the invoice recipient's name and `taxNumber` for a company's tax identification number.

## Minors mode

On a device with the `minorsProtection` capability, call `kit.minorsProtection.isSupported()` to check whether minors mode is available. `getInfo()` returns the current `enabled` state and an optional `ageGroup`. Refresh it when `kit.changes` emits `minorsModeEnabled` or `minorsModeDisabled`.

Call `requestEnable()` or `requestDisable()` to guide the user to the system settings for changing the mode. To verify the minors protection credential, call `verifyCredential()` and check the returned boolean.

## Handle errors

`HuaweiException.kind` identifies the kind of failure. Use `operation` and the optional `nativeCode` to investigate it.

- `busy` means another account operation is in progress. Wait for it to finish before retrying.
- For `notAuthorized`, check which scopes the user granted and whether Huawei has enabled the capability for your app.
- For `configuration`, check the installed app's bundle name, Client ID and signing certificate's public-key fingerprint.
