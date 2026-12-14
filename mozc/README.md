# Mozc（変換エンジンの選択肢）

azooKeyのほかに、設定でMozcを変換エンジンとして選べるようにするための部品（#41）。キーボードではまだ使っていない。

- `MOZC_COMMIT`: 使うMozc（google/mozc）のコミット
- `kanaria/`: KanariaからSwiftで呼ぶCの窓口（`kanaria_mozc.h`）と、そのBazelの設定。ビルドのときにMozcのソースの`src/kanaria`へ写す
- `build.sh`: macOSでMozcを取ってきてビルドし、`out/`に`KanariaMozc.xcframework`（静的ライブラリ、iOS実機とシミュレータ）と`mozc.data`（変換用の辞書）を作る。途中で、ビルドしたMac上で`mozc.data`を使って変換を試す
- CIは`.github/workflows/mozc.yml`（`mozc/`を変えたときと手動）。できたものはArtifactの`mozc`に入る

ライセンス: MozcのコードはBSD-3-Clause。辞書（`mozc.data`）にはIPAdic・ICOTの条件があり、アプリに組み込むときにオープンソースライセンスの画面へ表記を足す。
