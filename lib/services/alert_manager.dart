import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../ble/protocol.dart';
import 'location.dart';
import 'store.dart';
import 'voice.dart';

enum AlertPhase { idle, fallCheck, sending, waiting, helpComing, noResponse }

/// Pedidos de ajuda (SOS e queda): confirmação com o utilizador, envio aos
/// cuidadores (Firebase) ou SMS, prazo de escalada e sirene na bengala.
class AlertManager extends ChangeNotifier {
  final AppState app;
  AlertManager(this.app);

  AlertPhase phase = AlertPhase.idle;
  String type = 'sos'; // sos | fall
  String message = '';
  String? alertId;
  String? helperName;
  int fallCountdown = 0;
  bool viaSms = false;

  bool fallScreenShown = false;
  bool alertScreenShown = false;

  Timer? _fallTimer;
  Timer? _escalationTimer;
  StreamSubscription<Map<String, dynamic>?>? _alertSub;

  bool get active => phase != AlertPhase.idle;
  bool get alertOpen =>
      phase == AlertPhase.sending ||
      phase == AlertPhase.waiting ||
      phase == AlertPhase.helpComing ||
      phase == AlertPhase.noResponse;

  void _set(AlertPhase p, [String? msg]) {
    phase = p;
    if (msg != null) message = msg;
    notifyListeners();
  }

  // ------------------------------------------------------------ eventos

  Future<void> onCaneEvent(CaneEvent e) async {
    switch (e.type) {
      case CaneEventType.sos:
        await raise('sos', seq: e.seq);
      case CaneEventType.possibleFall:
        await startFallCheck(seq: e.seq);
      case CaneEventType.fallConfirmed:
        await raise('fall', seq: e.seq);
      case CaneEventType.fallCancelled:
        if (phase == AlertPhase.fallCheck) {
          _endFallCheck();
          await app.voice.say('Ainda bem. Alerta cancelado.', interrupt: true);
        }
      case CaneEventType.sosCancelled:
        if (alertOpen) await cancel(fromCane: true);
      case CaneEventType.sceneRequest:
        app.requestScene();
      case CaneEventType.lowBattery:
        final p = e.param > 0 ? ', ${e.param} por cento' : '';
        await app.voice.say('Bateria da bengala fraca$p. Ponha-a a carregar quando puder.');
      case CaneEventType.sensorFault:
        await app.voice.say('Um sensor da bengala não está a responder. A deteção de obstáculos pode falhar.');
      case CaneEventType.caneDropped:
        await app.voice.say('A bengala caiu. Pode usar o botão Encontrar a bengala para a fazer apitar.');
      case CaneEventType.unknown:
        break;
    }
  }

  // --------------------------------------------------------- queda

