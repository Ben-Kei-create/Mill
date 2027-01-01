# Mill 保存モデルの履歴

- 旧構成 (main `2cda5be`): `Word(question, answer, createdAt)` のみ。
  旧アプリは SwiftData の暗黙スキーマで起動した。
- 現在の構成: `Word` の既存3フィールドを保持し、任意項目を追加。`Deck`、
  `ReviewLog` を追加。読み込み後に `CardStore.prepare` でID・初期単語帳・順序を補完する。
- `LegacyDiskMigrationTests` は旧モデル定義から一時ディスクストアを新規作成し、
  実アプリと同じ現行モデルセットで開く。内容・UTF-8・日時・重複質問・ID・順序・
  二回目の起動を検証する。実ユーザーのDBにはアクセスしない。CI結果が出るまでは未検証。
- 現行配布済みストアも暗黙スキーマを使用してきたため、ここでは実運用の
  `VersionedSchema` / `SchemaMigrationPlan` を無条件に切り替えない。
  将来導入する場合は旧3フィールドと現行暗黙ストアの双方の互換性を隔離環境で確認し、
  失敗時に削除・初期化しない既存の起動エラー方針を保つ。
