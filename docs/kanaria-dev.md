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

## TestFlightに出す

Actions →「Upload to TestFlight (Kanaria)」→ Run workflow で`KanariaDev`を選ぶ。必要なときだけ出す。

最初の1回は、`docs/distribution.md`の「Apple側の準備」と同じことを`tech.web-apps.kanaria-dev`についても行う。App ID `tech.web-apps.kanaria-dev`のApp Groupsには、開発版とKanariaの2つのApp Groupを選ぶ。
