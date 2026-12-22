# zenzのエンジン

Zenzaiのモデル（zenz）で候補に点数を付ける部品。変換エンジンには依存しない（いまはMozcの候補の並べ替えに使う）。azooKeyは自分のllama.cppでZenzaiを動かすので、これを使わない。

- `LLAMA_COMMIT`: 使うllama.cppのコミット。[azooKey/llama.cpp](https://github.com/azooKey/llama.cpp)（ggml-orgのものにzenzのトークナイザを足したもの）から取る
- `kanaria/`: Swiftから呼ぶCの窓口（`headers/kanaria_zenz.h`）と、そのCMakeの設定。「プロンプトと候補を渡すと点数が返る」だけで、プロンプトの形式はSwift側（`Packages/Zenz`）が決める
- `build.sh`: macOSでビルドし、`out/KanariaZenz.xcframework`（静的ライブラリ、iOS実機とシミュレータ）を作る。途中で、同じものをMac用にも作って本物のモデルで試す

## azooKeyのllama.cppとぶつからないようにする

キーボードにはazooKeyのllama.cpp（`llama.framework`）も入る。同じ名前が2つあると、片方がもう片方の関数を呼んでしまう。そこで次のようにしている。

- 1つのオブジェクトにまとめ、外から見える名前を`kanaria_zenz_*`だけにする。ほかの名前が見えていたら`build.sh`が失敗する
- Metalを外す（GPUは使わない）。MetalのObjective-Cのクラス名は隠せないため

## 更新のしかた

1. `zenz/`を変えるPRを出す。`.github/workflows/zenz.yml`がビルドして試す
2. マージすると、mainのワークフローがプレリリース`zenz-<コミット>-<ハッシュ>`を公開する
3. そのサマリーに出る`url`と`checksum`を`Packages/Zenz/Package.swift`に書く
