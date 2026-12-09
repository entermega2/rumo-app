"""Ajusta a pasta android/ gerada pelo `flutter create` para a app RUMO.

Corre na CI depois de `flutter create --platforms android .`:
  - minSdk 24 (Firebase, ML Kit, BLE)
  - permissões, serviço em primeiro plano, <queries> e nome da app no manifesto
  - copia ci/android_overlay/ por cima de android/ (MainActivity, serviço, ícone, ProGuard)
"""
import pathlib
import re
import shutil
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
ANDROID = ROOT / "android"
APP = ANDROID / "app"


def patch_gradle():
    done = False
    for name in ("build.gradle.kts", "build.gradle"):
        p = APP / name
        if not p.exists():
            continue
        s = p.read_text()
        s2 = re.sub(r"minSdk\s*=\s*flutter\.minSdkVersion", "minSdk = 24", s)
        s2 = re.sub(r"minSdkVersion\s+flutter\.minSdkVersion", "minSdkVersion 24", s2)
        s2 = re.sub(r"minSdk\s*=\s*(\d+)", lambda m: f"minSdk = {max(24, int(m.group(1)))}", s2)
        if s2 != s:
            done = True
        p.write_text(s2)
        print(f"gradle: {p.name} {'alterado' if s2 != s else 'sem alterações'}")
    if not done:
        print("AVISO: não encontrei minSdk para alterar", file=sys.stderr)


PERMS = """
    <uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.BLUETOOTH" android:maxSdkVersion="30"/>
    <uses-permission android:name="android.permission.BLUETOOTH_ADMIN" android:maxSdkVersion="30"/>
    <uses-permission android:name="android.permission.BLUETOOTH_SCAN" android:usesPermissionFlags="neverForLocation"/>
    <uses-permission android:name="android.permission.BLUETOOTH_CONNECT"/>
    <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>
    <uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION"/>
    <uses-permission android:name="android.permission.CAMERA"/>
    <uses-permission android:name="android.permission.RECORD_AUDIO"/>
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_CONNECTED_DEVICE"/>
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_LOCATION"/>
    <uses-permission android:name="android.permission.WAKE_LOCK"/>
    <uses-permission android:name="android.permission.VIBRATE"/>
    <uses-feature android:name="android.hardware.bluetooth_le" android:required="false"/>
    <uses-feature android:name="android.hardware.camera" android:required="false"/>
"""

SERVICE = """
        <service
            android:name=".KeepAliveService"
            android:exported="false"
            android:foregroundServiceType="connectedDevice|location"/>
"""

QUERIES = """
        <intent><action android:name="android.speech.RecognitionService"/></intent>
        <intent><action android:name="android.intent.action.TTS_SERVICE"/></intent>
        <intent><action android:name="android.intent.action.DIAL"/><data android:scheme="tel"/></intent>
        <intent><action android:name="android.intent.action.SENDTO"/><data android:scheme="sms"/></intent>
        <intent><action android:name="android.intent.action.VIEW"/><data android:scheme="https"/></intent>
"""


def patch_manifest():
    p = APP / "src" / "main" / "AndroidManifest.xml"
    s = p.read_text()
    if "BLUETOOTH_CONNECT" not in s:
        s = s.replace("<application", PERMS + "\n    <application", 1)
    s = re.sub(r'android:label="[^"]*"', 'android:label="RUMO"', s, count=1)
    if "KeepAliveService" not in s:
        s = s.replace("</application>", SERVICE + "    </application>", 1)
    if "RecognitionService" not in s:
        if "<queries>" in s:
            s = s.replace("<queries>", "<queries>" + QUERIES, 1)
        else:
            s = s.replace("</manifest>", "    <queries>" + QUERIES + "    </queries>\n</manifest>", 1)
    p.write_text(s)
    print("manifesto: alterado")


def copy_overlay():
    src = ROOT / "ci" / "android_overlay"
    for f in src.rglob("*"):
        if f.is_file():
            dst = ANDROID / f.relative_to(src)
            dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(f, dst)
            print(f"overlay: {dst.relative_to(ROOT)}")
    # Garante que não fica uma MainActivity em Java vinda de outro modelo.
    for java in (APP / "src" / "main").rglob("MainActivity.java"):
        java.unlink()


if __name__ == "__main__":
    if not APP.exists():
        sys.exit("android/app não existe: corra primeiro flutter create")
    patch_gradle()
    patch_manifest()
    copy_overlay()
