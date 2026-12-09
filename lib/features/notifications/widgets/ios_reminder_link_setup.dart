const iosReminderLinkSetup = '''
1. iPhone の「リマインダー」で通常のリスト「O.R.L.O.」を1つ作成します。スマートリストは使いません。このリストに個人用リマインダーを混在させないでください。

2. 「ショートカット」で「OR-APP Reminder Link」を1つ作成します。
   「入力から辞書を取得」の入力を「ショートカットの入力」に設定します。辞書から version、requestId、operations を「辞書の値を取得」で読み、変数 V、Request、Operations に保存します。V が 1 でない、Request が空、または件数が1〜4件以外なら「停止して出力」で終了します。

3. 「各項目を繰り返す」の入力を Operations に設定します。各辞書から action、sourceType、sourceId、occurrenceId、title、body、dueAt を取得します。sourceType が schedule、reminder、diagnostic のいずれか、action が upsert、remove、test のいずれかで、sourceId と occurrenceId が空でないことを条件分岐で確認します。test は diagnostic のみです。不正ならこの項目の Outcome を invalid_payload とし、検索・変更は行いません。

4. 有効な項目では「テキスト」で Marker を作成します。内容は OR-APP:[sourceType]:[occurrenceId] です。角括弧部分には各変数を挿入します。「リマインダーを検索」の条件を「リスト が O.R.L.O.」かつ「メモ が Marker を含む」に設定します。この結果をそのまま変更対象にしないでください。完了済みで絞り込まず、件数制限も設定しません。空の「リスト」を Matches に設定してから、候補を「各項目を繰り返す」で調べ、「リマインダーの詳細を取得」でメモを取り出し、「テキストを分割」で改行区切りにし、「リストから項目を取得」の最初の項目が Marker と完全一致する候補だけを Matches に追加します。候補の数ではなく Matches を「カウント」します。複数なら Outcome を conflict とし、変更しません。

5. action が remove の場合、0件なら Outcome は missing。1件なら Matches の項目にだけ「リマインダーを削除」を実行します。削除後、同じ検索と先頭行の完全一致をやり直し0件なら Outcome は removed、残っていれば failed にします。

6. action が upsert または test の場合、「入力から日付を取得」に dueAt を渡します。この日時は ISO 8601 のオフセット付きです。日付が1個に変換できなければ Outcome を invalid_date にして作成・編集を行いません。変換した Date を時刻付きで使用します。
   0件なら「新規リマインダーを追加」でタイトルを title、リストを O.R.L.O.、通知を「時刻」または「指定した時刻」、日時を Date、メモを Notes にします。Notes は「テキスト」アクションで1行目を Marker、2行目以降を body に設定します。
   1件なら「リマインダーを編集」を使い、Matches の1件のタイトルを title、期限を Date（時刻付き）、完了をオフに設定します。メモを上記の Notes に更新します。照合には常にメモの1行目だけを使います。
   同じ検索と先頭行の完全一致をやり直し、1件でタイトル・期限（分単位で照合）・通知・未完了を確認できた場合だけ、0件分岐は created、1件分岐は updated を設定します。確認できなければ failed を返します。「リマインダーの詳細を取得」または検索の「通知あり」条件で確認します。機種のアクションで編集後の通知を確認できなければ failed を選びます。

7. 各繰り返しの最後に「辞書」を置きます。キーは requestId（Request）、occurrenceId（項目の occurrenceId）、outcome（Outcome）です。「繰り返しの結果」を Results に保存します。繰り返しの後に「辞書」を置き、version を数値 1、requestId を Request、results を Results（リスト型）に設定します。「入力からテキストを取得」でその辞書を JSON テキストに変換し、「停止して出力」でそのテキストを返します。各項目の最後の出力を辞書にそろえてください。

8. 初回実行のリマインダーへのアクセスは許可してください。削除が確認されたら、対象が O.R.L.O. の管理項目であることを確認して許可します。ショートカットが途中で停止した場合は結果を返さない設定とし、作成済みか不明な項目は同じ Marker で再照合します。

9. OR-APP で「TEST REMINDER」を押して準備し、「OPEN SHORTCUT」を押します。戻り先で結果をコピーし、ホーム画面の OR-APP の通知設定で「IMPORT SHORTCUT RESULT」を押します。Safari とインストール済みアプリで保管領域が分かれる場合にもこの手順を使います。作成結果の照合後、iOS REMINDER LINK を選択できます。通知を待つ前に「リマインダー」で2分後（分単位）の日時を確認してください。診断項目は後から「CLEAN UP TEST REMINDERS」で削除できます。

10. SCHEDULE / REMINDER 保存後はこの画面で「SYNC PENDING REMINDERS」→「OPEN SHORTCUT」→結果の照合を実施します。既存の通知投影に合わせて最大120日分を対象とします。1回最大4件で、残件は再度実行します。期限直前は確認が間に合わず両方から通知される場合があります。OR-APP を閉じている間は次回分を転送しません。WEB PUSH へ戻すときは管理済みの通常リマインダーの削除結果を照合してから切り替わります。
''';
