# Part 02 — Security & Privacy Findings

<!-- Audit scope: keystore, manifest permissions, IPC, data handling, network -->

---

## Finding SEC-01 — Release Build Signed With Debug Keystore
**Severity: CRITICAL (Release Blocker)**

`android/app/build.gradle.kts` line 34: `signingConfig = signingConfigs.getByName("debug")`.

The debug keystore at `~/.android/debug.keystore` uses a predictable password (`android`), is world-readable, and is typically version-controlled by accident. Any release APK signed this way:
- Cannot be uploaded to Google Play Store (rejects debug-signed artifacts)
- Cannot be upgraded over a Play-signed version (certificate mismatch causes install failure)
- Exposes the signing key to anyone with access to the developer's home directory

**Required Fix:**
```bash
# 1. Generate production keystore (store OUTSIDE the repo)
keytool -genkey -v -keystore ~/.keystores/aura-release.jks \
  -alias aura -keyalg RSA -keysize 4096 -validity 10000

# 2. Create android/key.properties (add to .gitignore)
storePassword=<password>
keyPassword=<password>
keyAlias=aura
storeFile=/path/to/aura-release.jks

# 3. Update build.gradle.kts
val keyProps = Properties()
keyProps.load(FileInputStream(rootProject.file("key.properties")))
signingConfigs {
    create("release") {
        keyAlias = keyProps["keyAlias"] as String
        keyPassword = keyProps["keyPassword"] as String
        storeFile = file(keyProps["storeFile"] as String)
        storePassword = keyProps["storePassword"] as String
    }
}
buildTypes {
    release {
        signingConfig = signingConfigs.getByName("release")
    }
}
```

---

## Finding SEC-02 — AuraBootReceiver Exported Flag Discrepancy
**Severity: MEDIUM**

`AndroidManifest.xml` declares `AuraBootReceiver` with `android:exported="true"`. The architecture specification document correctly states it should be `android:exported="false"`.

With `exported=true`, any app on the device (including malicious ones) can broadcast `BOOT_COMPLETED` to AURA's receiver, triggering overlay service restart and alarm resynchronization without user intent.

**Required Fix:**
```xml
<receiver
    android:name=".AuraBootReceiver"
    android:exported="false">   <!-- was "true" -->
    <intent-filter>
        <action android:name="android.intent.action.BOOT_COMPLETED" />
        <action android:name="android.intent.action.QUICKBOOT_POWERON" />
    </intent-filter>
</receiver>
```
Note: `BOOT_COMPLETED` from the Android system is always delivered regardless of the `exported` flag.

---

## Finding SEC-03 — Dual Exact Alarm Permission Declaration
**Severity: MEDIUM**

The manifest declares both `SCHEDULE_EXACT_ALARM` and `USE_EXACT_ALARM`:
```xml
<uses-permission android:name="android.permission.SCHEDULE_EXACT_ALARM" />
<uses-permission android:name="android.permission.USE_EXACT_ALARM" />
```

`USE_EXACT_ALARM` (API 33+) is only granted to specific app categories (alarm clocks, calendar apps). For a general-purpose productivity app, Google Play may reject this permission or remove it at review, causing the app to fall back to `SCHEDULE_EXACT_ALARM` anyway. Including both creates confusion. The `AlarmCapability` diagnostic code correctly handles the API-level fallback, but the manifest should only declare `SCHEDULE_EXACT_ALARM` unless the developer intends to formally claim the alarm clock category.

**Required Fix:** Remove `USE_EXACT_ALARM` unless formally applying for the Alarm Clock app category on Play. Document this decision as an ADR.

---

## Finding SEC-04 — No Network Security Config File
**Severity: MEDIUM**

`AndroidManifest.xml` does not reference a `network_security_config.xml`. The architecture doc states `android:usesCleartextTraffic="false"` is enforced, but this attribute is not visible in the manifest. Without an explicit Network Security Config:
- The default Android policy allows cleartext for API levels below 28
- Local LLM preset (`http://10.0.2.2:11434/v1`) uses HTTP, which would be blocked in production but silently allowed in debug builds

**Required Fix:**
1. Add `android/app/src/main/res/xml/network_security_config.xml`:
```xml
<?xml version="1.0" encoding="utf-8"?>
<network-security-config>
    <base-config cleartextTrafficPermitted="false">
        <trust-anchors>
            <certificates src="system" />
        </trust-anchors>
    </base-config>
    <domain-config cleartextTrafficPermitted="true">
        <domain includeSubdomains="true">localhost</domain>
        <domain includeSubdomains="true">10.0.2.2</domain>
    </domain-config>
</network-security-config>
```
2. Reference it in `<application android:networkSecurityConfig="@xml/network_security_config">`.

---

## Finding SEC-05 — In-Memory API Key Exposure (Accepted Risk, Needs Documentation)
**Severity: LOW (Documented)**

The security threat model correctly identifies that API keys, once decrypted from Android Keystore into the Dart VM heap, exist as immutable `String` objects that cannot be zeroed. On rooted devices or with a debugger attached, these can be read from process memory.

The current mitigations (transient scoping, zero logging, obfuscated release builds) are appropriate and aligned with industry practice.

**Required Action:** No code change required. Ensure the beta tester onboarding documentation explicitly states:
> "AURA stores AI API keys using Android Keystore encryption. On rooted devices, in-memory key exposure is an accepted residual risk."

---

## Finding SEC-06 — No Certificate Pinning for AI Endpoints
**Severity: LOW**

All LLM API calls use the system certificate store with no pinning. A compromised system CA or a corporate MITM proxy could intercept API key credentials in the Authorization header.

**Impact:** Low for consumer devices; higher for enterprise/educational deployments using network proxies.

**Required Fix (Recommended for production):** Implement certificate pinning for known provider endpoints (Gemini, OpenRouter) using OkHttp's `CertificatePinner` or Network Security Config `pin-set`. Use a pin rotation strategy.

---

## Finding SEC-07 — .env File Contains API Keys But Is Gitignored
**Severity: LOW (Correctly Handled)**

`.gitignore` correctly excludes `.env` from version control. The `.env.example` file exists and documents the required variables without real values.

**Verification required:** Confirm that the CI/CD pipeline does NOT inject `.env` into build artifacts and that no `.env` file with real credentials was ever committed (run `git log --all --full-history -- .env`).
