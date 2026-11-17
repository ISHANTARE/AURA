# Implementation Plan 02 — Security & Privacy

<!-- Maps to findings: SEC-01 through SEC-07 -->
<!-- Estimated effort: 1 day -->

---

## Task SEC-T1: Fix Release Signing (Critical)
See [Plan 01 — Task AQ-T1](./plan-01-architecture.md). Same fix, highest priority.

---

## Task SEC-T2: Fix AuraBootReceiver Exported Flag
See [Plan 01 — Task AQ-T2](./plan-01-architecture.md). Same fix.

---

## Task SEC-T3: Remove USE_EXACT_ALARM Permission
**Priority: MEDIUM | Effort: 30min | Owner: Android**

### Steps
1. Open `android/app/src/main/AndroidManifest.xml`
2. Remove or comment out:
   ```xml
   <!-- Remove this line -->
   <uses-permission android:name="android.permission.USE_EXACT_ALARM" />
   ```
3. Keep `SCHEDULE_EXACT_ALARM` (user-grantable, correct for a productivity app).
4. Verify `AlarmCapability.canScheduleExact()` still returns `true` on API 31+ devices after granting `SCHEDULE_EXACT_ALARM` in system settings.
5. Write an ADR documenting the decision (use `AURA-adr-writer` skill).

### Definition of Done
- [ ] `USE_EXACT_ALARM` removed from manifest
- [ ] `SCHEDULE_EXACT_ALARM` retained
- [ ] Exact alarm scheduling still works on API 31+, 33+, 34+ test devices
- [ ] ADR written

---

## Task SEC-T4: Add Network Security Configuration
**Priority: MEDIUM | Effort: 1h | Owner: Android**

### Steps
1. Create `android/app/src/main/res/xml/network_security_config.xml`:
   ```xml
   <?xml version="1.0" encoding="utf-8"?>
   <network-security-config>
       <!-- Block all cleartext in production -->
       <base-config cleartextTrafficPermitted="false">
           <trust-anchors>
               <certificates src="system" />
           </trust-anchors>
       </base-config>
       <!-- Allow cleartext only for local LLM (dev/debug use) -->
       <debug-overrides>
           <trust-anchors>
               <certificates src="system" />
               <certificates src="user" />
           </trust-anchors>
       </debug-overrides>
       <domain-config cleartextTrafficPermitted="true">
           <domain includeSubdomains="true">localhost</domain>
           <domain includeSubdomains="true">10.0.2.2</domain>
           <domain includeSubdomains="true">127.0.0.1</domain>
       </domain-config>
   </network-security-config>
   ```
2. Reference in `AndroidManifest.xml`:
   ```xml
   <application
       android:networkSecurityConfig="@xml/network_security_config"
       ...>
   ```
3. Verify HTTPS to Gemini API works in release build.
4. Verify HTTP to local Ollama (`http://10.0.2.2:11434`) works in debug build.

### Definition of Done
- [ ] `network_security_config.xml` created
- [ ] Referenced in manifest
- [ ] HTTPS AI calls work in release build
- [ ] Local LLM HTTP works in debug mode only

---

## Task SEC-T5: Audit Git History for .env Credentials
**Priority: HIGH | Effort: 30min | Owner: Developer**

### Steps
1. Run git history audit:
   ```bash
   git log --all --full-history -- .env
   git log --all --full-history -- "*.env"
   git log --all -S "GEMINI_API_KEY" --source --all
   ```
2. If any commits show `.env` content with real keys:
   - Immediately rotate all API keys with the affected providers (Gemini, OpenRouter, etc.)
   - Use `git-filter-repo` to purge the commit:
     ```bash
     pip install git-filter-repo
     git filter-repo --path .env --invert-paths
     git push --force-with-lease origin main
     ```
3. Add a pre-commit hook to prevent future accidents:
   ```bash
   # .git/hooks/pre-commit
   if git diff --cached --name-only | grep -q '\.env$'; then
     echo "ERROR: .env file staged for commit. Remove it."
     exit 1
   fi
   ```

### Definition of Done
- [ ] Git history confirmed clean of real credentials
- [ ] Pre-commit hook installed
- [ ] If keys found: rotated and history purged
