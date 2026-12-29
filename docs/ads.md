# 広告の再統合条件

旧版は GoogleMobileAds の GAD 系 Swift API とテスト広告 ID を直接呼び出していました。
本版では広告なし Debug/Release の起動と学習動作を先に確立し、広告 SDK をリンクせず、広告リクエストも送りません。
既存の収益化方針を放棄したわけではありません。

広告を再導入する際は、Google の公式 [iOS SDK導入](https://developers.google.com/admob/ios/quick-start?hl=ja) と [バナー実装](https://developers.google.com/admob/ios/banner) に従い、事業者が承認した本番用 App ID・広告ユニット ID、同意管理、SDKの固定バージョンを確認します。
確認したテスト用構成でのみテスト広告を使い、ネットワークがないときも学習を妨げないことを実機で検証します。
広告 SDK の初期化やプライバシー回答を未検証のままストア提出しません。
