# App Review notes

App Store Connect の「App Review に関する情報」→「メモ」に貼る文。審査は英語で読まれるので英語で書く。
フルアクセスで使うものを変えたら、ここと `Sources/Capsulets/Keyboard/KeyboardSetupView.swift` の一覧を一緒に直す。

---

Kanaria is a Japanese input keyboard (flick and QWERTY) with on-device kana-kanji conversion.

How to try it:
1. Open Kanaria. The first row of the settings screen, "キーボードの追加とフルアクセス", shows the steps and a button that opens Settings.
2. In Settings > Kanaria > Keyboards, turn on "Kanaria".
3. In any text field (for example the "試し打ち" field at the top of the app), long-press the globe key and choose Kanaria.

Full Access (RequestsOpenAccess) is optional. Typing, conversion, snippets, the user dictionary and learning all work without it. With Full Access the keyboard can also:
- insert the clipboard text from the candidate bar (reading UIPasteboard),
- play key click sounds,
- write a troubleshooting log to the App Group container, which the app shows under "キーボードのログ",
- write a marker to the App Group container when it has cleared the conversion learning, so the app can show that it is done.

The app and the keyboard make no network connections. Typed text and learning data stay on the device and are never sent anywhere, with or without Full Access. The app collects no data (see the privacy manifest and https://privacy.web-apps.tech/#kanaria).

No account or sign-in is needed.
