/// HUAWEI ID sign-in, authorization and account services for Flutter apps.
///
/// Start with [HuaweiAccountKit.getCapabilities] to find the services available
/// on the current device. Use [HuaweiAuthentication] for sign-in and check
/// [HuaweiException.kind] to handle cancellation and other failures.
///
/// To embed the native login button or panel in a HarmonyOS Flutter page,
/// import `package:huawei/huawei_ohos.dart`.
///
/// @docImport 'src/account_kit.dart';
/// @docImport 'src/errors.dart';
library;

export 'src/account_kit.dart';
export 'src/errors.dart';
export 'src/models.dart';
export 'src/login_components.dart' hide prepareQuickLoginPanel;
