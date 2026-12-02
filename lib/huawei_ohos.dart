/// Native HUAWEI ID sign-in widgets for HarmonyOS.
///
/// Apps can import this library with either Flutter SDK. Use [HuaweiLoginButton]
/// or [HuaweiLoginPanel] when the device reports the `loginComponents`
/// capability. The HarmonyOS Flutter SDK renders the native controls.
library;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:ohos/ohos.dart';

import 'src/login_components.dart';

export 'huawei.dart';

/// Embeds a native sign-in button in a HarmonyOS Flutter page.
///
/// Give the button its own [controller] and listen to its events for
/// credentials or failures.
class HuaweiLoginButton extends StatelessWidget {
  /// Creates a native button with a default [height] of 48 logical pixels.
  const HuaweiLoginButton({
    super.key,
    required this.controller,
    this.options = const HuaweiLoginButtonOptions(),
    this.height = 48,
  });

  /// The controller for this button's agreement state, actions and events.
  final HuaweiLoginController controller;

  /// The sign-in flow and appearance passed to the native button.
  final HuaweiLoginButtonOptions options;

  /// The vertical space reserved for the button, in logical pixels.
  final double height;

  /// Builds the native button within the configured [height].
  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: _LoginView(controller: controller, options: options.toMap()),
  );
}

/// Hosts a native login panel that can be shown or hidden without leaving the page.
///
/// Place it in a [Positioned.fill] as the last child of a [Stack]. Use
/// [HuaweiLoginController.showPanel] and [HuaweiLoginController.hidePanel]
/// to change its visibility.
class HuaweiLoginPanel extends StatelessWidget {
  /// Creates a host for a panel configured by [options] and driven by [controller].
  const HuaweiLoginPanel({
    super.key,
    required this.controller,
    required this.options,
  });

  /// The controller for panel visibility, consent and sign-in events.
  final HuaweiLoginController controller;

  /// Branding, links and sign-in options displayed by the panel.
  final HuaweiLoginPanelOptions options;

  /// Builds the native panel host in the space supplied by its parent.
  @override
  Widget build(BuildContext context) =>
      _LoginView(controller: controller, options: options.toMap());
}

class _LoginView extends StatefulWidget {
  const _LoginView({required this.controller, required this.options});
  final HuaweiLoginController controller;
  final Map<String, Object?> options;
  @override
  State<_LoginView> createState() => _LoginViewState();
}

// The unqualified OhosView call resolves to the imported SDK constructor on
// HarmonyOS Flutter. Dart looks up inherited members only if that name is
// absent from the library, as it is on upstream Flutter.
mixin _UnsupportedViewHost {
  // Keep the SDK constructor's spelling for that lookup.
  // ignore: non_constant_identifier_names
  Widget OhosView({
    Key? key,
    required String viewType,
    Object? creationParams,
    MessageCodec<Object?>? creationParamsCodec,
  }) => throw UnsupportedError(
    'Native HUAWEI ID sign-in controls require the HarmonyOS Flutter SDK.',
  );
}

class _LoginViewState extends State<_LoginView> with _UnsupportedViewHost {
  late Future<OhosViewContent> _content;

  @override
  void initState() {
    super.initState();
    _content = widget.controller.prepare(widget.options);
  }

  @override
  void didUpdateWidget(_LoginView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller ||
        !_same(oldWidget.options, widget.options)) {
      oldWidget.controller.detach();
      _content = widget.controller.prepare(widget.options);
    }
  }

  @override
  void dispose() {
    widget.controller.detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<OhosViewContent>(
    future: _content,
    builder: (context, snapshot) {
      final content = snapshot.data;
      if (snapshot.connectionState != ConnectionState.done || content == null) {
        return const SizedBox.shrink();
      }
      return OhosView(
        key: ObjectKey(content),
        viewType: OhosViewContent.viewType,
        creationParams: content.creationParams,
        creationParamsCodec: const StandardMessageCodec(),
      );
    },
  );
}

bool _same(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is Map && b is Map) {
    return a.length == b.length &&
        a.keys.every((k) => b.containsKey(k) && _same(a[k], b[k]));
  }
  if (a is List && b is List) {
    return a.length == b.length && a.indexed.every((e) => _same(e.$2, b[e.$1]));
  }
  return a == b;
}
