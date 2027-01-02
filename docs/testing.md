# テスト

Mac がないので、テストは GitHub Actions（`.github/workflows/test.yml`）の上だけで動かす。

## テストの種類

| ターゲット | 中身 | 載せるアプリ |
| --- | --- | --- |
| `KeyboardUnitTests` | キーボードのロジック（変換・確定・部分確定・矢印・削除・配列の切り替え・補完・絵文字の名前・定型文・設定） | `KeyboardTestHost` |
| `KeyboardUITests` | キーボードの画面を実際にタップ・フリックする | `KeyboardTestHost` |
| `AppUnitTests` | アプリ本体のロジック（App Group の ID、設定の保存、データの引き継ぎのファイル、ユーザー辞書、変換の学習を消す手続き） | `AppTestHost` |
| `AppUITests` | アプリ本体の画面（キーボードの設定・定型文・ログ、データの引き継ぎの入口、単語の登録、変換の学習を消す確認） | `AppTestHost` |
| `KeyboardAppUITests` | Kanaria が起動して、設定の画面が出る（キーボード拡張機能そのものは動かさない） | `KeyboardApp`（配布するものと同じターゲット） |
| `KeyboardExtensionE2ETests` | 本物のキーボード拡張機能を、Kanaria の試し打ちの欄で使う（候補のセルのいろいろな場所を押して確定するか） | `KeyboardApp`（配布するものと同じ。拡張機能入り） |

- `KeyboardTestHost` は、キーボードの画面を入力欄のまね（`FakeTextProxy`）と一緒にふつうのアプリに置いたもの
- `AppTestHost` は、アプリ本体の画面をキーボード拡張機能なしで置いたもの。変換エンジンは、開発版の「Syrinx」の画面のためのSyrinxだけが入る
- どちらもテスト用で、配布するアプリには入らない。Bundle ID は `tech.web-apps.kanaria.tests.*`（シミュレータでだけ使う）
- 開発版（Kanaria Dev）だけのコード（`Dev/App`）も `AppTestHost` に載せてテストする。`build-release.sh` は、開発版に関わるファイルが変わったときだけ開発版もビルドする
- `KeyboardApp` を起動するテストは、起動するアプリをテストのターゲット（`project.yml` の dependencies）で決める（`XCUIApplication()`）。
  Bundle ID はテストに書かないので、`project.yml` の先頭で ID を変えてもテストは直さなくてよい
- `KeyboardApp` を起動するテストは、PR で使う `Tests` スキームとは別のスキーム（`KeyboardAppTests`、`ExtensionE2E`）でビルドする

## Linuxで動くユニットテスト（`Tests/Linux`）

iOSに依存しないユニットテスト（約300件）は、Linuxでも動かす。GitHubのMacが足りないときでも、2分ほどで結果が出る。
Actionsの「Run workflow」で `linux` を選ぶと、Macを使わずにこれだけを動かす。

```sh
swift test --package-path Tests/Linux
```

- `Tests/Linux/Package.swift` は、本物のフォルダへのシンボリックリンクを、iOSのテスト用アプリと同じモジュール名（`AppTestHost`、`KeyboardTestHost`）でビルドする。
  だからテストのファイルは1つで、シミュレータでも同じものが動く
- `Tests/AppUnitTests`・`Tests/KeyboardUnitTests` に足したテストは、Linuxでも自動で動く。UIKitや変換エンジンが要るファイルは `Package.swift` の `exclude` に書く。
  1件だけがiOSに依存するときは、そのテストを `#if os(iOS)` で囲む（下のまねがあるので、`canImport(UIKit)` はLinuxでも真になる）
