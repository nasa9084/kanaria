# Kanaria Dev（開発版）

変換エンジンなどを育てるための、Kanariaとは別のアプリ。TestFlightだけで配る。Kanariaと並べて入れられるので、開発版が壊れてもキーボードを切り替えれば普段のKanariaで打てる。

| | Kanaria | Kanaria Dev |
| --- | --- | --- |
| ターゲット | `KeyboardApp`・`KeyboardAppExtension` | `KanariaDev`・`KanariaDevExtension` |
| Bundle ID | `tech.web-apps.kanaria` | `tech.web-apps.kanaria-dev` |
| App Group | `group.tech.web-apps.kanaria` | `group.tech.web-apps.kanaria-dev`。アプリだけはKanariaのApp Groupにも入る |

## コードの分け方

- ブランチは分けない。共通の中身は`project.yml`の`targetTemplates`にあり、Kanariaへの変更は開発版にもそのまま入る
- 開発版だけのコードは`Dev/`と`Apps/KanariaDev/`に置き、開発版のターゲットにだけ入れる。Kanariaのターゲットには入れない（`.github/scripts/build-release.sh`が、公開版のバイナリに`Dev/`の型がないことを確かめる）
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

1行が1つの出来事で、`event`が`commit`（確定）、`delete`（確定した直後に消した）、`problem`（自己点検で見つけたもの）のどれか。値のない項目は書かない。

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
| `problem`・`log` | `problem`だけ。見つけたものと、その前のキーボードのログ40行 |

「直後」は確定から60秒以内で、カーソルの前がその文字で終わっている間。1回消すごとに1行増えるので、いちばん大きい`deleted`を見る。

## 自己点検

画面分割のように、シミュレータでは起こせない不具合を、ふだん使いながら見つける。キーボードの表示・配置・入力欄が変わった1秒後と、おかしければさらに1秒後に見て、2回ともおかしければ「入力の記録」に残す（`Dev/Keyboard/KeyboardSelfCheck.swift`）。

- 見るもの: キーがない、高さが指定と違う、入力中の文字が欄にない
- 同じものは、キーボードを開くごとに1回だけ残す。見つけたものはアプリの「入力の記録」に出て、書き出しにも入る
- 欄の文字をキーボードに渡さないアプリでは、「入力中の文字が欄にない」が不具合でなくても出る

## ローマ字入力

設定の「QWERTYで日本語をローマ字入力」をオンにすると、QWERTYで日本語を打てる（はじめはオフ）。Kanariaには入れていない。

- 地球儀キーで、フリック→QWERTY（英語）→QWERTY（ローマ字）の順に切り替える（`KeyboardBoard`）。順番は設定で並べ替えられる。左下のキーは、その配列の文字と「123」の切り替え
- 「ー」は2段目の右端、「、。？！」は「m」の右のキー（広い画面では「、」と「。」が別のキー）
- ローマ字からかなへの変換は、Mac版と共有する`Packages/Romaji`。`KeyboardState`は`LetterInput`（`Keyboard/LetterInput.swift`）に打った英字を渡すだけで、開発版だけが`RomajiLetterInput`（`Dev/Keyboard/`）と順番の設定を入れる
- かなになっていない英字は、入力中の文字にそのまま入れる。変換エンジンには、最後の「n」を「ん」と読んで渡し、ほかの英字は渡さない
- 大文字を打つと、確定するまで英字のまま入る
- Kanariaにも入れるときは、`RomajiLetterInput`と設定を`Dev/`から出す。Kanariaには入らないので、リリースのためにリバートする必要はない。やめるときは、`Dev/`のローマ字のファイル3つと、`KeyboardState.makeLetterInput`・`boardOrder`を設定している行を消す（どちらもなければ、フリックとQWERTYだけになる）

## Syrinxの候補を調べる

アプリの「Syrinx」で、読みに対してSyrinxが返す候補を一覧で見る。単語登録と学習はそれぞれオンオフでき、前の文も入れられる。候補ごとに、種類（変換・予測・補正など）と、単語登録・学習・前の文のどれのために出ているか（上がっているか）を出す。

- キーボードと同じ呼び方（`Keyboard/SyrinxConversion.swift`）でSyrinxを直接呼ぶ。キーボードがあとから足す候補（半角カタカナなど）は出ない。辞書はアプリの中のキーボードに入っているものを読む
- どれのためかは、それを外した変換と順番を比べて決める。ほかの候補に押されて動いただけのものには付けない
- 学習はキーボードの中にあるので、開発版のキーボードが出るたびに写しをApp Groupの`SyrinxLearning/`に置く（フルアクセスが要る。端末のバックアップには入れない）。画面は写しを読むだけで、学習には何も書かない
- 画面の入力欄は「学習を残さない欄」なので、そこで打ったものは学習にも入力の記録にも残らない

## Zenzaiのモデルを測る

アプリの「Zenzai」のボタンを押すと、設定で選べる2つ（zenz-v3.2のsmall・xsmall）と前のモデル（zenz-v3-small）で、候補6件を採点する時間と、増えたメモリを測る。結果はコピーできる。

- 前のモデルはアプリに入れず、はじめの1回だけHugging Faceから取ってくる（約72MB。SHA-256を確かめ、キャッシュに置く）。選べる2つは、アプリの中のキーボードに入っているものを使う
- キーボードがMozcの候補を並べ替えるときと同じ`ZenzaiScorer`で測る。ただしキーボードではなくアプリの中で動く
- メモリは、iOSがアプリの使用量として数えるもの（`phys_footprint`）。モデルのファイルはメモリに写すだけなので、大部分はここに入らない

## 変換の速さ

どの変換エンジンでも、変換100回ごとに中央値・95%・最大の時間を「キーボードのログ」に1行書く。行の頭にメモリの使用量が付く。

## TestFlightに出す

Actions →「Upload to TestFlight (Kanaria)」→ Run workflow で`KanariaDev`を選ぶ。必要なときだけ出す。

最初の1回は、`docs/distribution.md`の「Apple側の準備」と同じことを`tech.web-apps.kanaria-dev`についても行う。App ID `tech.web-apps.kanaria-dev`のApp Groupsには、開発版とKanariaの2つのApp Groupを選ぶ。
