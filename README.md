# CamCopy - Point & Copy

A camera app that copies printed text with one tap. Point the phone at a bill, a medicine label, a phone number or a newspaper, press **COPY ALL** or tap just the part you need, then paste the text into any app. On a busy page, press **CAPTURE** to hold the picture still, then tap the writing you want on it. After a copy, tap any other writing on the picture to add it, or use **CHOOSE WORDS** to keep only some of the words and pick out a phone number, amount or date with one tap.

CamCopy finds the language of the writing by itself. It reads English, German, French, Spanish and other languages written in the Latin alphabet, as well as Hindi, Marathi, Nepali, Chinese, Japanese and Korean. **READ ALOUD** speaks the copied text in its own language, and **LIGHT** turns on the phone's light in dim rooms. The reading speed and what happens after a copy are chosen in **SETTINGS**.

Built for older users: big buttons, large text, high contrast and no hidden gestures.

Developed by **Marco SofBox Dex**.

## Requirements

- Flutter 3.50.1 or newer (stable channel)
- Android 7.0 (API 24) or newer

## Run

```
flutter pub get
flutter run
```

## Regenerate the app icon and launch screen

Run these after changing the files in `assets/icon/` or the colours in `pubspec.yaml`:

```
dart run flutter_launcher_icons
dart run flutter_native_splash:create
```

## Project layout

```
lib/
  main.dart        App entry point
  ui/              Screens and widgets
  logic/           App state and decisions
  services/        Camera, text recognition, clipboard, speech, vibration,
                   saved settings
assets/
  branding/        Opening screen logo
  icon/            App icon source images
```

## Privacy

CamCopy works fully offline. It needs only the camera, and nothing leaves the phone.