- テストする側のファイルは `sources` に書く。UIKitを使うファイルの中にある判定だけのロジックは、別のファイルに分けると載せられる
- Appleのフレームワークの代わりに要るものは `Shims.swift` に最小限だけ書く
- キーを押したあとの処理（`KeyboardState`）も動く。UIKit・SwiftUI・AudioToolboxは、使うものだけをまねたモジュール（`Sources/Stubs`）で、描画・フォント・変換エンジンは `KeyboardShims.swift` で置き換える。
  変換エンジンは、打った文字をそのまま候補に出すだけのもの。候補の言葉を見るテストは、自分のエンジンを `EngineFactory.available` に入れるか、`#if os(iOS)` で囲む
- `RandomOperationTests` は、キーをでたらめな順番で押し、1回ごとに、文字が消えたり二重に入ったりしていないかを確かめる。
  PRでは毎回同じ200通り（1通りは200回）、夜間と手動では毎回違う2,000通りを試す。失敗すると、それが起きるいちばん短い操作の列が出る。
  同じ操作は、環境変数 `RANDOM_OPERATIONS=1` と `RANDOM_SEED=<ログのシード>` で再現できる。`KeyboardState` に操作を足したら、`Operation` にも足す
- `@MainActor` のクラスのテストは `async` にする（`async` でないと、LinuxのXCTestが落ちる）

## ビルドの確認（`.github/scripts/build-release.sh`）

PR と main への push では、`test.yml` のMacのジョブが、テストの前に Release ビルドも確かめる。何も配布しない（配布は `testflight.yml` を手で動かしたときだけ）。

- Kanaria（スキーム `Kanaria`）を署名なしの Release でビルドする
- そのあと、アプリと拡張機能の Info.plist などを確かめる（PrivacyInfo.xcprivacy があること、iPhone だけ、拡張機能の ID、位置情報の許可や裏での実行がないこと、フルアクセスを求めること、日本語の名前があること、など）。違っていればジョブが失敗する
- テストと同じジョブにしているのは、PR 1件が待つMacを1台にするため。ビルドの確認が失敗しても、テストは最後まで動かす

## いつ何が動くか

| いつ | スイート | かかる時間（実測） |
| --- | --- | --- |
| PR と main への push | Linuxのユニットテスト | 約 1〜2 分 |
| PR と main への push（アプリに関わる変更があるとき） | Release ビルドの確認と `unit smoke`（Mac 1台） | 約 15〜20 分（Macが空くまでの待ちを除く。開発版もビルドしたとき） |
| 毎晩 2:23（日本時間） | `all` | 約 25〜45 分 |
| 手動 | 選んだもの | — |

内訳（実測のおおよそ）

| 段階 | 時間 |
| --- | --- |
| 準備（Xcode の選択・XcodeGen・プロジェクト生成） | 約 5 秒 |
| ビルド（`build-for-testing`、テスト用アプリ 2 つと変換エンジン） | 約 2〜3 分 |
| シミュレータの起動（毎回まっさらなので初回の起動になる） | 約 2 分 |
| 最初のテストが始まるまで（アプリの入れ込みなど） | 約 1 分 |
| `unit`（約 540 件） | テストそのものは約 1.5 分 |
| `smoke`（UI 8 件） | 約 2〜4 分 |
| `keyboard-ui`（85 件） | 約 14〜25 分 |
| `app-ui`（31 件） | 約 5〜7 分 |

- main への push の中身が、PR のテストで通ったものと同じなら、Macのジョブを動かさない（最新の main を取り込んだ PR をマージしたとき）。
  PR のジョブは、通ったあとに `tested-<ツリーのハッシュ>` という成果物を残し、`.github/scripts/app-changed.sh` がそれを探す
- アプリにもテストにも関わらない変更（`docs/`、`website/`、`Mac/` など）では、Macのジョブを動かさない（`.github/scripts/app-changed.sh`）。
  知らない種類のファイルは、アプリに関わるものとして扱う。main への push では、最後に通った push からの差で決める
