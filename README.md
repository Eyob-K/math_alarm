# ⏰ Math Alarm

An alarm clock app built with Flutter that makes sure you actually wake up.
The alarm will not stop until you solve a math challenge.

## ✨ Features

- **Three difficulty levels**
  - 🟢 **Easy:** one operator (e.g. `47 + 36`)
  - 🟠 **Medium:** two operators (e.g. `12 × 5 − 18`)
  - 🔴 **Hard:** three operators including exponents (e.g. `4² + 7 × 3 − 9`)
- ❤️ **3 attempts** per challenge
- ⏱️ **Answer timer** (Easy 30s / Medium 45s / Hard 60s)
- 🚨 **Penalty siren:** if you use all 3 attempts or run out of time,
  an annoying sound plays for 30 seconds, then you get a brand new challenge
- 🔁 Multiple alarms, each with its own level and optional daily repeat
- 🧪 Preview mode to try a challenge without setting an alarm
- 🔒 Back button is blocked while an alarm is ringing

## 🛠️ Built with

- [Flutter](https://flutter.dev)
- [alarm](https://pub.dev/packages/alarm) for scheduling and ringing
- [audioplayers](https://pub.dev/packages/audioplayers) for the penalty siren
- [shared_preferences](https://pub.dev/packages/shared_preferences) for storing alarms
- [permission_handler](https://pub.dev/packages/permission_handler)
