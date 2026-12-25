#!/usr/bin/env python3
"""One-time setup for Tether.

Generates the android/ and ios/ folders with `flutter create`, then applies the
native settings flutter_local_notifications needs for real alarms:
  * Android: exact-alarm, boot, full-screen-intent permissions, the plugin's
    receivers, lock-screen alarm flags, compileSdk 37 and core library desugaring.
  * iOS: notification-center delegate in AppDelegate.swift.

Safe to run more than once (each patch checks whether it is already applied).
Usage:  python3 tool/setup.py
"""
import re
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def step(msg):
    print(f"\n▸ {msg}")


def warn(msg):
    print(f"  ! {msg}")


def run_flutter_create():
    flutter = shutil.which("flutter")
    if not flutter:
        sys.exit("Flutter isn't on your PATH. Install Flutter 3.44+ and run this again.")
    step("Generating platform folders (existing lib/ and test/ files are kept)")
    subprocess.run(
        [flutter, "create", "--org", "com.tether", "--project-name", "tether",
         "--platforms", "android,ios", "."],
        cwd=ROOT, check=True, shell=(sys.platform == "win32"))


PERMISSIONS = """    <!-- Tether: alarms & reminders -->
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
    <uses-permission android:name="android.permission.VIBRATE"/>
    <uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>
    <uses-permission android:name="android.permission.USE_FULL_SCREEN_INTENT"/>
    <uses-permission android:name="android.permission.USE_EXACT_ALARM"/>
    <uses-permission android:name="android.permission.SCHEDULE_EXACT_ALARM" android:maxSdkVersion="32"/>
"""

RECEIVERS = """
        <!-- Tether: flutter_local_notifications receivers -->
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver" />
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED"/>
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
                <action android:name="android.intent.action.QUICKBOOT_POWERON" />
                <action android:name="com.htc.intent.action.QUICKBOOT_POWERON"/>
            </intent-filter>
        </receiver>
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ActionBroadcastReceiver" />
"""


def patch_manifest(path: Path):
    step(f"Patching {path.relative_to(ROOT)}")
    s = path.read_text(encoding="utf-8")
    if "Tether: alarms" not in s:
        s = re.sub(r"(\s*<application\b)", "\n" + PERMISSIONS.rstrip("\n") + r"\1", s, count=1)
    if "ScheduledNotificationReceiver" not in s:
        s = s.replace("</application>", RECEIVERS + "    </application>", 1)
    if "android:showWhenLocked" not in s:
        s = re.sub(r'(<activity\b[^>]*?android:name="\.MainActivity")',
                   r'\1\n            android:showWhenLocked="true"\n            android:turnScreenOn="true"', s, count=1)
    path.write_text(s, encoding="utf-8")


def patch_gradle(path: Path):
    step(f"Patching {path.relative_to(ROOT)}")
    s = path.read_text(encoding="utf-8")
    kts = path.suffix == ".kts"
    # compileSdk 37 (required by flutter_local_notifications 23)
    s, n = re.subn(r"compileSdk(Version)?\s*=?\s*[\w.]+", "compileSdk = 37" if kts else "compileSdk 37", s, count=1)
    if n == 0:
        warn("couldn't find compileSdk; set it to 37 by hand")
    # desugaring
    if "oreLibraryDesugaringEnabled" not in s:
        flag = "isCoreLibraryDesugaringEnabled = true" if kts else "coreLibraryDesugaringEnabled true"
        s, n = re.subn(r"(compileOptions\s*\{)", r"\1\n        " + flag, s, count=1)
        if n == 0:
            warn("couldn't find compileOptions; enable core library desugaring by hand")
    if "desugar_jdk_libs" not in s:
        dep = ('    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")' if kts
               else "    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'")
        if re.search(r"^dependencies\s*\{", s, flags=re.M):
            s = re.sub(r"^(dependencies\s*\{)", r"\1\n" + dep, s, count=1, flags=re.M)
        else:
            s = s.rstrip() + "\n\ndependencies {\n" + dep + "\n}\n"
    path.write_text(s, encoding="utf-8")


def patch_app_delegate(path: Path):
    step(f"Patching {path.relative_to(ROOT)}")
    s = path.read_text(encoding="utf-8")
    if "UNUserNotificationCenter.current().delegate" in s:
        return
    if "import UserNotifications" not in s:
        s = s.replace("import UIKit", "import UIKit\nimport UserNotifications", 1)
    s, n = re.subn(r"(\n(\s*)return super\.application\()",
                   r"\n\2UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate\1",
                   s, count=1)
    if n == 0:
        warn("couldn't place the notification delegate; see README → iOS")
    path.write_text(s, encoding="utf-8")


def main():
    if "--patch-only" not in sys.argv:
        run_flutter_create()
    manifest = ROOT / "android/app/src/main/AndroidManifest.xml"
    if manifest.exists():
        patch_manifest(manifest)
    else:
        warn("AndroidManifest.xml not found")
    for name in ("build.gradle.kts", "build.gradle"):
        g = ROOT / "android/app" / name
        if g.exists():
            patch_gradle(g)
            break
    else:
        warn("android/app/build.gradle(.kts) not found")
    delegate = ROOT / "ios/Runner/AppDelegate.swift"
    if delegate.exists():
        patch_app_delegate(delegate)
    print("\n✓ Done. Next:  flutter pub get  →  flutter run")


if __name__ == "__main__":
    main()
