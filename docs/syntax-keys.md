# 記法キー（Markdown など）

Markdown などを書く入力欄でだけ、候補の欄とキーの間に記法を入れるキーを 1 列出す。中身は「記法プロファイル」（`Shared/Keyboard/SyntaxProfile.swift`）で決まる。

## いつ出るか

- 入力欄の `textContentType` が、プロファイルの `contentTypes` のどれかのときだけ出る（大文字小文字は区別しない）
  - Markdown: `markdown`、`net.daringfireball.markdown`（Markdown の UTI）
  - Markdown + Hugo: `markdown+hugo`
- アプリ側は `textView.textContentType = UITextContentType(rawValue: "markdown+hugo")` のように設定する（iOS が用意している値ではない独自の値）
- キーボードにもアプリにも手動の切り替えは置かない（常に記法キーで打ちたい人はいないので、欄が求めたときだけ出す）
- 表示のたびと、入力欄が変わったとき（`textDidChange`）に見直す。キーボードのログに「記法キー: …」と、欄の「内容」（textContentType）が残る

## プロファイルの重ね方

- プロファイルは `base` に別のプロファイルを指定して、その上に重ねられる
- 重ねる側のキーは、`id` が base のキーと同じならその場所で置き換え、違えば末尾に足す
- 「Markdown + Hugo」は Markdown を base にして、見出しキー（`heading`）を ## 始まりに置き換え、ショートコードのキー（`hugo-shortcode`）を足している
- 新しい記法（別の静的サイトジェネレーターなど）は、`SyntaxProfiles.all` にプロファイルを 1 つ足し、`contentTypes` を決めるだけでよい

## キーの動作（SyntaxAction）

- `template`: `{sel}` が選択中の文字、`{|}` がカーソルの位置。何も選んでいないときは `{sel}` の位置にカーソルを置く
- `toggleLinePrefix` / `cycleLinePrefix`: 行頭の記号を付ける・外す・置き換える。iOS のキーボードはカーソルの移動・後ろへの削除・挿入しかできないので、カーソルを古い記号の直後へ動かして消し、新しい記号を入れて戻す（`SyntaxEditor.lineEdit`）

## 高さ

- 出している間、キーボードは `KeyboardView.syntaxRowHeight` だけ高くなる（`KeyboardViewController` が高さの制約を変える）