- 時間は Actions の実行の Summary（Run の所要時間）にも出る
- 初回の起動では、ウィジェット・壁紙・Siri・iCloudなど、iOS標準のアプリとサービスが一斉に準備を始める。Macが10分ほど詰まり（ロードアベレージが約500）、その間のテストも遅くなっていた。
  そこで、テストとスクショでは、要らないサービスを止めてから起動する（`.github/scripts/simulator-services-off.txt`）。止めた数はジョブのサマリーに出る。
  アプリやキーボードが新しくiOSの機能を使い、テストでだけ動かないときは、この一覧を疑う
- シミュレータの起動はマシンを使い切るので、ビルドと同時に起動すると、かえって全体が遅くなった（ビルドが 2 分から 18 分に延びた）
- 同じ環境変数で起動する UI テストは、アプリを起動し直さず、テスト用アプリの「リセット」で起動直後の状態に戻して続ける（1 件あたり 10 秒以上速い）

- スイート
  - `unit`: `KeyboardUnitTests` と `AppUnitTests`
  - `smoke`: UI テストのうち `KeyboardSmokeUITests` と `AppSmokeUITests`（ふだんの入力の基本だけ）
  - `keyboard-ui` / `app-ui`: それぞれの UI テストすべて。`ui` は両方
  - `KeyboardUITests/<クラス>` / `AppUITests/<クラス>`: UIテストの1クラスだけ（落ちたテストを直したときの確かめ用）
  - `app-launch`: Kanaria（`KeyboardApp`）そのものの起動の確かめ。毎晩と手動だけで動く
  - `extension-e2e`: 本物のキーボード拡張機能のテスト。毎晩と手動だけで動く。`extension-e2e-touch`（押せる範囲）・`extension-e2e-flick`（隣のキーまでのフリック）・`extension-e2e-dictionary`（ユーザー辞書）・`extension-e2e-cursor`（入力中の文字の中のタップ）・`extension-e2e-commit`（入力中にアプリが書き直す欄やWebの欄での確定）だけを動かすこともできる
  - `extension-e2e-switch`: 入力欄・シート・アプリを切り替えたあとのキーボードのテスト。フルアクセスはオン。毎晩と手動だけで動く
  - `extension-e2e-code`: 認証コードの欄（アプリの欄とWebページの欄）で、次のキーボードに切り替わるかのテスト。切り替え先はiOSが決めるので、どれになったかをジョブのまとめに出す。手動だけで動く
  - `extension-e2e-lexicon`: 確かめ用。シミュレーターの「ユーザ辞書」と連絡先に語を入れ、キーボードが `requestSupplementaryLexicon` で受け取った件数を、フルアクセスのオフとオンでログに出す（ジョブのまとめに載る。2026-12 時点のシミュレーターでは答えが返ってこない。実機では数 ms で返る）。シミュレーターの設定を変えるので、手動でこれだけを選んだときにしか動かない
  - `all` は `unit`・`ui`・`app-launch`・`extension-e2e`・`extension-e2e-switch`
- ユニットテストと UI テストの各スイートは、別々の `xcodebuild test-without-building` で動かす（ビルドは 1 回だけ）
- `keyboard-ui` と `app-ui` は、さらにテストのクラスごとに別の `xcodebuild` で動かし、失敗したクラスだけもう 1 回動かす。
  シミュレータが固まってテストが時間切れになると、xcodebuild はその回の残りのテストを動かさずに終わる（再試行もされない）ため
- `smoke` も、キーボードの UI テストとアプリ本体の UI テストを別々の `xcodebuild` で動かし（間でテスト用アプリを終わらせる）、失敗した方だけもう 1 回動かす
- `app-launch` と `extension-e2e` も、失敗したらスイートごともう 1 回動かす（`extension-e2e` はシミュレータを起動し直してから）。
  混んだマシンでは、画面の読み取りが 30 秒 × 3 回とも返ってこず `Timed out while evaluating UI query` で落ちることがある（拡張機能を使わない `app-ui` でも起きる）
