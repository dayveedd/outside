# Outside — Privacy-First Hybrid AI Micro-Learning

> **#BuildHybridAI 2026 Submission** — Built with **Firebase AI Logic**, **Android Gemini Nano (AICore)**, **Apple Foundation Models (iOS)**, and **Gemini 3.8 Flash** in Flutter.

**Outside** delivers one thoughtfully crafted, cross-disciplinary lesson every day to help readers step outside their cognitive echo chambers. With **Firebase AI Logic Hybrid Inference**, personal reflection coaching and offline lesson comprehension run **locally on-device** whenever available, while deep world-grounded synthesis and structured custom lessons seamlessly route to **Gemini in the cloud**—protected by **Firebase App Check**.

---

## Hybrid AI Architecture

```
Flutter UI (Daily Lesson • Reflection Modal • Blindspot Bridge • Settings Inspector)
        │
        ▼
  HybridAIService (lib/core/services/hybrid_ai_service.dart)
        ├── On-Device / Hybrid Channel ("com.outside.outside/hybrid_ai")
        │     ├── Android (MainActivity.kt):
        │     │     Firebase AI Logic (`firebase-ai` + `firebase-ai-ondevice`)
        │     │     OnDeviceConfig(InferenceMode.PREFER_ON_DEVICE)
        │     │     Gemini Nano (AICore) ──► Auto Cloud Fallback (gemini-3.8-flash)
        │     └── iOS (AppDelegate.swift):
        │           Apple Foundation Models (`SystemLanguageModel` / `LanguageModelSession`)
        │           ──► Auto Cloud Fallback via Firebase AI Logic (`firebase_ai`)
        └── Cloud-Grounded & Structured JSON (`firebase_ai` + `firebase_app_check`)
              ├── Google Search Grounding (`Tool.googleSearch()`)
              └── Structured JSON Schema (`GenerationConfig(responseSchema: ...)`)
```

---

## Key Hybrid AI Features

1. **Private Socratic Reflection Coach (`PREFER_ON_DEVICE`)**
   - Inside the Daily Reflection modal, users can tap **Private Socratic Nudge**.
   - Runs locally via **Gemini Nano** or **Apple Foundation Models** so intimate journal reflections stay on-device whenever supported, falling back to Gemini Cloud automatically on unsupported hardware.
2. **Hybrid AI Lesson Lens (Dual-Mode)**
   - **ELI5 & Analogy** (`PREFER_ON_DEVICE`) & **Devil's Advocate** (`PREFER_ON_DEVICE`): Instant, offline-capable comprehension lenses right on the daily lesson card.
   - **Live World Context** (`ONLY_IN_CLOUD`): Uses Firebase AI Logic with **Google Search grounding** to connect timeless concepts to current events.
3. **Echo-Chamber Blindspot Bridge (2-Stage Privacy-Preserving Hybrid Pipeline)**
   - **Stage 1 (On-Device Preferred):** Locally analyzes the user's private reflections and extracts only **3 anonymized curiosity tags** (stripping names, quotes, and personal details).
   - **Stage 2 (Cloud Structured JSON):** Sends only the anonymized tags + detected blindspot category to **Gemini 3.8 Flash** to synthesize a custom cross-disciplinary **Bridge Lesson** connecting what the user loves with a domain they usually avoid.
4. **Live Hybrid Telemetry & Engine Inspector**
   - Every AI response renders a live source pill (`⚡ On-Device • Latency` vs `☁️ Cloud • Latency`).
   - **Settings → Hybrid AI Engine** displays real-time local model availability and lets you switch routing modes (`Auto (Hybrid)`, `On-Device Only`, `Cloud Only`) for testing offline execution and fallback.

---

## Setup & Running Locally

### Prerequisites
- Flutter SDK (`^3.10.8`)
- Firebase project with **Firebase AI Logic (Gemini Developer API)** and **Firebase App Check** enabled:
  ```bash
  npx -y firebase-tools@latest init ailogic
  ```
- Android: `minSdk 26+` (Gemini Nano via AICore supported on Pixel 9 / AICore-enabled devices; automatic cloud fallback on all other devices).
- iOS: `iOS 15+` (Apple Foundation Models on iOS 26+ Apple Intelligence devices; automatic cloud fallback on all other devices).

### Run
```bash
flutter pub get
flutter test
flutter run
```

---

## License

MIT License — see [LICENSE](LICENSE).
