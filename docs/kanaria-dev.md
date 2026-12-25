# Kanaria Dev（開発版）

変換エンジンなどを育てるための、Kanariaとは別のアプリ。TestFlightだけで配る。Kanariaと並べて入れられるので、開発版が壊れてもキーボードを切り替えれば普段のKanariaで打てる。

| | Kanaria | Kanaria Dev |
| --- | --- | --- |
| ターゲット | `KeyboardApp`・`KeyboardAppExtension` | `KanariaDev`・`KanariaDevExtension` |
| Bundle ID | `tech.web-apps.kanaria` | `tech.web-apps.kanaria-dev` |
| App Group | `group.tech.web-apps.kanaria` | `group.tech.web-apps.kanaria-dev`。アプリだけはKanariaのApp Groupにも入る |

## コードの分け方

- ブランチは分けない。共通の中身は`project.yml`の`targetTemplates`にあり、Kanariaへの変更は開発版にもそのまま入る
- 開発版だけのコードは`Dev/`と`Apps/KanariaDev/`に置き、開発版のターゲットにだけ入れる。Kanariaのターゲットには入れない（`build.yml`が、公開版のバイナリに`Dev/`の型がないことを確かめる）
- アイコンは`tools/make-dev-icon.py`がKanariaのアイコンの色を変えて作る

## データのコピー

変換の学習・設定・定型文・登録した単語を、KanariaとKanaria Devの間で写す（両方向）。写した先は写し元と同じになる。写す前の中身は向きごとに1つ控えてあり、元に戻せる。

- 設定・定型文・単語はApp Groupにあるので、開発版のアプリが直接写す
- 学習はそれぞれのキーボードの中にしかなく、アプリからは見えない。開発版のアプリが頼みをApp Groupに書き、キーボードが次に出たときに実行する（`Shared/Keyboard/LearningTransfer.swift`）。学習を渡す側のキーボードにはフルアクセスが要る
- 学習のファイルは2つのキーボードで共用しない。変換エンジンは読んだ索引を持ち続けるので、ほかから書き換えられると、読みの合わない候補が出る
- 絵文字の履歴と、最後に使った配列（フリックかQWERTY）は写さない

## 入力の記録

変換を測ったり育てたりするために、開発版のキーボードで確定したものを残す。はじめから記録していて、アプリの「入力の記録」で一時停止・書き出し・期間を選んだ削除ができる。

- 記録は開発版のApp Groupの`InputRecords/`に、1日1ファイル（JSON Lines、日付は端末の時刻）で置く。端末のバックアップには入れない。外に出るのは、自分で書き出したときだけ
- **書き出したものを、リポジトリ・ログ・CIの成果物に載せない。** 打った文章がそのまま入っている
- 学習を残さない欄（パスワードやカード番号など）では記録しない。キーボードのフルアクセスが要る
- 作り: `KeyboardState`が`ConversionObserver`に確定と削除を知らせる。Kanariaでは何も入っておらず、開発版だけが`InputRecorder`（`Dev/Keyboard/`）を入れる

1行が1つの出来事で、`event`が`commit`（確定）か`delete`（確定した直後に消した）。値のない項目は書かない。

| 項目 | 中身 |
| --- | --- |
| `version` | 形式の版（1） |
| `event`・`at`・`build` | 種類、日時（UTC、ミリ秒まで）、アプリの版とビルド番号 |
| `commit` | 確定の番号。`delete`では、消された確定の番号 |
| `composition` | 入力の番号。1つの入力を何回かに分けて確定したときは同じ |
| `left` | 入力の前にあった文字（最大200文字。iOSが渡す範囲だけなので、もっと短いことが多い）。同じ入力で先に確定した分も含む |
| `reading`・`target` | 入力中のひらがな全体と、そのうち変換の対象（カーソルまで） |
| `text`・`covered` | 確定した文字と、それが`reading`の先頭から何文字分か |
| `rank` | 候補の何番目か（1から）。変換せずに確定したときはない |
| `kind` | `conversion`（読みどおり）、`prediction`（打った続きまで）、`correction`（読みが打ったものと違う）、`reading`（打ったひらがなのまま）、`added`（キーボードが足した半角カタカナ） |
| `candidates` | 上位10件の`text`・`covered`・`kind`。確定が速くて候補が間に合わなかったときは空 |
| `engine`・`model` | `azooKey`・`mozc`・`syrinx`のどれかと、一緒に使ったZenzaiのモデル（オフならない） |
| `retypes` | 直前に確定を消していたら、その番号。打ち直しと見なせる |
| `deleted` | `delete`だけ。その確定を、これまでに何文字消したか |

「直後」は確定から60秒以内で、カーソルの前がその文字で終わっている間。1回消すごとに1行増えるので、いちばん大きい`deleted`を見る。

## 変換エンジンSyrinx

自前の変換エンジン[Syrinx](https://github.com/nasa9084/syrinx)を、設定の「変換エンジン」で選べる。予測と学習があり、Zenzaiはまだない。選べるのは開発版だけで、Kanariaには入れない。

- つなぎ目は`Dev/Keyboard/SyrinxEngine.swift`。開発版が`ConversionEngines.available`（設定画面）と`EngineFactory.available`（キーボード）に登録する
- 学習は、azooKeyの学習と同じフォルダの`syrinxHistory.json`に保存する。学習の消去とコピーでも一緒に扱う
- 更新するときは、`project.yml`の`revision`と`.github/scripts/fetch-syrinx-dictionary.sh`の辞書をそろえて変える（辞書の形式の版が合わないと読めず、azooKeyで動く）
- 速さとメモリは「キーボードのログ」で見る。どのエンジンでも、変換100回ごとに中央値・95%・最大の時間を1行書く（行の頭にメモリの使用量が付く）。Syrinxでは、そのうち遅かった5回の読みの文字数、CPU時間、ストレージからの読み込みとページフォールトの回数、前の変換からの間隔も書く

## TestFlightに出す

Actions →「Upload to TestFlight (Kanaria)」→ Run workflow で`KanariaDev`を選ぶ。必要なときだけ出す。

最初の1回は、`docs/distribution.md`の「Apple側の準備」と同じことを`tech.web-apps.kanaria-dev`についても行う。App ID `tech.web-apps.kanaria-dev`のApp Groupsには、開発版とKanariaの2つのApp Groupを選ぶ。