- UI テストは、失敗したものだけもう 1 回動かす（シミュレータがまれにアプリを起動できないため）。2 回とも失敗したら失敗になる。もう 1 回で通ったテストはログの `Test Case ... failed` で分かる
  - ただし、テストが固まって時間切れになったときは、`xcodebuild` の再試行（`-retry-tests-on-failure`）は動かない。上の「`xcodebuild` ごともう 1 回」で拾う
- UI テストでアプリを起動する前に、前のアプリが終わりきるのを待つ（終わりきる前に起動すると、起動が固まって `does not have a process ID` で失敗することがあった）
- 毎晩の実行と手動の `all` は、5 つのジョブに分ける（同時に使える Mac は 5 台まで。短いスイートは同じジョブで続けて動かす）
- 毎晩の実行が失敗すると、Actions に失敗した実行として残る
- GitHub の Mac が足りないと、ジョブは始まらないまま取り消される（`The job was not acquired by Runner of type hosted`）。
  Macを使うワークフローでは、`retry.yml` がそのジョブを動かし直す（合わせて 5 回まで）。TestFlightへの送信も対象で、始まっていないジョブだけなので、同じビルド番号で二重に送ることはない。
  5 回とも始まらなかった実行は、1 時間に 1 回、作られてから 24 時間後まで動かし直す（`retry-exhausted-runs.sh`。Kanaria のリポジトリだけ）。
  割り当ての失敗率と、始まるまでの時間は、毎週月曜の `mac-wait.yml` がジョブのサマリーに出す。
  同じブランチに新しい実行があるときと、PRがマージされたか先に進んだときは、動かし直さない。Wherebook・Typepush・Datepeek のリポジトリも、この `retry.yml` を呼び出している
- リポジトリの変数 `UI_TESTS_ON_PUSH` を `false` にすると、PR と push では `smoke` も止まり `unit` だけになる
- 失敗したときは、実行の Artifacts の `test-results` に `.xcresult` が入っている

## 手で動かす

Actions → Test → Run workflow で、ブランチと「動かすスイート」（空白区切り、例: `keyboard-ui`）を入れる。

```sh
gh workflow run test.yml --ref <ブランチ> -f suites="unit keyboard-ui"
```

## テストの足し方

- ロジックで確かめられるものは、ユニットテスト（`Tests/*UnitTests/`）に書く。速くて安定する
- 指の動き・画面の配置でしか確かめられないものだけ、UI テスト（`Tests/*UITests/`）に書く
  - キーには `accessibilityIdentifier` が付いている（`flick-<中央の文字>`、`key-<文字>`、`delete`、`globe`、`candidate-<番号>` など）
  - 起動時の状態は環境変数で渡す（`KeyboardUITestCase.launch` の `before` / `settings`、`AppUITestCase.launch`）
  - 決まった時間待つのではなく、表示が変わるのを待つ（`waitForCommitted` など）
- 設定を足すときは、`@KeyboardSetting` で宣言して `KeyboardSettings.all` に足す（足し忘れると `check-settings.sh` が失敗する）。
  保存、データの書き出しと読み込み、テスト用アプリの環境変数（`wideWidth` なら `WIDE_WIDTH`）は、この宣言だけで動く。
  全部の設定に共通のこと（読み戻せる、引き継がれる、使えない値は無視する）は `KeyboardSettingTests` が確かめる
- 設定に効き目があることは `SettingEffectTests` が確かめる。値を変えて、キーの並び・見た目の画像・打った結果のどれかが標準の値と変わらなければ失敗する。
  設定を足したら、`checks` に、何を見れば違いが分かるかを書く（書き忘れると失敗する）
- 設定を組み合わせたときのキーの重なり・はみ出し・小ささと、押したキーが見えている文字を入れることは、`SettingCombinationTests` が確かめる。
  PRでは、どの2つの値も一度は一緒になる組み合わせを試す。夜間は、でたらめな組み合わせも300通り試す。
  夜間に失敗したら、ログの `RANDOM_SEED` の値を、`xcodebuild` に環境変数 `TEST_RUNNER_RANDOM_SEED` で渡すと同じ組み合わせになる。足した設定は自動で入る
