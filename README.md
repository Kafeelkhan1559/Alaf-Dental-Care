<<<<<<< HEAD
# Alaf-Dental-Care
=======
# MedFlow Clinic OS — Flutter + Firebase

A role-based clinic access app with two screens:
1. **Role Selection** — choose Doctor or Clinic Admin / Receptionist
2. **Login** — Firebase Authentication (email/password)

---

## Project Structure

```
lib/
├── main.dart                        # App entry, Firebase init, routes
├── theme/
│   └── app_theme.dart               # Colors, typography, input styles
├── models/
│   └── user_role.dart               # UserRole enum (doctor / admin)
├── services/
│   └── auth_service.dart            # Firebase Auth wrapper
└── screens/
    ├── role_selection_screen.dart   # Screen 1: Choose role
    ├── login_screen.dart            # Screen 2: Sign in
    └── dashboard_screen.dart        # Placeholder dashboard after login
```

---

## Setup

### 1. Install Flutter dependencies

```bash
flutter pub get
```

### 2. Create a Firebase project

1. Go to [Firebase Console](https://console.firebase.google.com)
2. Create a new project (or use an existing one)
3. Enable **Authentication → Email/Password** sign-in method
4. Add your Android / iOS / Web app to the project

### 3. Configure FlutterFire

Install the CLI if you haven't:

```bash
dart pub global activate flutterfire_cli
```

Then run in the project root:

```bash
flutterfire configure
```

This generates `lib/firebase_options.dart`.

### 4. Uncomment Firebase options in `main.dart`

```dart
import 'firebase_options.dart';

// ...

await Firebase.initializeApp(
  options: DefaultFirebaseOptions.currentPlatform,
);
```

### 5. Run the app

```bash
flutter run
```

---

## Features

| Feature | Details |
|---|---|
| Role selection | Doctor or Admin, animated selection state |
| Firebase Auth | Email/password sign-in via `firebase_auth` |
| Input validation | Email/phone format check before API call |
| Error handling | Friendly messages mapped from FirebaseAuthException codes |
| Forgot password | Bottom sheet → Firebase `sendPasswordResetEmail` |
| Smooth navigation | Slide transition between Role Selection → Login |
| Animations | Entry animations via `flutter_animate` on every screen |
| Theming | Centralized in `AppTheme` — role color adapts (purple = Doctor, pink = Admin) |

---

## Dependencies

| Package | Purpose |
|---|---|
| `firebase_core` | Firebase initialization |
| `firebase_auth` | Email/password authentication |
| `google_fonts` | Inter typeface |
| `flutter_animate` | Entry & micro-animations |
| `gap` | Readable spacing widgets |
>>>>>>> 6258888 (Initial commit)
