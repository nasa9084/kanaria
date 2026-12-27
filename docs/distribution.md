# 自分でビルドして配布するには

このリポジトリから、自分の Apple Developer Program のアカウントで TestFlight・App Store に出すときの手順と、変えるところ。Mac がなくても、GitHub Actions だけで送れるようにしてある。

## 変えるところ

| 何を | どこ | メモ |
| --- | --- | --- |
| アプリの Bundle ID | `project.yml` の `KEYBOARD_APP_BUNDLE_ID` | キーボード拡張機能は `<この ID>.keyboard`（小文字）、App Group は `group.<この ID>` になる。App Store に出したあとは変えられない |
| 開発版（Kanaria Dev）の Bundle ID | `project.yml` の `KanariaDev`・`KanariaDevExtension` の `KEYBOARD_APP_BUNDLE_ID` | 使わないなら変えなくてよい。使うときは `Entitlements/KanariaDev.entitlements` の Kanaria の App Group と `Shared/AppGroup.swift` の `baseBundleID` も合わせる（`docs/kanaria-dev.md`） |
| テスト用ターゲットの ID の接頭辞 | `project.yml` の `options.bundleIdPrefix` | テストにしか使わないが、自分のものにそろえておく |
| チーム ID | `project.yml` の `APP_STORE_TEAM_ID` | Membership の Team ID（10 文字、秘密ではない）。空なら TestFlight への送信は何もせずに終わる |
| 表示名・著作権 | `project.yml` の `CFBundleDisplayName`、`Sources/Capsulets/About/AboutView.swift` の `copyright` | |
| プライバシーポリシー・サポートページ | `AboutView.swift` のリンク、`PurchaseSection.swift` の特定商取引法に基づく表示のリンク、`website/`、`.github/workflows/pages.yml` | `website/` は kanaria.web-apps.tech 用のページ。自分のページを使うなら、`website/` と `pages.yml` は消してよい |
| ビルド番号 | `.github/workflows/testflight.yml` の `BUILD_NUMBER_OFFSET` | ビルド番号は「ワークフローの実行番号＋この値」。新しいアプリなら 0 でよい |

## Apple 側の準備（最初の1回）

鍵の中身はチャットや PR に書かない。