- キーボードの見た目が変わったかは、`KeyboardPictureTests` が撮る画像（約50枚。ページ・見た目・明暗・着せ替え・画面の幅など）で見る。
  PRの画像をmainの画像と比べ、変わったものがあれば、前後を並べたページへのリンクをPRにコメントする（`compare-pictures.py`）。変わっても失敗にはしない。
  意図しない変化なら直す。見た目が大きく変わるものを足したら、`KeyboardPictureTests` に画面を1つ足す。
  画像はリポジトリに入れず、Actionsの成果物 `pictures-<ツリーのハッシュ>` に30日残る（mainの分は夜間のテストも撮る）
- 変換の不具合を直したら、`ConversionExamples.swift` の「出てはいけない候補」か「1番目に出る語」に、直したエンジンの名前を付けて足す。
  ふだんの文の例文（約200件）は、1番目が正解だった件数をジョブのサマリーに出すだけで、下がっても失敗にはしない。例文は公開されるので、実際に打った文は入れない
- 新しいテストのクラスは、既存のスイートに自動で入る（`unit` はターゲットごと、UI はターゲットごと）。PR で毎回動かしたいものだけ `*SmokeUITests` に入れる。smoke は数を増やさない
- 新しいファイルは `project.yml` のフォルダに置けば、そのターゲットに入る
- 製品のコードにテスト用のしかけを足すときは、`KeyboardState.proxyOverride` のように、テストが設定しない限り何も変わらない形にする

## 本物のキーボード拡張機能のテスト（extension-e2e）

- `run-tests.sh` が、Kanaria を入れたあと、シミュレータの設定（`defaults write -g AppleKeyboards` など）で
  Kanaria のキーボード（と絵文字）だけを使えるキーボードにして、シミュレータを起動し直す。設定アプリは操作しない
  - `com.apple.Preferences` に書くだけでは効かず、全体の領域（`-g`）に書く必要があった（iOS 27.2 のシミュレータ）
  - 拡張機能の ID は、ビルドした KeyboardApp.app の中の `KeyboardAppExtension.appex` から読む
- Kanaria はタブなしでキーボードの画面を出すので、テストはそのまま試し打ちの欄を選ぶ（画面が無いときだけ「キーボード」のタブを探して押す）
- 拡張機能のキー（`flick-あ` など）と候補（`candidate-<番号>`）は、テストから見える（accessibility で取れる）。
  `app.keyboards` には出てこないので、`app.descendants` で探す
- フルアクセスは、`extension-e2e-switch` と `extension-e2e-lexicon` だけがオンにする（`FullAccessE2ETests` が設定アプリで「フルアクセスを許可」を押す）。ほかはオフのまま
- `extension-e2e-switch` は、入力欄・シート・ほかのアプリの間を何度も行き来し、そのたびに、キーがあること、いつもの場所にあること、文字が入ることを確かめる。
  使う欄は、アプリを `-KanariaSwitchingFields` で起動したときだけ出る（DEBUGのビルドだけ）
- 候補の要素の枠は文字の大きさだけ（余白を含まない）。押す場所は、その枠からの位置で決めている
- `testVerticalScanOfCandidateRow` は、候補の欄を上から下まで 3pt おきに押して、反応しない高さを調べる
  （2026-12 時点: 欄の上半分、キーボードの上端から約 17pt は、押しても反応しない。テスト用アプリでは再現しない）

## 候補の欄の押せる範囲（CandidateHitAreaUITests）

- テスト用アプリ（ふつうのアプリ）の上で、候補のセルの角・余白・端、スクロール後、広い画面、クリップボードのボタン、
  候補の一覧のセルを押す。`keyboard-ui` スイート。`CandidateHitAreaSmokeUITests` の 1 件は PR でも動く
- テスト用アプリでは、キーボード拡張機能に特有の現象（文字のない所を押しても反応しない）は再現しない。
  それを確かめるのは `extension-e2e`

