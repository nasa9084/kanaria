# zenzのエンジン

Zenzaiのモデル（zenz）で候補に点数を付ける部品。変換エンジンには依存しない（いまはMozcの候補の並べ替えに使う）。azooKeyは自分のllama.cppでZenzaiを動かすので、これを使わない。

- `ZENZINFER_COMMIT`: 使う[ZenzInfer](https://github.com/nuskey8/ZenzInfer)のコミット。zenz専用のエンジンで、llama.cppより速く、メモリも少ない
- `kanaria/`: Swiftから呼ぶCの窓口（`headers/kanaria_zenz.h`）。「読み・前の文・候補を渡すと点数が返る」だけで、プロンプトの形式はZenzInferが決める
- `build.sh`: macOSでビルドし、`out/KanariaZenz.xcframework`（静的ライブラリ、iOS実機とシミュレータ）を作る。Zigは決めた版を取ってくる。途中で、同じものをMac用にも作って本物のモデルで試す

## 配布されているものを使わず、自分でビルドする理由

- **速さ**: ZenzInferが配るiOS用のものには、計算を約3倍速くする命令（SDOT）が入っていない。ここでは、SDOTを使うものと使わないものの2つを入れ、CPUを見て選ぶ（`kanaria/kanaria_zenz.cc`）。SDOTがないのは、iOS 17が動く中ではA12（iPhone XS・XR）だけ
- **App Store**: Zigの標準ライブラリは、Appleが公開していない関数（`__ulock_wait2`など）を呼ぶ。審査で却下されるおそれがあるので、ファイルを開く・スレッドを待たせるといった部分を、公開の関数だけで書いたものに替えている（`kanaria/kanaria_zenz.zig`の後半）。呼んでよい関数は`build.sh`の`allowed-symbols`にあり、ほかを呼んでいたらビルドが失敗する

外から見える名前は`kanaria_zenz_create`・`kanaria_zenz_destroy`・`kanaria_zenz_scores`だけにする。ほかの部品と名前がぶつからないようにするため、ほかの名前が見えていたら`build.sh`が失敗する。

## 更新のしかた

1. `ZENZINFER_COMMIT`などを変えるPRを出す。`.github/workflows/zenz.yml`がビルドして試す。ZenzInferの`build.zig.zon`にあるZigの版が変わっていたら、`build.sh`の版とSHA-256も変える
2. マージすると、mainのワークフローがプレリリース`zenz-<コミット>-<ハッシュ>`を公開する
3. そのサマリーに出る`url`と`checksum`を`Packages/Zenz/Package.swift`に書く。Cの窓口を変えたときは、`Packages/Zenz`のSwiftも同じPRで直す
