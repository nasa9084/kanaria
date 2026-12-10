# 記法キー（Markdown など）

候補の欄とキーの間に、記法を入れるキーを 1 列出す機能。中身は「記法プロファイル」（`Shared/Keyboard/SyntaxProfile.swift`）で決まる。

## プロファイルの重ね方

- プロファイルは `base` に別のプロファイルを指定して、その上に重ねられる
- 重ねる側のキーは、`id` が base のキーと同じならその場所で置き換え、違えば末尾に足す
- 「Markdown + Hugo」は Markdown を base にして、見出しキー（`heading`）を ## 始まりに置き換え、ショートコードのキー（`hugo-shortcode`）を足している
- 新しい記法（別の静的サイトジェネレーターなど）は、`SyntaxProfiles.all` にプロファイルを 1 つ足すだけでよい（列の左端のキーで選べるようになる）。型は Codable なので、あとでユーザーが作ったものをファイルから読むこともできる

## キーの動作（SyntaxAction）

- `template`: `{sel}` が選択中の文字、`{|}` がカーソルの位置。何も選んでいないときは `{sel}` の位置にカーソルを置く
- `toggleLinePrefix` / `cycleLinePrefix`: 行頭の記号を付ける・外す・置き換える。iOS のキーボードはカーソルの移動・後ろへの削除・挿入しかできないので、カーソルを古い記号の直後へ動かして消し、新しい記号を入れて戻す（`SyntaxEditor.lineEdit`）

## 表示の切り替え

- アプリには設定を置かない（常に記法キーで打ちたい人はいないので、必要なときにキーボードで出す）
- 出す・隠すは地球儀キーの長押しメニューの一番上。最初は隠れている
- 列の左端のキーで次のプロファイルへ切り替える（MD → Hugo → MD …）
- どちらもキーボード側の UserDefaults に覚え、次に開いたときもそのまま
- 出している間、キーボードの高さは `KeyboardView.syntaxRowHeight` だけ高くなる

## あとで足せること

- 入力欄に合わせた自動の切り替え（Letterpush の本文欄では出す、など）。Letterpush 側が `textContentType` などで合図し、`KeyboardState.prepare(for:)` で見て `showsSyntaxRow` と `syntaxProfile` を決める形にできる。今は手動の切り替えだけ
