# Meetra

**Find study partners, form study groups, and learn together in real time.**

Meetra (formerly StudySync) is a Flutter + Firebase platform that matches university students by subjects, semester and availability, then gives each group the tools to study together: chat, voice and video calls, shared notes and an AI study assistant. A separate admin console handles moderation.

> 📸 _Screenshots coming soon. Add images to a `screenshots/` folder and link them here._

## ✨ Features

### Student app
- **Partner matching** by university, semester, subjects, study goals and availability
- **Study groups** with join requests and approval by the group owner
- **Real-time group chat** built on Firestore `snapshots()` streams
- **Voice and video calls** with WebRTC (TURN servers via Metered)
- **Study sessions** scheduling for each group
- **Notes sharing**: upload PDFs, images and files (Cloudinary) and share secure links
- **AI Study Assistant** powered by the Gemini API
- **In-app and local notifications** for messages, requests and sessions
- Profile with university, semester, subjects and goals

### Admin console
- Admin-only login (checked against the `admins` collection or a user role)
- User management: warnings, suspensions and report review
- Group, chat and notes moderation
- Live view of active study sessions
- Broadcast announcements to all students

## 🛠️ Tech Stack

| Area | Tools |
|---|---|
| App | Flutter, Dart 3, Riverpod |
| Backend | Firebase Auth, Cloud Firestore, Firestore Security Rules |
| Real-time calls | flutter_webrtc, Metered TURN |
| File storage | Cloudinary |
| AI | Google Gemini API |
| Other | flutter_local_notifications, file_picker, image_picker, record, audioplayers |

## 📂 Project Structure

```
Meetra/
├── student_app/          # Main app for students
├── admin_app/            # Moderation console for admins
├── study_finder_shared/  # Shared models (UserModel, groups, notes, ...)
└── firestore.rules       # Firestore security rules
```

## 🚀 Getting Started

### Prerequisites
- Flutter SDK (Dart 3.11 or newer)
- A Firebase project with Authentication (email/password) and Cloud Firestore enabled
- A Cloudinary account with an unsigned upload preset
- Optional: a Gemini API key and a Metered TURN account for calls

### 1. Clone and install
```bash
git clone https://github.com/NumanSultan1/Meetra.git
cd Meetra
(cd study_finder_shared && flutter pub get)
(cd student_app && flutter pub get)
(cd admin_app && flutter pub get)
```

### 2. Connect your Firebase project
```bash
dart pub global activate flutterfire_cli
cd student_app && flutterfire configure
cd ../admin_app && flutterfire configure
```
Then deploy the security rules:
```bash
firebase deploy --only firestore:rules
```

### 3. Add your keys
Keep API keys out of source control. Pass them at build time, for example:
```bash
flutter run --dart-define=GEMINI_API_KEY=your_key
```

### 4. Run
```bash
cd student_app && flutter run   # student app
cd admin_app && flutter run     # admin console
```

## 🗺️ Roadmap
- Screenshots and a short demo video
- Move all API keys to `--dart-define` / server-side
- Push notifications with Firebase Cloud Messaging
- Smarter matching based on past sessions

## 👤 Author

**Syed Numan Shah**, BS Computer Science, COMSATS University Islamabad (Wah Campus)
GitHub: [@NumanSultan1](https://github.com/NumanSultan1)
