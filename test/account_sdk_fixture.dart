import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _Ref {
  _Ref(this.type, [this.fields = const {}]);
  final String type;
  final Map<String, Object?> fields;
}

/// Models the public ohos dispatch protocol, leaving SDK results to each test.
class AccountSdkFixture {
  AccountSdkFixture(this.operation);
  final Object? Function(MethodCall) operation;
  static const channel = MethodChannel('com.abandoft.ohos/api22');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final _objects = <int, _Ref>{};
  int _next = 0;
  final callbacks = <String, String>{};
  final controls = <MethodCall>[];
  final subscriptions = <String>[];
  void Function()? onOpen;
  bool rejectLinkedWrite = false;
  bool supported = true;
  int version = 22;
  String? _page;
  void attach() => messenger.setMockMethodCallHandler(channel, _handle);
  void detach() => messenger.setMockMethodCallHandler(channel, null);

  Object? _read(Object? wire) {
    if (wire is! List) return wire;
    return switch (wire[0]) {
      'handle' => _objects[wire[2]],
      'module' => _Ref(
        (wire[2] as List).isEmpty ? wire[1] : (wire[2] as List).last,
      ),
      'context' => _Ref('context', {
        'applicationInfo': _Ref('info', {'iconId': 1, 'name': 'fixture'}),
        'currentHapModuleInfo': _Ref('module', {'name': 'entry'}),
      }),
      'record' => (wire[2] as Map).map(
        (k, v) => MapEntry(k as String, _read(v)),
      ),
      'array' => (wire[2] as List).map(_read).toList(),
      'callback' => wire[1],
      'completion' => null,
      'undefined' => null,
      _ => throw StateError('Unexpected wire type ${wire[0]}'),
    };
  }

  Object? _wire(Object? value) {
    if (value is _Ref) {
      _objects[++_next] = value;
      return ['handle', 'fixture', _next];
    }
    if (value is List) return ['array', value.map(_wire).toList()];
    if (value is Map) {
      return ['record', value.map((k, v) => MapEntry(k, _wire(v)))];
    }
    return value;
  }

  Future<Object?> _handle(MethodCall call) async {
    switch (call.method) {
      case 'abilityGeneration':
        return 1;
      case 'canIUse':
        return supported;
      case 'release':
        _objects.remove((call.arguments as List)[1]);
        return null;
      case 'forgetCallback':
        if (callbacks['subscribe'] == call.arguments) {
          subscriptions.add('cancel');
        }
        callbacks.removeWhere((_, id) => id == call.arguments);
        return null;
      case 'openPage':
        _page = call.arguments[0];
        if (onOpen != null) Timer.run(onOpen!);
        return null;
      case 'closePage':
        if (_page != null) await closePage();
        return null;
    }
    final args =
        (call.method == 'scopedDispatch' ? call.arguments[1] : call.arguments)
            as List;
    final op = args[0], key = args[2] as String;
    final owner = _read(args[1]) as _Ref;
    final values = (args[3] as List).map(_read).toList();
    Object? value;
    switch (op) {
      case 'new':
        value = _Ref(owner.type, {});
        break;
      case 'view':
        value = _Ref('view', values[0] as Map<String, Object?>);
        break;
      case 'set':
        owner.fields[key] = values.single;
        break;
      case 'get' || 'optional':
        value = key == 'sdkApiVersion' ? version : owner.fields[key];
        break;
      case 'snapshot':
        value = owner.fields;
        break;
      case 'call':
        if (key.startsWith('create') && key.endsWith('Request')) {
          value = _Ref(key, {});
        } else if (key == 'executeRequest') {
          final request = values.single as _Ref;
          final name = switch (request.type) {
            'createLoginWithHuaweiIDRequest' => 'login',
            'createAuthorizationWithHuaweiIDRequest' => 'authorize',
            'createCancelAuthorizationRequest' => 'cancelAuthorization',
            _ => throw StateError(request.type),
          };
          final fields = Map.of(request.fields);
          if (fields.containsKey('idTokenSignAlgorithm')) {
            fields['algorithm'] = fields.remove('idTokenSignAlgorithm');
          }
          if ((fields['scopes'] as List?)?.contains(
                'quickLoginAnonymousPhone',
              ) ==
              true) {
            value = _Ref('result', {
              'state': fields['state'],
              'data': {
                'extraInfo': {'quickLoginAnonymousPhone': 'masked'},
              },
            });
          } else {
            value = _result(name, fields);
          }
        } else if (key == 'createSubscriber') {
          value = _Ref('subscriber');
        } else if (key == 'subscribe') {
          callbacks[key] = values.last as String;
          subscriptions.add('listen');
        } else if (key.startsWith('on') || key == 'setLinkListener') {
          callbacks[key] = values.single as String;
          if (key != 'setLinkListener') value = owner;
        } else if (key == 'setLinkedValue') {
          if (rejectLinkedWrite) throw PlatformException(code: '401');
          if (owner.fields[values.first] != values.last) {
            owner.fields[values.first as String] = values.last;
            await event('setLinkListener', values);
          }
        } else if ([
          'setEnabled',
          'setAgreementStatus',
          'setShowAgreementForOptionalLogin',
          'continueLogin',
        ].contains(key)) {
          controls.add(MethodCall(key, values.firstOrNull));
          value = owner;
          if (key == 'continueLogin') callbacks[key] = values.first as String;
        } else {
          final name =
              const {
                'getHuaweiIDState': 'getState',
                'getMobileNumberConsistency': 'checkPhoneConsistency',
                'startAccountCenter': 'openAccountCenter',
                'startFacialRecognitionVerification': 'verifyFace',
                'getMinorsProtectionInfo': 'getMinorsInfo',
                'getMinorsProtectionInfoSync': 'getMinorsInfoSync',
                'verifyMinorsProtectionCredential': 'verifyMinorsCredential',
                'leadToTurnOnMinorsMode': 'enableMinorsMode',
                'leadToTurnOffMinorsMode': 'disableMinorsMode',
              }[key] ??
              key;
          value = _result(
            name,
            values.whereType<Map<String, Object?>>().firstOrNull ?? {},
          );
        }
      default:
        throw StateError('Unexpected dispatch $op');
    }
    return [_wire(value), []];
  }

  Object? _result(String name, Map<String, Object?> fields) {
    final result = operation(MethodCall(name, fields));
    return result is Map
        ? _Ref('result', Map<String, Object?>.from(result))
        : result;
  }

  Future<void> platform(String method, Object? payload) async {
    final done = Completer<void>();
    await messenger.handlePlatformMessage(
      channel.name,
      const StandardMethodCodec().encodeMethodCall(MethodCall(method, payload)),
      (_) => done.complete(),
    );
    await done.future;
  }

  Future<void> event(String key, List<Object?> args) async {
    final id = callbacks[key];
    if (id == null) return;
    await platform('callback', [
      id,
      args
          .map(
            (v) => _wire(
              v is Map ? _Ref('event', Map<String, Object?>.from(v)) : v,
            ),
          )
          .toList(),
    ]);
  }

  Future<void> closePage() async {
    final id = _page;
    _page = null;
    await platform('pageClosed', [id, 'closed']);
  }
}
