# AURA Privacy Policy

**Effective Date:** October 31, 2026  
**Last Updated:** November 2, 2026  

AURA ("we", "us", or "our") is designed from the ground up as a **privacy-first, offline-first personal assistant**. Your personal life and daily thoughts belong strictly to you.

---

### 1. Data Collection & Local Storage
- **On-Device Storage:** All tasks, reminders, alarms, notes, and workspaces are stored exclusively in an encrypted or sandboxed local SQLite database on your device using Drift ORM.
- **No Developer Telemetry:** AURA operates without user analytics, tracker SDKs, or background telemetry. We do not operate remote databases that collect or store your personal information.

---

### 2. Audio & Speech Processing
- **Voice Transcription:** Audio captured via the microphone is transcribed on-device using the native Android `SpeechRecognizer` API.
- **Audio Disposal:** Raw microphone audio is processed in memory and never written to disk or transmitted to our servers.

---

### 3. Artificial Intelligence & Third-Party APIs
- **User-Configured AI Keys:** You provide your own API key (e.g., Google Gemini, OpenRouter, Groq). This key is stored securely in your device's Android Keystore via `FlutterSecureStorage`.
- **API Payloads:** When online, transcribed text is sent directly from your device to your selected AI provider endpoint exclusively to parse dates, times, and task intent. We have no intermediary server intercepting or inspecting this traffic.

---

### 4. Permissions
AURA requests the following Android runtime permissions:
- **Microphone (`RECORD_AUDIO`):** Required to capture your voice commands.
- **Notifications (`POST_NOTIFICATIONS`):** Required to alert you of scheduled tasks and alarms.
- **Exact Alarms (`SCHEDULE_EXACT_ALARM`):** Required for critical, time-accurate alarm firing.
- **Display Over Other Apps (`SYSTEM_ALERT_WINDOW`):** Optional, used to display the floating orb for one-tap system-wide voice capture.

---

### 5. Contact
For questions regarding this policy or the application:
- **Author:** Ishan Tare
- **Repository:** https://github.com/ISHANTARE

