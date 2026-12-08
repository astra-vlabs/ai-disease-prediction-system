# Release & Signing — AI-DP Android

## App icon

The launcher icon is generated from `assets/logo.png` (1254×1254) by
[`flutter_launcher_icons`](https://pub.dev/packages/flutter_launcher_icons),
configured in `pubspec.yaml`. Regenerate after changing the logo:

```bash
flutter pub get
dart run flutter_launcher_icons
```

This writes Android mipmaps (all densities + an adaptive icon with a white
background), iOS app icons, web icons and a Windows `.ico`. The manifest points at
`@mipmap/launcher_icon`; the home-screen label is `AI-DP`.

## Android networking requirements (release builds)

Two settings live in `android/app/src/main/AndroidManifest.xml` and are **essential** —
without them a release APK cannot reach any server, while debug builds work fine:

1. **`android.permission.INTERNET`** — Flutter's template only puts this in the
   *debug* and *profile* manifests. Release merges `main/` only, so it must be
   declared there or every request fails as "server unreachable".
2. **`android:networkSecurityConfig="@xml/network_security_config"`** — Android 9+
   blocks cleartext HTTP. The config permits it because the API is served over plain
   `http://` on a LAN. Set `cleartextTrafficPermitted="false"` once you front the API
   with TLS.

## Serving the API to phones

The phone must reach the host machine, so bind all interfaces — the uvicorn default
(`127.0.0.1`) is only reachable from the host itself:

```bash
cd api && python -m uvicorn main:app --host 0.0.0.0 --port 8000
```

Then in the app's **Server settings**, enter `http://<host-LAN-IP>:8000`. Find the IP
with `ipconfig` (Windows) or `ip addr` (Linux). Verify from the host first:

```bash
curl http://<host-LAN-IP>:8000/health     # expect {"status":"ok",...}
```

If that works from the host but not the phone, allow inbound TCP 8000 through the
host firewall.

## Pointing the app at a server

The API address is **configurable at runtime** — a shipped APK does not need
rebuilding to talk to a different host. In the app:

- **Login screen** → gear icon (top right), or the **Set server address** button that
  appears when the server can't be reached
- **Home** → profile avatar → **Server settings** (patients: ⋮ menu → Server settings)
- **Offline banner** → server icon

Enter the address, **Test connection**, then **Save**. It is persisted on the device.
`http://` is added if omitted and a trailing slash is trimmed. **Reset to default**
restores the build-time value.

On a physical phone, use the host machine's LAN address (e.g.
`http://192.168.1.10:8000`) — `localhost` on a phone means the phone itself. On the
Android emulator use `http://10.0.2.2:8000`.

The build-time default can still be set with
`flutter build apk --release --dart-define=API_BASE=http://host:8000`.

Risk screening runs on-device and works with no server at all.

## Signing

Release builds are signed with a keystore checked in **only locally** — the keystore
and its credentials are git-ignored (`app/android/key.properties`, `*.jks`).

| Item | Value |
|---|---|
| Keystore | `app/android/aidp-release.jks` (PKCS12) |
| Alias | `aidp` |
| Store / key password | `aidp2026release` |
| Algorithm | RSA 2048, valid 10000 days |
| SHA-256 fingerprint | `F9:AB:F5:3F:F4:5B:C8:33:A4:A8:41:9F:13:B7:D5:6B:FC:51:53:CD:CE:62:7A:21:1D:67:B1:FC:22:39:A6:8D` |

> **Back this keystore up.** Android requires every future update of the app to be
> signed with the same key. Losing it means you cannot ship updates under the same
> package name (`com.telone.aidp.aidp`).

`android/app/build.gradle.kts` loads `key.properties` and applies it to the `release`
build type. If `key.properties` is missing (e.g. a fresh clone), the build falls back
to debug signing so `flutter run` still works.

Recreate the keystore if needed:

```bash
keytool -genkeypair -v -keystore app/android/aidp-release.jks -storetype PKCS12 \
  -keyalg RSA -keysize 2048 -validity 10000 -alias aidp \
  -dname "CN=AI-DP, OU=Telone, O=Telone, L=Harare, S=Harare, C=ZW"
```

## Building

```bash
flutter build apk --release          # single signed APK  -> build/app/outputs/flutter-apk/app-release.apk
flutter build apk --split-per-abi    # smaller per-architecture APKs
flutter build appbundle --release    # .aab for Google Play
```

Release builds run R8 (`isMinifyEnabled` + `isShrinkResources`); keep rules in
`android/app/proguard-rules.pro` when adding plugins.

## Verifying the signature

```bash
apksigner verify --print-certs -v build/app/outputs/flutter-apk/app-release.apk
```
Expect `Verified using v2 scheme: true` and the SHA-256 above. minSdk is 24, and APK
Signature Scheme v2 is supported from API 24, so v2-only signing is correct here.

## Size note

The APK is ~55 MB, largely because the on-device diabetes random-forest model
(`assets/models/diabetes.json`, ~3.9 MB) ships with the app alongside Flutter's native
libraries for every ABI. `--split-per-abi` cuts this substantially per device.
