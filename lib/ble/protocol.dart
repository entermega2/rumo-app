// Protocolo BLE da RUMO Smart Cane (serviço GATT próprio).
// A especificação completa para o firmware está em docs/GATT.md.

class RumoUuids {
  static const _tail = '-4000-8000-53454e53454c'; // "SENSEL"
  static const service = '52554d4f-0000$_tail'; // "RUMO"
  static const status = '52554d4f-0001$_tail';
  static const events = '52554d4f-0002$_tail';
  static const config = '52554d4f-0003$_tail';
  static const commands = '52554d4f-0004$_tail';
  static const sensors = '52554d4f-0005$_tail';
}

int _u16(List<int> v, int i) => v[i] | (v[i + 1] << 8);

enum CaneMode { active, compassLock, sleep, charging, sos, fallCheck, lowPower, unknown }

class CaneStatus {
  final int battery;
  final bool charging;
  final bool compassLock;
  final bool sensorFault;
  final bool lowBattery;
  final CaneMode mode;

  const CaneStatus({
    required this.battery,
    this.charging = false,
    this.compassLock = false,
    this.sensorFault = false,
    this.lowBattery = false,
    this.mode = CaneMode.active,
  });

  /// [0] bateria %, [1] flags (b0 a carregar, b1 compass lock, b2 falha de sensor,
  /// b3 bateria fraca), [2] estado.
  static CaneStatus? parse(List<int> v) {
    if (v.length < 3) return null;
    final f = v[1];
    final m = v[2] < CaneMode.values.length - 1 ? CaneMode.values[v[2]] : CaneMode.unknown;
    return CaneStatus(
      battery: v[0].clamp(0, 100),
      charging: f & 0x01 != 0,
      compassLock: f & 0x02 != 0,
      sensorFault: f & 0x04 != 0,
      lowBattery: f & 0x08 != 0,
      mode: m,
    );
  }
}

class SensorReading {
  final int? frontMm;
  final int? topMm;
  const SensorReading(this.frontMm, this.topMm);

  /// [0..1] distância à frente (mm, LE), [2..3] distância em cima. 0xFFFF = sem eco.
  static SensorReading? parse(List<int> v) {
    if (v.length < 4) return null;
    int? d(int raw) => raw == 0xFFFF || raw == 0 ? null : raw;
    return SensorReading(d(_u16(v, 0)), d(_u16(v, 2)));
  }
}

enum CaneEventType {
  sos(1),
  possibleFall(2),
  fallConfirmed(3),
  fallCancelled(4),
  sceneRequest(5),
  lowBattery(6),
  sensorFault(7),
  sosCancelled(8),
  caneDropped(9),
  unknown(0);

  final int code;
  const CaneEventType(this.code);
  static CaneEventType from(int c) =>
      CaneEventType.values.firstWhere((e) => e.code == c, orElse: () => CaneEventType.unknown);

  bool get isSafety =>
      this == sos || this == possibleFall || this == fallConfirmed;
}

class CaneEvent {
  final int seq;
  final CaneEventType type;
  final int param;
  const CaneEvent(this.seq, this.type, this.param);

  /// [0] número de sequência, [1] tipo, [2..3] parâmetro (LE).
  static CaneEvent? parse(List<int> v) {
    if (v.length < 2) return null;
    final p = v.length >= 4 ? _u16(v, 2) : 0;
    return CaneEvent(v[0], CaneEventType.from(v[1]), p);
  }
}

class CaneConfig {
  int vibration; // 0..100 %
  int frontCm; // distância de aviso à frente
  int topCm; // distância de aviso em cima
  int buzzer; // 0..100 %
  int fallPromptS; // tempo da pergunta "está bem?" na bengala
  bool topSensor;
  bool haptics;

  CaneConfig({
    this.vibration = 70,
    this.frontCm = 250,
    this.topCm = 150,
    this.buzzer = 80,
    this.fallPromptS = 30,
    this.topSensor = true,
    this.haptics = true,
  });

  CaneConfig copy() => CaneConfig(
        vibration: vibration,
        frontCm: frontCm,
        topCm: topCm,
        buzzer: buzzer,
        fallPromptS: fallPromptS,
        topSensor: topSensor,
        haptics: haptics,
      );

  List<int> toBytes() => [
        vibration.clamp(0, 100),
        frontCm & 0xFF,
        (frontCm >> 8) & 0xFF,
        topCm & 0xFF,
        (topCm >> 8) & 0xFF,
        buzzer.clamp(0, 100),
        fallPromptS.clamp(0, 255),
        (topSensor ? 0x01 : 0) | (haptics ? 0x02 : 0),
      ];

  static CaneConfig? parse(List<int> v) {
    if (v.length < 8) return null;
    return CaneConfig(
      vibration: v[0],
      frontCm: _u16(v, 1),
      topCm: _u16(v, 3),
      buzzer: v[5],
      fallPromptS: v[6],
      topSensor: v[7] & 0x01 != 0,
      haptics: v[7] & 0x02 != 0,
    );
  }
}

class CaneCommand {
  static const ackEventOp = 0x01;
  static const helpOnTheWayOp = 0x02;
  static const sirenOnOp = 0x03;
  static const sirenOffOp = 0x04;
  static const findCaneOp = 0x05;
  static const userOkOp = 0x06;
  static const testVibrationOp = 0x07;
  static const compassLockOp = 0x08;

  /// Confirma um evento; [deadlineS] é o prazo da escalada (0 = sem escalada).
  static List<int> ack(int seq, int deadlineS) =>
      [ackEventOp, seq & 0xFF, deadlineS & 0xFF, (deadlineS >> 8) & 0xFF];
  static List<int> helpOnTheWay() => [helpOnTheWayOp];
  static List<int> sirenOn() => [sirenOnOp];
  static List<int> sirenOff() => [sirenOffOp];
  static List<int> findCane() => [findCaneOp];
  static List<int> userOk() => [userOkOp];
  static List<int> testVibration(int motorMask) => [testVibrationOp, motorMask & 0x0F];
  static List<int> compassLock(bool on) => [compassLockOp, on ? 1 : 0];
}