1. [Certificates, Identifiers & Profiles](https://developer.apple.com/account/resources/identifiers/list) → Identifiers
   - App Group を登録: `group.<Bundle ID>`
   - App ID を2つ登録（Explicit）: `<Bundle ID>` と `<Bundle ID>.keyboard`。**大文字小文字まで `project.yml` と合わせる**（照合は大文字小文字を区別する）
   - 2つの App ID の Capabilities で App Groups をオンにし、上の App Group を選ぶ
2. [App Store Connect](https://appstoreconnect.apple.com/) → アプリ → ＋ → 新規 App。Bundle ID は上の `<Bundle ID>`。App Store Connect API にはアプリを作る口がないので、ここは手で作る
3. App Store Connect → ユーザとアクセス → 統合 → App Store Connect API → チームキーを **Admin** で作る。キー ID・Issuer ID・.p8 ファイル（ダウンロードは1回だけ）を控える
   - Admin が要るのは、配布用のクラウド証明書（Cloud-managed certificates）を API キーから使うため。App Manager のキーでは「You haven't been given access to cloud-managed distribution certificates」で失敗する報告がある（[Forums 698117](https://developer.apple.com/forums/thread/698117)）
4. GitHub → Settings → Environments → `testflight` を作る
   - Deployment branches は `main` だけ
   - Secrets: `ASC_KEY_ID`（キー ID）、`ASC_ISSUER_ID`（Issuer ID）、`ASC_KEY_P8`（.p8 の中身すべて）
5. `project.yml` の `APP_STORE_TEAM_ID` に自分のチーム ID を入れる
6. Actions → 「Upload to TestFlight (Kanaria)」→ Run workflow（main）。処理に十数分かかってから、App Store Connect の TestFlight に出る

## 送信のしくみ（`.github/workflows/testflight.yml`）

- 手で動かしたときだけ、main からだけ動く。秘密の値は Environment `testflight` にあり、PR で動く `test.yml` には渡らない
- `xcodebuild archive` は署名しない（`CODE_SIGNING_ALLOWED=NO`）。そのあと各バンドルを、そのターゲットの entitlements で ad-hoc 署名する（書き出しは archive の署名に入っている entitlements しか引き継がないため）
- 署名と送信は `-exportArchive` の自動署名（method `app-store-connect`、destination `upload`）だけで行う。配布用の証明書は Apple のクラウド証明書で、秘密鍵は CI に来ない
  - archive で署名させると、まっさらな CI のマシンで毎回「Apple Development」の証明書が API で作られ、上限に達して失敗する
- 失敗した実行の Re-run は同じビルド番号になるので、送り直すときは新しく Run workflow する
- Zenzai のモデル（zenz-v3.2-small・zenz-v3.2-xsmall、CC BY-SA 4.0）は `.github/scripts/fetch-zenzai-model.sh` で取ってきてアプリに入れる（リポジトリには入れない）。アプリが約 95MB 大きくなる

## うまくいかないとき

- 「cloud-managed distribution certificates」の権限エラー: キーの役割が Admin か確かめる。Admin でも出るときは、Apple 側の権限の更新が要った例がある（[Forums 810658](https://developer.apple.com/forums/thread/810658)）
- 「No profiles for ...」: App ID と App Group（大文字小文字まで）、チーム ID がそろっているか
- 「maximum number of certificates」: 以前の設定で作られた「Created via API」の Apple Development 証明書がたまっている。使っていないものを Revoke する
- 「No suitable application records were found」: App Store Connect のアプリが無いか、Bundle ID が違う

## App Store に出すときのメモ

- 更新内容は`CHANGELOG.md`にだけ書く。アプリの「このアプリについて」→「更新履歴」に出るのはこのファイルで、App Storeの「このバージョンの新機能」にも同じ文を使う（行頭の「- 」を「・」にし、「### 新機能」の行は消して、ほかの見出しは「### 」を取る）
  - 使う人に関わる変更は、その変更のPRで、出す予定のバージョンの「### 新機能」か「### 直したこと」の下に書く。書けるのは`## バージョン`・`### 見出し`・1行の`- 変更`だけ。太字やリンクなどは使えない
  - `MARKETING_VERSION`のバージョンが`CHANGELOG.md`にないと、単体テストが失敗する
- 大きな新機能があるバージョンでは、`Sources/Capsulets/About/WhatsNew.swift`の`all`にも、目玉の機能だけを書く（1つでもよい）。更新してから初めてアプリを開いたときに、1回だけ紹介の画面が出る
  - 書かなければ、そのバージョンでは何も出ない（小さな更新はこれでよい）。全部の変更は、画面の「すべての変更を見る」から更新履歴で見られる
  - 初めて使う人には出ない。何版か飛ばして更新した人には、まだ見ていない中でいちばん新しい紹介だけが出る
- プライバシーマニフェストはアプリと拡張機能それぞれにある（`Apps/*/PrivacyInfo.xcprivacy`。追跡なし・収集なし。理由が要る API は UserDefaults と、拡張機能だけが使う起動からの経過時間（キーや候補を押していた時間を測る））。通信するコードはなく、データは端末の中だけなので、「App のプライバシー」は「データの収集なし」で答えられる
- 輸出規制は `ITSAppUsesNonExemptEncryption = NO` を付けてある
- [App Review Guidelines 4.4.1](https://developer.apple.com/app-store/review/guidelines/)（キーボード拡張）: 次のキーボードへ切り替えられること（iOS が地球儀を出さない端末では、地球儀キーが フリック → QWERTY → 次のキーボード）、フルアクセスなしでも動くこと（フルアクセスが要るのはクリップボードの入力・キー音・ログ・学習リセット完了の印だけ）
- 審査メモには、キーボードの入れ方と、フルアクセスで何をするかを書く。アプリの設定画面の先頭（`KeyboardSetupView`）にも同じ説明がある
- スクリーンショットは Actions の「Screenshots」（手動）で撮れる（artifact `screenshots-medium`・`screenshots-large`）
