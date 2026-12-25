# Kanaria（Mac版）

Macの日本語入力（IME）。変換エンジンは自作の[Syrinx](https://github.com/nasa9084/syrinx)。macOS 14以降で動く。まだ開発中で、配布はしていない。

## 入れ方

```sh
Mac/scripts/install.sh  # ビルドして ~/Library/Input Methods に入れる
```

初めてのときは、システム設定 → キーボード → 入力ソース → 編集 → ＋ → 日本語 で「Kanaria」を足す。出てこないときは、一度ログアウトする。設定と単語の登録は、メニューバーの入力メニューから開く（Kanaria.appをダブルクリックしても開く）。

消すときは、入力ソースから外して `~/Library/Input Methods/Kanaria.app` を捨てる。学習・設定・登録した単語は `~/Library/Containers/tech.web-apps.inputmethod.Kanaria` にある。

## キー

| キー | 打っている間 | 変換中 |
| --- | --- | --- |
| スペース | 変換 | 次の候補（Shiftで前） |
| ↑ ↓ | ↓とTabで予測の候補を選ぶ | 候補を選ぶ |
| 1〜9 | 数字を打つ | 出ている候補を番号で選ぶ |
| ← → | カーソルを動かす | 文節を移る |
| Shift＋← →、Control＋I / O | | 文節を縮める・伸ばす |
| Return | そのまま確定 | 確定 |
| Esc | 消す | 変換をやめる |
| F6〜F10、Control＋J K ; L ' | ひらがな・カタカナ・半角カタカナ・全角英字・半角英字にする | 選んでいる文節だけ変える |

大文字から打つと、確定するか「かな」キーを押すまで英字になる（Swift、iPhoneのPhoneなど）。「英数」「かな」キーで入力モードを切り替える。

## 構成

- `Sources/Composition/` — キーを受けて、入力中の文字・変換・確定する文字を決める（`Composer`）。macOSにも変換エンジンにも依存しない
- `Sources/SyrinxConversion/` — Syrinxをつなぐ（`PhraseConverter`）。別のエンジンにするときは、ここに代わるものを作る
- `Sources/KanariaInputMethod/` — InputMethodKitとのつなぎ込み、候補ウィンドウ、設定
- `Tests/TypingCheck/` — 入れた入力メソッドで実際に打って確かめる（`scripts/check-typing.sh`。CIで動く）
- `tools/make-menu-icons.py` — 入力メニューのアイコンを作る

`Composition` と `SyrinxConversion` のテストはLinuxでも動く。

```sh
.github/scripts/fetch-syrinx-dictionary.sh
swift test --package-path Mac
```

アプリはサンドボックスで動かし、ネットワークの権限を付けない。打った文字を外へ送れないようにするため。

## 配布

Mac App StoreではIMEを配れないので、公開するときはDeveloper IDで署名し、公証を受けたpkgにする。

```sh
SIGN_IDENTITY="Developer ID Application: …" INSTALLER_IDENTITY="Developer ID Installer: …" Mac/scripts/build-app.sh --pkg
xcrun notarytool submit Mac/build/Kanaria-*.pkg --wait …
xcrun stapler staple Mac/build/Kanaria-*.pkg
```
