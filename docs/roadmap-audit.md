# Mill 100項目棚卸し（第22巡・2027-01-01）

参照: 初版ロードマップ（2cda5be）、専用ブランチ 97788cb までの実装と今回の差分。I = ソース実装／テスト追加済み（すべての実機検証完了を意味しない）、P = 部分実装または検証待ち、D = 未着手・ユーザー判断/公開構成待ち。CIは個別commitごとに確認。公開準備度への単純換算不可。

| # | 元の要件 | 状態 | 根拠・残り |
|---:|---|:---:|---|
| 1 | 再現できるXcodeプロジェクトとMillAppの起動ターゲットを作る。 | I | project.yml, MillApp.swift; CI has built prior heads |
| 2 | 最低対応OSをSwiftData利用条件に合わせ、READMEに明記する。 | I | README/project.yml iOS 17 |
| 3 | GoogleMobileAdsの依存関係を固定し、API互換性を実機で確認する。 | D | No advertising SDK; deliberate hold, ads.md |
| 4 | 広告を使わないDebug構成を用意し、カード画面をネットなしで起動可能にする。 | I | No SDK in either config |
| 5 | AppIcon・起動画面・Bundle IDをリリース構成で定義する。 | P | Placeholder icon, bundle and launch defined; signing not verified |
| 6 | SwiftDataのコンテナ作成失敗時に復旧案内を表示する。 | I | MillApp non-destructive recovery |
| 7 | カードの反転・次への遷移を状態機械に変え、連打を無視する。 | I | CardSession stable state transitions |
| 8 | 表示対象を配列indexではなく安定IDで追跡し削除後のずれを防ぐ。 | I | PersistentIdentifier and stable IDs |
| 9 | 画面上部の透明タップ領域を明示的な単語管理ボタンに変える。 | I | ContentView manage button |
| 10 | 新規・反転・次・削除後の動作を最小UIテストで固定する。 | I | MillUITests create/reveal/cycle/delete earlier CI |
| 11 | Wordに永続UUIDを持たせて旧データから移行する。 | I | Word optional stableID, CardStore.prepare |
| 12 | 問題と答えの先頭末尾空白を除去し、空文字登録を拒否する。 | I | CardDraft validation |
| 13 | 重複カードを検知し、上書き・別カードの選択を提供する。 | I | CardStore duplicate and confirmation choices |
| 14 | 単語帳Deckモデルを定義し既存カードを初期デッキに移す。 | I | Deck and initial migration |
| 15 | カード並び順と作成・編集日時を別々に管理する。 | I | Word sortOrder/createdAt/updatedAt |
| 16 | 単語と例文・読みを別フィールドで保存できるようにする。 | I | Word reading/example |
| 17 | 重要度とタグを付け、複数デッキ横断フィルタを実装する。 | I | Word tags and importance; filter across selected decks |
| 18 | 削除を取り消せる一時トラッシュを実装する。 | I | TrashView soft delete and restore |
| 19 | 保存失敗のエラーをユーザーに表示し入力を失わせない。 | I | SettingsView error and rollback |
| 20 | スキーマバージョンと旧版移行テストを追加する。 | P | Original three-field disk fixture and stable-ID reopen passed at 5c40a1e CI 53073362367 (5.750s); explicit production version plan deferred |
| 21 | ReviewLogにカードID・回答日時・正誤を記録する。 | I | ReviewLog stable card and direction |
| 22 | 未学習・復習中・定着済みの状態をID単位で管理する。 | I | ReviewEngine states |
| 23 | 正解／不正解／難しいの自己評価ボタンを追加する。 | I | ReviewView rating buttons |
| 24 | 次回復習日を回答結果から決定し、今日の復習対象を抽出する。 | I | ReviewEngine interval/due |
| 25 | 同日の連続不正解で復習間隔を調整する。 | I | Same-day retry interval |
| 26 | 期限超過のカードを優先し、表示順を安定化する。 | I | Stable due ordering |
| 27 | 一日に学ぶ新規カード数を設定可能にする。 | I | New-card limit |
| 28 | セッション途中終了後、次回に未回答カードから再開する。 | I | Persisted session and review log resume |
| 29 | 問題→答えと答え→問題の両方向学習を選択可能にする。 | I | Direction setting |
| 30 | 固定時計を使い復習日の計算と日付境界をテストする。 | I | ReviewEngineTests fixed calendar/date boundaries |
| 31 | 単語一覧に検索欄を加え、読みと答えも検索対象にする。 | I | SettingsView normalized search |
| 32 | カードの文字を編集する画面を追加し変更を即反映する。 | I | SettingsView edit |
| 33 | 複数カードをまとめて選択して別デッキに移す。 | I | Explicit select and move |
| 34 | デッキ名・色・アイコンを編集できるようにする。 | I | DeckEditorView appearance |
| 35 | CSVの列マッピング画面を作りプレビュー後に取り込む。 | I | CSVImportView mapping and preview |
| 36 | インポート時の引用符・改行・文字コードを検証する。 | I | CSVImport parser UTF-8/UTF-16, limits |
| 37 | 重複の統合プレビューを示し、登録前に選択させる。 | I | Duplicate policy preview |
| 38 | カードを複製して派生問題を素早く作れるようにする。 | I | Duplicate draft swipe |
| 39 | 質問・答えに最大文字数を設け長文を折り返す。 | I | 2,000 character limit and wrapping |
| 40 | 取込処理の失敗行だけを再試行できるレポートを出す。 | I | Failed save row retry and invalid-row report |
| 41 | 学習開始前に今日のカード数と所要時間の目安を表示する。 | I | ReviewView estimated time/count |
| 42 | 上下に分離した現行カードを一枚の表裏カードに整理する。 | I | One two-sided card |
| 43 | カードを見せる前は答えがVoiceOverに漏れないようにする。 | I | Front-only review and home answer/reading/example hidden before reveal; new forward/reverse fixture UI pending; actual VoiceOver pending |
| 44 | スワイプによる評価に加えボタンによる同操作を残す。 | I | Swipe and button |
| 45 | 最後に操作したカードへ戻る一段階Undoを実装する。 | I | One-level Undo, model tests |
| 46 | 途中保存状態を明示してセッション終了の不安をなくす。 | I | Resume/save state UI |
| 47 | カード0件時にサンプル作成とCSV取込を並べる。 | I | Sample or CSV empty-state |
| 48 | 問題文長に応じてDynamic Typeとスクロールを使い分ける。 | I | Single scroll viewport and natural card height at accessibility5; 39d6925 CI53086099394 actual 57.086s long-card reveal/next/review pass; device pending |
| 49 | 学習中に広告が評価ボタン位置を押し上げないようにする。 | I | No ads in gameplay; SDK not integrated |
| 50 | Reduce Motion有効時は3D反転をフェードに置き換える。 | I | Motion setting disables transition; no 3D flip |
| 51 | 今日の完了数・新規数・復習残数をダッシュボードに出す。 | I | ProgressDashboard counts |
| 52 | 日別の正誤率を実回答ログから描画する。 | I | ReviewStatistics date groups |
| 53 | カード単位の直近評価と次回復習日を表示する。 | I | Card-wise latest and due |
| 54 | 苦手カードだけの短いセッションを自動作成する。 | I | Weak due short session |
| 55 | 週次の学習時間をアプリ起動時間でなく学習画面滞在で測る。 | I | Foreground review duration |
| 56 | 連続学習日数を端末タイムゾーンの暦日から算出する。 | I | Calendar streak |
| 57 | デッキごとの到達率を定着済み数で示す。 | I | Deck mastery by direction |
| 58 | 誤答頻度上位カードを上限付きで一覧化する。 | I | Top 10 wrong cards |
| 59 | 統計の対象期間7日・30日・全期間を切替可能にする。 | I | 7/30/all filters |
| 60 | 誤って記録された評価を修正し統計を再計算できるようにする。 | I | Latest rating correction |
| 61 | カード読み上げを端末内TTSで行い速度を選べるようにする。 | I | ReviewSpeech local TTS and rate |
| 62 | 答え表示前の自動読上げを問題文のみに限定する。 | I | Manual surface-only speech |
| 63 | 発音・例文を必要なカードだけ追加できるようにする。 | I | Reading/example fields |
| 64 | キーボードのSpaceと方向キーで学習可能にする。 | I | Keyboard shortcuts |
| 65 | 選択状態を色だけで示さず文字・形も併用する。 | I | Text/icons and selection check |
| 66 | 大きな文字でもカード評価ボタンが重ならないようにする。 | I | Stack speech/status controls at accessibility5; same CI actual reveal/rating completion pass; device pending |
| 67 | VoiceOverの順序を問題→回答→評価に固定する。 | P | Persistent prompt before answer, optional detail and rating; 6fd677f CI53136222653 job164543556133 real home/forward/reverse recall and order pass 27.744s; actual VoiceOver focus order unchecked |
| 68 | 英語・日本語のUI文字列をローカライズファイルへ移す。 | P | 338 matched Japanese/English keys, format parity CI; explicit localized first-run sample/default deck, duplicate message, review and restore counts; 97788cb CI53122743475 job164501483802 real English sample/duplicate/cancel/old Tokyo retained 40.153s; bundle and 336-key parity passed; full UI/plural audit remains |
| 69 | 復習通知は自分が選んだ時刻だけに設定する。 | I | User-selected daily reminder |
| 70 | 通知から該当デッキの今日の復習へ直接移動する。 | P | Scoped navigation and explicit named scope; DEBUG isolated route UI covers target-only, trash exclusion, completion and missing target; 35f56cd CI53245566641 job164890647271 target-only and missing-deck UI passed 18.815s; physical notification tap pending |
| 71 | CSVエクスポートでカードとデッキ情報を保存する。 | I | CSV export |
| 72 | レビュー履歴付きJSONのバックアップ・復元を実装する。 | I | JSON including logs, add-only restore |
| 73 | 復元前にデータ差分と置換・追加の範囲を表示する。 | P | Per-record-type additions/identical/conflict/blocked counts; changed disposition identities trigger stale-preview reconfirmation even when totals match; same-count/different-ID stale preview native SwiftData test passed 4b24d9c CI53269651460; new DEBUG isolated real-view JSON decode → preview per-category counts → cancel (2 decks/2 cards/0 reviews unchanged) → add only (3 records) → replay has zero additions → original answer preserved UI regression; file picker/real device not yet verified; destructive replacement intentionally absent |
| 74 | データ全削除前に件数を表示し二段階の同意を求める。 | I | Two-step explicit reset and rollback |
| 75 | クラウド同期は希望者向けの機能として設計しオフラインを維持する。 | P | privacy-design.md opt-in concept only |
| 76 | 同期競合の最終更新情報を保存し消失を防止する。 | P | Updated timestamps; no live cloud conflict logic |
| 77 | 広告とは独立にカードデータを外部送信しない設計を文書化する。 | I | privacy-design.md local-only |
| 78 | クラッシュログに問題・答えの生テキストを含めないようにする。 | P | Static code review, crash SDK/platform audit pending |
| 79 | 小学生等の利用を想定し広告設定とプライバシー回答を見直す。 | P | No ads/analytics, store age/privacy decision pending |
| 80 | 実際のSDK挙動と公開プライバシー文書を照合する。 | D | Shipping SDK/OS disclosure and policy reconciliation needs release configuration |
| 81 | 1000枚のデッキで起動からカード表示までの時間を測定する。 | P | 1000-card disk reopen 0.114s; seeded simulator launch to first card 6.132s in 5c40a1e CI, physical startup pending |
| 82 | 10万件のReviewLogから今日の復習を抽出する性能を測る。 | I | 100k review index/plan/due 0.267 s macOS CI earlier |
| 83 | 一覧を遅延読み込みしスクロール時のメモリを計測する。 | P | 50-row paging; 6fd677f CI53136222653 real 50→100/1000 and off-page search pass 21.819s; 5758bb1 CI53220443066 model/core pass, but scroll measurement matched underlying home card and failed; f75c255 CI53232776040 job164849505518 separate scoped 100-row traversal passed 91.971s, 3 samples mean peak 71,753.280 kB / absolute 71,119.765 kB / delta 103.765 kB / clock 11.323s; paging+off-page search 16.553s; 35f56cd CI53245566641 later measurement failed when both rows visible on return; 48b8083 CI53257888838 job164929872487 both visibility conditions passed 81.353s; 3-sample mean peak 70,912.171 kB, absolute 70,311.424 kB, delta 207.531 kB, clock 12.477s; 4b24d9c CI53269651460 job164967025708 passed 3-sample traversal 134.492s (clock mean 32.014s, high relative SD 40.002%, peak 71,922.517 kB / absolute 71,294.464 kB / delta 278.528 kB; runner variability, not proof of regression), paging/off-page search 16.590s; physical device and full data-fetch paging pending |
| 84 | デッキ削除の参照整合性をテストする。 | I | Empty deck and references/rollback tests passed at 5c40a1e CI |
| 85 | CSVの不正行・重複・Unicode入力の自動テストを作る。 | I | Parser malformed/duplicate/Unicode tests |
| 86 | カード編集中のバックグラウンド遷移で入力保持を確認する。 | P | In-memory draft and background/close cancellation UI passed at 5c40a1e CI; process termination not persisted |
| 87 | 端末時刻変更を含む日次スケジューラのテストを追加する。 | I | Fixed calendar/DST/timezone test; physical clock pending |
| 88 | 広告が失敗した際の空白レイアウトをUIテストで確認する。 | D | No ad SDK; ad-failure layout not applicable until approved |
| 89 | VoiceOverと最大文字サイズの実機テスト手順を用意する。 | P | Manual steps + accessibility5 home/review simulator pass CI53086099394 57.086s; actual VoiceOver/physical device pending |
| 90 | CIでビルド・ユニットテストを通し、公開前の必須チェックにする。 | I | CI core, iOS UI and release; required branch protection not verified |
| 91 | 記憶の定着を短時間で支援する対象ユーザーを一つに絞る。 | D | Product positioning decision |
| 92 | 競合単語帳と比較してMill独自のカード体験を言語化する。 | P | Proposed no-account local two-way spaced review; competitive validation remains |
| 93 | サンプルデッキに著作権上利用可能な自作問題を用意する。 | I | Original sample cards |
| 94 | オンボーディングを自作カード3枚の学習完了まで短縮する。 | I | 820d3d8 CI53111628735 job164466663363 real 3 self-authored cards → 3 correct front/back ratings → completion/due none, 126.393s; optional 1-card start |
| 95 | 広告はセッション終了画面を第一候補とし学習を邪魔しない配置にする。 | D | Ads policy design only, no SDK |
| 96 | 無料と有料の違いを明示し復習の基礎機能は阻害しない。 | D | No monetization decision |
| 97 | 購入復元や広告非表示を採用する場合、Sandboxで確認する。 | D | No purchase restore sandbox |
| 98 | App Store用の日本語説明・画像・審査用手順を作る。 | P | README/release checklist, no actual App Store assets/listing |
| 99 | 小規模テストで翌日再訪率とカード作成離脱を測定する。 | D | User research/opt-in metrics not collected |
| 100 | 指標が改善しない場合は単独開発を停止し共通復習モジュールへ統合する。 | D | Product decision after evidence; no automatic shutdown |

第29巡 #73：fadb8a0 CI53282271501 core・16 model・既存13UI成功。追加復元UIは実集計6項目まで成功後、DisclosureGroupタップ後内訳IDが取得できず失敗。内訳を明示的な44ptボタンと個別Form行、展開状態・リセットに変更し、実UIで非表示→展開→各件数→取消・追加・再読込を引き続き検証。新CI・実機ファイル選択未確認。

第30巡 #73：6ab151f CI53294510460/job165046155845 core・16 model・14 UI・Release全成功。追加復元の集計/展開/取消/追加/再読込/原文保持実UI252.310s。新版は非対応version・20MB超・file open errorを区別し、picker取消では前の差分を維持、新規選択は旧差分を破棄。DEBUG合成version999→未変更件数→正常復元UI追加。実ファイル選択/実機は引き続き未確認。

集計: I 75 / P 16 / D 9
