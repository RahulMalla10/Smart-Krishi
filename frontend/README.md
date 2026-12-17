# Smart Krishi 🌾

Smart Agriculture Advisor for Nepali farmers — featuring offline-first crop advice, disease detection, market placement, and localized weather alerts.

Backend setup and API documentation are maintained in the project-root [README](../README.md).

## Features
- **Offline-First Crop Advice**: Read and follow stage-by-stage instructions without internet connectivity.
- **Disease Detection**: Take or upload a leaf photo for on-device plant and disease identification, with confidence, disease information, and practical treatment guidance.
- **Phonetic Nepali Input**: Type in romanized transliteration (e.g., `golbheda`) and watch it turn into Devanagari in real time.
- **Market & Sales**: Sell farm produce directly and view seller analytics.
- **Weather Alerts**: Real-time notifications and advisory warnings depending on temperature, humidity, and wind.

---

## Getting Started

### Prerequisites
- **Flutter SDK**: Ensure you have Flutter installed (compatible with Dart `^3.8.0`).
- **FastAPI backend**: See the project-root README for database and provider configuration.

### Installation & Setup

1. **Clone the repository**:
   ```bash
   git clone https://github.com/RahulMalla10/E-Agro.git
   cd E-Agro
   ```

2. **Configure the API URL**:
   Set `API_BASE_URL` in `.env.client` or pass it as `--dart-define`:
   ```bash
   flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000
   ```
   The backend terminal displays development OTPs. Keep API secrets in `backend/.env`, never in the Flutter client.

3. **Get Dependencies**:
   ```bash
   flutter pub get
   ```

   The ONNX model, external weights, and class labels are bundled in `assets/models/`. Native Android, iOS, and macOS scans run offline. Web loads the pinned ONNX Runtime Web script from jsDelivr and therefore needs network access to initialize the runtime.
   The model emits 38 class scores, while the supplied label file names 34 classes. Unnamed outputs are explicitly reported as unmapped instead of being given a guessed plant or disease. For accurate naming of every model output, replace `class_names.json` with the exact ordered 38-label mapping used to train the model.

4. **Run the Application**:
   ```bash
   flutter devices
   flutter run -d DEVICE_ID
   ```
   Replace `DEVICE_ID` with the ID shown by `flutter devices` (for example, `chrome` or `macos`).

### Supported targets

- **Android**: Android 7.0 (API 24) or newer. Connect a device with USB debugging enabled or start an Android emulator in Android Studio, then choose its ID from `flutter devices`.
- **iOS**: Install Xcode, accept its license, install iOS Simulator runtimes, and run `open -a Simulator`. A physical iPhone also needs Developer Mode and an Apple signing team configured in Xcode. The app requires iOS 16 or newer.
- **macOS**: Run `flutter run -d macos` on macOS 14 or newer.
- **Web**: Run `flutter run -d chrome`. Camera access requires localhost or an HTTPS deployment. The Web SQLite backend uses IndexedDB and is initialized by the app; if its WASM files need regeneration after a dependency update, run `dart run sqflite_common_ffi_web:setup`.

---

## Project Structure
- `lib/core/`: Contains shared configuration, local database (SQLite), routing, security wrappers, and utility components.
- `lib/features/`: Contains feature modules (auth, crop advisor, disease detection, seller analytics, trading, weather).