  Future<void> startFallCheck({int? seq}) async {
    if (active) {
      if (seq != null) app.cane.send(CaneCommand.ack(seq, alertOpen ? _deadlineS(type) : 0));
      return;
    }
    if (seq != null) app.cane.send(CaneCommand.ack(seq, 0));
    type = 'fall';
    fallCountdown = app.cane.config.fallPromptS > 0 ? app.cane.config.fallPromptS : 30;
    _set(AlertPhase.fallCheck, 'A bengala caiu e está parada. Está bem?');
    app.openFallCheck();
    _fallTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      fallCountdown--;
      notifyListeners();
      if (fallCountdown <= 0) {
        t.cancel();
        if (phase == AlertPhase.fallCheck) raise('fall');
      }
    });
    unawaited(_askLoop());
  }

  Future<void> _askLoop() async {
    while (phase == AlertPhase.fallCheck) {
      await app.voice.say('A bengala caiu. Está bem? Diga: estou bem, ou: preciso de ajuda.', interrupt: true);
      if (phase != AlertPhase.fallCheck) break;
      final a = parseAnswer(await app.voice.listen(duration: const Duration(seconds: 6)));
      if (phase != AlertPhase.fallCheck) break;
      if (a == YesNo.yes) {
        await userOk();
        break;
      }
      if (a == YesNo.no) {
        await raise('fall');
        break;
      }
    }
  }

  Future<void> userOk() async {
    if (phase != AlertPhase.fallCheck) return;
    _endFallCheck();
    await app.cane.send(CaneCommand.userOk());
    await app.voice.say('Ainda bem. Alerta cancelado.', interrupt: true);
  }

  void _endFallCheck() {
    _fallTimer?.cancel();
    _fallTimer = null;
    app.voice.cancelListening();
    if (phase == AlertPhase.fallCheck) _set(AlertPhase.idle, '');
  }

  // --------------------------------------------------------- alerta

  int _deadlineS(String t) {
    final n = max(1, app.store.contacts.length);
    if (t == 'fall' && app.store.alertMode == AlertMode.priority) {
      return app.store.priorityTimeoutS * (n + 1) + 30;
    }
    return 180;
  }

  Future<void> raise(String t, {int? seq}) async {
    if (alertOpen) {
      if (seq != null) app.cane.send(CaneCommand.ack(seq, _deadlineS(type)));
      return;
    }
    _fallTimer?.cancel();
    app.voice.cancelListening();
    type = t;
    helperName = null;
    alertId = null;
    viaSms = false;
    final deadline = _deadlineS(t);
    if (seq != null) app.cane.send(CaneCommand.ack(seq, deadline));
    _set(AlertPhase.sending, t == 'sos' ? 'A pedir ajuda…' : 'Possível queda. A pedir ajuda…');
    app.openAlert();
    unawaited(app.voice.say(t == 'sos' ? 'A pedir ajuda.' : 'Possível queda. A pedir ajuda.', interrupt: true));

    final pos = await app.location.current();
    final mode = (t == 'fall' && app.store.alertMode == AlertMode.priority) ? 'priority' : 'simultaneous';
    final online = await _hasInternet() && await app.backend.ensure();

    if (online) {
      alertId = app.backend.createAlert(
        type: t,
        mode: mode,
        userName: app.store.userName,
        position: pos,
        priorityTimeoutS: app.store.priorityTimeoutS,
        escalationDeadlineS: deadline,
      );
      if (alertId != null) _watch(alertId!);
      _set(AlertPhase.waiting, 'Pedido enviado. À espera de resposta dos seus cuidadores.');
      await app.voice.say('Pedido de ajuda enviado aos seus cuidadores.');
    } else if (app.store.contacts.isNotEmpty) {
      viaSms = true;
      _set(AlertPhase.waiting, 'Sem internet. Confirme o envio do SMS aos seus contactos.');
      await _sendSms(pos);
      await app.voice.say('Sem internet. Abri uma mensagem para os seus contactos. Toque em enviar para a mandar.');
    } else {
      _set(AlertPhase.waiting, 'Não há contactos de emergência nem ligação aos cuidadores.');
      await app.voice.say('Não tem contactos de emergência configurados. Pode ligar para o 112.');
    }
    _escalationTimer?.cancel();
    _escalationTimer = Timer(Duration(seconds: deadline + 10), _noResponse);
  }

  void _watch(String id) {
    _alertSub?.cancel();
    _alertSub = app.backend.watchAlert(id).listen((d) {
      if (d == null) return;
      final s = d['status'];
      if (s == 'acknowledged' && phase != AlertPhase.helpComing) {
        final who = '${d['acknowledgedByName'] ?? ''}'.trim();
        _helpComing(who.isEmpty ? null : who);
      } else if (s == 'no_response') {
        _noResponse();
      } else if (s == 'resolved') {
        _reset();
      }
    }, onError: (e) => debugPrint('watch: $e'));
  }

  void _helpComing(String? who) {
    _escalationTimer?.cancel();
    helperName = who;
    _set(AlertPhase.helpComing, who != null ? '$who vai ajudar.' : 'Alguém vai ajudar.');
    app.cane.send(CaneCommand.helpOnTheWay());
    app.cane.send(CaneCommand.sirenOff());
    app.voice.say(who != null ? '$who recebeu o pedido e vai ajudar.' : 'Um cuidador recebeu o pedido e vai ajudar.',
        interrupt: true);
  }

  /// No modo SMS: o utilizador indica que alguém respondeu.
  void markHelpComing() => _helpComing(null);

  void _noResponse() {
    if (phase == AlertPhase.helpComing || phase == AlertPhase.noResponse || !alertOpen) return;
    _escalationTimer?.cancel();
    _set(AlertPhase.noResponse, 'Ninguém respondeu. A bengala está a tocar a sirene.');
    app.cane.send(CaneCommand.sirenOn());
    app.openAlert();
    app.voice.say('Ninguém respondeu. A bengala vai tocar a sirene. Para ligar para o 112, toque no botão Ligar 112.',
        interrupt: true);
  }

  Future<void> stopSiren() async {
    await app.cane.send(CaneCommand.sirenOff());
  }

  Future<void> cancel({bool fromCane = false}) async {
    if (phase == AlertPhase.fallCheck) {
      await userOk();
      return;
    }
    if (alertId != null) app.backend.updateAlert(alertId!, {'status': 'cancelled'});
    await app.cane.send(CaneCommand.sirenOff());
    _reset();
    await app.voice.say('Pedido de ajuda cancelado.', interrupt: true);
  }

  /// O utilizador já está bem/acompanhado: fecha o pedido.
  Future<void> finish() async {
    if (alertId != null) app.backend.updateAlert(alertId!, {'status': 'resolved'});
    await app.cane.send(CaneCommand.sirenOff());
    _reset();
  }

  void _reset() {
    _escalationTimer?.cancel();
    _fallTimer?.cancel();
    _alertSub?.cancel();
    _alertSub = null;
    alertId = null;
    helperName = null;
    viaSms = false;
    _set(AlertPhase.idle, '');
  }

  Future<void> call112() async {
    await launchUrl(Uri(scheme: 'tel', path: '112'));
  }

  Future<void> _sendSms(Position? pos) async {
    final nums = app.store.contacts.map((c) => c.phone.replaceAll(' ', '')).where((p) => p.isNotEmpty);
    final who = app.store.userName.isNotEmpty ? app.store.userName : 'Um utilizador RUMO';
    final what = type == 'sos' ? 'carregou no botão de pedido de ajuda' : 'pode ter caído';
    final where = pos != null ? ' Localização: ${LocationService.mapsLink(pos)}' : '';
    final body = 'RUMO: $who $what.$where';
    final uri = Uri.parse('sms:${nums.join(',')}?body=${Uri.encodeComponent(body)}');
    try {
      await launchUrl(uri);
    } catch (e) {
      debugPrint('sms: $e');
    }
  }

  Future<bool> _hasInternet() async {
    try {
      final r = await InternetAddress.lookup('firestore.googleapis.com').timeout(const Duration(seconds: 3));
      return r.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  @override
  void dispose() {
    _reset();
    super.dispose();
  }
}
