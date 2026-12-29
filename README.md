# Mill

iOS 17 以降向けのシンプルな質問・回答カード学習アプリです。カードは SwiftData に端末内保存されます。

## 開発環境

- Xcode 16 以降、iOS 17 以降 (SwiftData)
- XcodeGen 2.44.1（プロジェクト定義: `project.yml`）
- 基本ビルドは広告 SDK・API キー・ネットワーク接続なしで動作する設計です。

XcodeGen の [2.44.1](https://github.com/yonaskolb/XcodeGen/releases/tag/2.44.1) を導入後:

```sh
xcodegen generate --spec project.yml
open Mill.xcodeproj
swift test
```

共有スキーム Mill を選び、iPhone Simulator で起動します。
署名付き実機ビルドは自分の Team と Bundle ID を設定してください。リリース用の ID は未確認です。
Swift Package のロジックテストは `swift test`、画面テストは Mill スキームの Test から行います。

## 最初の改善

- 順番ではなく永続化 ID によってカードを追跡し、追加・削除・並べ替え後も表示と答えがずれないようにした。
- 問題表示 → 答え確認 → 次のカードの操作を分離。遅延コールバックを削除した。
- 単語管理ボタン、空状態、入力検証、保存エラー、データを消さない再試行画面を追加した。
- 画面は広告なしのベースライン。未検証の AdMob リクエストを実行しない（[再統合条件](docs/ads.md)）。

詳しい変更範囲と未検証項目は [P0記録](docs/roadmap-progress.md) を参照。
