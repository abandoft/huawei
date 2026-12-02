import { FlutterAbility, FlutterEngine } from '@ohos/flutter_ohos';
import { GeneratedPluginRegistrant } from '../plugins/GeneratedPluginRegistrant';
import { OhosHost } from 'ohos';

export default class EntryAbility extends FlutterAbility {
  configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine);
    OhosHost.provide('example.accountIcon', $rawfile('account.svg'));
    GeneratedPluginRegistrant.registerWith(flutterEngine);
  }
}
