import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

/// Ligação ao Firebase (opcional). Os valores entram na compilação com
/// --dart-define (secrets do repositório); sem eles a app funciona em modo local.
class Backend {
  static const _apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const _appId = String.fromEnvironment('FIREBASE_APP_ID');
  static const _senderId = String.fromEnvironment('FIREBASE_SENDER_ID');
  static const _projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const _bucket = String.fromEnvironment('FIREBASE_STORAGE_BUCKET');

  static bool get configured => _apiKey.isNotEmpty && _appId.isNotEmpty && _projectId.isNotEmpty;

  bool _initialized = false;
  String? uid;
  String? error;

  bool get enabled => uid != null;
  FirebaseFirestore get _db => FirebaseFirestore.instance;

  Future<void> init() async {
    if (!configured) return;
    try {
      if (!_initialized) {
        await Firebase.initializeApp(
          options: FirebaseOptions(
            apiKey: _apiKey,
            appId: _appId,
            messagingSenderId: _senderId,
            projectId: _projectId,
            storageBucket: _bucket.isEmpty ? null : _bucket,
          ),
        );
        _initialized = true;
      }
      final auth = FirebaseAuth.instance;
      if (auth.currentUser == null) {
        await auth.signInAnonymously().timeout(const Duration(seconds: 10));
      }
      uid = auth.currentUser?.uid;
      error = null;
    } catch (e) {
      error = '$e';
      debugPrint('Firebase: $e');
    }
  }

  /// Tenta outra vez (p. ex. a app arrancou sem rede).
  Future<bool> ensure() async {
    if (enabled) return true;
    await init();
    return enabled;
  }

  DocumentReference<Map<String, dynamic>> get _me => _db.collection('users').doc(uid);

  void upsertProfile(Map<String, dynamic> data) {
    if (!enabled) return;
    _me.set({...data, 'role': 'user', 'updatedAt': FieldValue.serverTimestamp()}, SetOptions(merge: true))
        .catchError((e) => debugPrint('profile: $e'));
  }

  Map<String, dynamic> _loc(Position p) => {
        'lat': p.latitude,
        'lng': p.longitude,
        'accuracy': p.accuracy,
        'at': Timestamp.fromDate(p.timestamp),
      };

  void pushLocation(Position p) {
    if (!enabled) return;
    final l = _loc(p);
    _me.set({'lastLocation': l, 'lastSeen': FieldValue.serverTimestamp()}, SetOptions(merge: true))
        .catchError((e) => debugPrint('loc: $e'));
    _me.collection('locations').doc().set(l).catchError((e) => debugPrint('loc hist: $e'));
  }

  void heartbeat({int? caneBattery, bool caneConnected = false}) {
    if (!enabled) return;
    _me.set({
      'lastSeen': FieldValue.serverTimestamp(),
      'cane': {'connected': caneConnected, if (caneBattery != null) 'battery': caneBattery},
    }, SetOptions(merge: true)).catchError((e) => debugPrint('hb: $e'));
  }

  /// Cria o alerta. A escrita fica em fila se não houver rede (Firestore offline).
  String? createAlert({
    required String type,
    required String mode,
    required String userName,
    Position? position,
    int priorityTimeoutS = 45,
    int escalationDeadlineS = 0,
  }) {
    if (!enabled) return null;
    final ref = _db.collection('alerts').doc();
    ref.set({
      'userId': uid,
      'userName': userName,
      'type': type,
      'mode': mode,
      'priorityTimeoutS': priorityTimeoutS,
      'escalationDeadlineS': escalationDeadlineS,
      'status': 'open',
      'createdAt': FieldValue.serverTimestamp(),
      'clientTime': Timestamp.now(),
      if (position != null) 'location': _loc(position),
    }).catchError((e) => debugPrint('alert: $e'));
    return ref.id;
  }

  void updateAlert(String id, Map<String, dynamic> data) {
    if (!enabled) return;
    _db.collection('alerts').doc(id).set({...data, 'updatedAt': FieldValue.serverTimestamp()}, SetOptions(merge: true))
        .catchError((e) => debugPrint('alert upd: $e'));
  }

  Stream<Map<String, dynamic>?> watchAlert(String id) =>
      _db.collection('alerts').doc(id).snapshots().map((s) => s.data());

  /// Código de 6 algarismos para um cuidador se ligar a este utilizador
  /// no painel web. Válido 24 h.
  Future<String?> createLinkCode() async {
    if (!enabled) return null;
    final code = (100000 + Random.secure().nextInt(900000)).toString();
    try {
      await _db.collection('linkCodes').doc(code).set({
        'userId': uid,
        'createdAt': FieldValue.serverTimestamp(),
        'expiresAt': Timestamp.fromDate(DateTime.now().add(const Duration(hours: 24))),
      }).timeout(const Duration(seconds: 10));
      return code;
    } catch (e) {
      debugPrint('link: $e');
      return null;
    }
  }
}
