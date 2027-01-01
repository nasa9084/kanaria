# Kanaria

自作の日本語入力キーボード（iOS）。フリックと QWERTY、定型文、ユーザー辞書、絵文字。かな漢字変換エンジンは、[Syrinx](https://github.com/nasa9084/syrinx)、[azooKey](https://github.com/azooKey/AzooKeyKanaKanjiConverter)、[Mozc](https://github.com/google/mozc)から設定で選ぶ。

アプリ（`KeyboardApp`）は使い方・試し打ち・設定・定型文・単語の登録・ログの画面で、キーボード本体は拡張機能（`KeyboardAppExtension`）。

| | Bundle ID |
| --- | --- |
| アプリ | `tech.web-apps.kanaria` |
| キーボード拡張機能 | `tech.web-apps.kanaria.keyboard` |
| App Group（アプリと拡張機能で共有） | `group.tech.web-apps.kanaria` |

## インストール

[App Store](https://apps.apple.com/jp/app/kanaria/id6842855163) で配っている（無料）。自分のアカウントでビルドして配布するときは `docs/distribution.md`。

1. App Store から Kanaria を入れる
2. 設定 → 一般 → キーボード → キーボード → 新しいキーボードを追加 で「Kanaria」を選ぶ
3. タイプ音・クリップボード・ログを使うなら、同じ画面で「フルアクセスを許可」をオンにする（なくてもキーボードとして使える）

Capsulets（SideStore）のキーボードから移るときは、Capsulets のキーボードのタブ → データの引き継ぎ で書き出し、Kanaria の同じ欄で読み込む（定型文・登録した単語・設定）。

## 構成

- `project.yml` — XcodeGen の定義（Actions 上で `Kanaria.xcodeproj` を生成する。プロジェクトファイルはコミットしない）
- `Apps/KeyboardApp/` — アプリの `@main`、プライバシーマニフェスト
- `Apps/KeyboardAppExtension/` — 拡張機能のプライバシーマニフェスト（`Info.plist` は XcodeGen が作る）
- `Keyboard/` — キーボード本体（拡張機能のソース）。`EmojiData.swift`・`EmojiNameData.swift` は `tools/gen_emoji*.py` で作る
- `mozc/` — 変換エンジンのMozcのビルド、`zenz/` — Zenzaiのモデルで候補に点数を付ける部品（llama.cpp）のビルド
- `Packages/Conversion/` — キーボードと変換エンジンの間の型（入力中の文字、変換の依頼、候補、エンジンのプロトコル、ユーザー辞書の語）。何にも依存しない。各エンジンの型を使うのは`Keyboard/AzooKey*.swift`、`Keyboard/MozcEngine.swift`、`Keyboard/SyrinxEngine.swift`だけ
  - エンジンを足すときは、`ConversionEngines.swift`に設定画面へ出す内容（`EngineDescriptor`）、`Keyboard/EngineFactory.swift`に作り方（`EngineFactory`）を足す。`KeyboardState`と設定画面は変えなくてよい
  - はじめの変換エンジンは、1.5以降に使い始めた人はSyrinx、それより前から使っていて選んだことがない人はazooKey。見分け方は`Shared/Keyboard/DefaultEngine.swift`
  - Syrinxを更新するときは、`project.yml`の`revision`と`.github/scripts/fetch-syrinx-dictionary.sh`の辞書をそろえて変える（辞書の形式の版が合わないと読めず、azooKeyで動く）
- `Packages/Romaji/` — ローマ字からかなへの変換。Mac版と、Kanaria DevのQWERTYで使う
- `Packages/Zenz/` — `zenz/`をSwiftから使うパッケージ。変換エンジンには依存しない
- `Shared/` — アプリと拡張機能で共有するコード（`AppGroup.swift`、`Shared/Keyboard/` の設定・定型文・ユーザー辞書・ログ）
- `Sources/Capsulets/Keyboard/` — アプリの画面、`Sources/Capsulets/Common/` — 書き出し・読み込みのファイル、`Sources/Capsulets/Purchase/` — アプリ内課金。フォルダ名は分ける前（Capsulets）のまま
- `Dev/`・`Apps/KanariaDev/` — 開発版の別アプリ「Kanaria Dev」だけに入るコード（`docs/kanaria-dev.md`）
- `Mac/` — Mac版（IME、`Mac/README.md`）。`Packages/Conversion`と`Packages/Romaji`のほかは、iOS版とコードを共有しない
- `Tests/` — テスト（`docs/testing.md`）
- `docs/keyboard-guide.md` — 使い方の文（画面から外したものを含む）、`docs/keyboard-notes.md` — キーボードの覚え書き、`docs/distribution.md` — 自分でビルドして TestFlight・App Store に出す手順
- `CHANGELOG.md` — バージョンごとの更新内容。アプリの「更新履歴」の画面にそのまま出る（書き方は `docs/distribution.md`）
- `website/` — サポートページ（https://kanaria.web-apps.tech/、`pages.yml` で公開）

## CI

- `.github/workflows/test.yml` — PR と push では、Linuxで動くユニットテストと、署名なしの Release ビルドの確認・`unit smoke`（Mac 1台）。毎晩と手動の `all` ではすべてのスイート（`docs/testing.md`）
- `.github/workflows/mozc.yml`・`zenz.yml` — `mozc/`・`zenz/`を変えたときにビルドし、mainではプレリリースとして公開する
- `.github/workflows/mac.yml` — `Mac/`を変えたときに、テスト、pkgのビルド、入れて実際に打つ確認をする
- `.github/workflows/testflight.yml` — 手動でだけ動く。main から署名して TestFlight へ送る（Kanaria か Kanaria Dev を選ぶ）（Environment `testflight` の秘密の値を使う）。ビルド番号は実行番号＋100

## 履歴

このリポジトリは [nasa9084/capsulets](https://github.com/nasa9084/capsulets) の `aad80714bd8cc67e672a45653e5f517cd4df32e7` から、キーボードに関わるファイルの履歴ごと `git filter-repo` で分けたもの。
分ける前のコミットのメッセージにある PR の番号は `nasa9084/capsulets#<番号>` に書き換えてある（capsulets の PR を指す）。

## ライセンス

MIT（`LICENSE`）。使っているライブラリ・辞書・モデルはそれぞれのライセンスに従う（アプリの「このアプリについて」→「オープンソースライセンス」に一覧がある。Zenzai のモデル zenz-v3.2-small・zenz-v3.2-xsmall は CC BY-SA 4.0 で、リポジトリには入れずビルドのときに取ってくる）。
アプリの画面とキーボードのフォント LINE Seed JP（© LY Corporation）は SIL Open Font License 1.1 で、`Resources/Fonts` にライセンス文（`LINESeedJP-OFL.txt`）と一緒に置いている。

キーボードで選べるほかのフォント（Yuji Boku、DotGothic16、Dela Gothic One、Yusei Magic、Hachi Maru Pop、Reggae One、Stick）も SIL Open Font License 1.1 で、ビルドのときに`.github/scripts/fetch-fonts.sh`がライセンス文と一緒に`Vendor/Fonts`へ取ってくる（手元でビルドするときは先に動かす）。
零ゴシック（フロップデザイン。源ノ角ゴシックを元にしたもの）も SIL Open Font License 1.1 で、配布ページが非公開になっていたので、`Resources/Fonts`にライセンス文と一緒に置いている。
