import 'dart:async';
import 'package:flutter/services.dart';
import 'package:ohos/api/common_event_common_event_subscribe_info.dart';
import 'package:ohos/api/common_event_common_event_subscriber.dart';
import 'package:ohos/api/ohos_common_event_manager.dart' show OhosSupport;
import 'package:ohos/ohos.dart';
import 'errors.dart';
import 'models.dart';
import 'transport.dart';

const _events = {
  OhosSupport.COMMON_EVENT_DISTRIBUTED_ACCOUNT_LOGIN:
      HuaweiAccountChange.accountSignedIn,
  OhosSupport.COMMON_EVENT_DISTRIBUTED_ACCOUNT_LOGOUT:
      HuaweiAccountChange.accountSignedOut,
  OhosSupport.COMMON_EVENT_MINORSMODE_ON: HuaweiAccountChange.minorsModeEnabled,
  OhosSupport.COMMON_EVENT_MINORSMODE_OFF:
      HuaweiAccountChange.minorsModeDisabled,
};

_AccountSubscription? _active;
final _changes = StreamController<HuaweiAccountChange>.broadcast(
  onListen: () {
    final session = _AccountSubscription();
    _active = session;
    session.started = session.start();
  },
  onCancel: () {
    final session = _active;
    _active = null;
    // The final listener has gone. Native subscription cleanup can also race
    // engine shutdown, so there is no active stream to deliver this error to.
    session?.close().ignore();
  },
);

/// Broadcasts account and minors mode events while at least one caller listens.
Stream<HuaweiAccountChange> get accountChanges => _changes.stream;

class _AccountSubscription {
  late final Future<void> started;
  final manager = basicServicesKit.commonEventManager;
  OhosCommonEventSubscriber? subscriber;
  OhosCallback? callback;
  bool get active => identical(_active, this);
  Future<void> start() async {
    try {
      await accountErrors('changes', () async {
        if (!await ohosCanIUse('SystemCapability.Notification.CommonEvent')) {
          throw const HuaweiException(HuaweiErrorKind.unsupported, 'changes');
        }
        if (!active) return;
        final sub = await manager.createSubscriber(
          OhosCommonEventSubscribeInfo.options(events: _events.keys.toList()),
        );
        subscriber = sub;
        if (!active) return;
        final cb = OhosCallback.notification((args) async {
          try {
            final change = await accountErrors('changes', () async {
              final code = await callbackError(args.firstOrNull);
              if (code != null) throw PlatformException(code: code.toString());
              final value = args[1] as OhosTarget;
              try {
                return _events[await value.$get<String>('event')];
              } finally {
                await value.$dispose();
              }
            });
            if (active && change != null) _changes.add(change);
          } catch (error, stack) {
            if (active) _changes.addError(error, stack);
          }
        });
        callback = cb;
        await manager.subscribe(sub, cb);
      });
    } catch (error, stack) {
      if (active) _changes.addError(error, stack);
    }
  }

  Future<void> close() async {
    await started;
    // Disposing the callback also removes its exact SDK subscription.
    try {
      await callback?.dispose();
    } finally {
      await subscriber?.$dispose();
    }
  }
}
