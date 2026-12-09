import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class EmergencyContact {
  String name;
  String phone;
  EmergencyContact(this.name, this.phone);

  Map<String, dynamic> toJson() => {'name': name, 'phone': phone};
  static EmergencyContact fromJson(Map<String, dynamic> j) =>
      EmergencyContact('${j['name'] ?? ''}', '${j['phone'] ?? ''}');
}

enum AlertMode { simultaneous, priority }

/// Definições guardadas no telemóvel.
class Store {
  late SharedPreferences _p;

  String userName = '';
  List<EmergencyContact> contacts = [];
  AlertMode alertMode = AlertMode.simultaneous;
  int priorityTimeoutS = 45;
  int linkLostAlertMin = 2;
  bool shareLocation = true;
  bool demoMode = false;
  String? savedDeviceId;
  String? savedDeviceName;

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    userName = _p.getString('userName') ?? '';
    final raw = _p.getString('contacts');
    if (raw != null) {
      try {
        contacts = (jsonDecode(raw) as List)
            .map((e) => EmergencyContact.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      } catch (_) {
        contacts = [];
      }
    }
    alertMode = (_p.getString('alertMode') == 'priority') ? AlertMode.priority : AlertMode.simultaneous;
    priorityTimeoutS = _p.getInt('priorityTimeoutS') ?? 45;
    linkLostAlertMin = _p.getInt('linkLostAlertMin') ?? 2;
    shareLocation = _p.getBool('shareLocation') ?? true;
    demoMode = _p.getBool('demoMode') ?? false;
    savedDeviceId = _p.getString('deviceId');
    savedDeviceName = _p.getString('deviceName');
  }

  Future<void> save() async {
    await _p.setString('userName', userName);
    await _p.setString('contacts', jsonEncode(contacts.map((c) => c.toJson()).toList()));
    await _p.setString('alertMode', alertMode == AlertMode.priority ? 'priority' : 'simultaneous');
    await _p.setInt('priorityTimeoutS', priorityTimeoutS);
    await _p.setInt('linkLostAlertMin', linkLostAlertMin);
    await _p.setBool('shareLocation', shareLocation);
    await _p.setBool('demoMode', demoMode);
    if (savedDeviceId == null) {
      await _p.remove('deviceId');
      await _p.remove('deviceName');
    } else {
      await _p.setString('deviceId', savedDeviceId!);
      await _p.setString('deviceName', savedDeviceName ?? 'RUMO');
    }
  }
}
