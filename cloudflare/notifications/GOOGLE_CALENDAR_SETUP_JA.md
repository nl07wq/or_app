# Google Calendar Link の初回設定

Google Calendar Link は、OR-APP で保存した通知を専用の **O.R.L.O.** カレンダーに自動登録します。Schedule と Reminder の原本は OR-APP に残ります。既定の配信方法は WEB PUSH です。

## 管理者の設定（一度だけ）

1. Google Cloud Console で対象プロジェクトを開き、**Google Calendar API** を有効にします。
2. **Google Auth Platform** でアプリ名、サポートメール、連絡先を設定します。個人の Google アカウントでは Audience を **External** にし、公開ステータスを **In production** にします。組織内の対象アカウントだけで使う Google Workspace プロジェクトでは **Internal** を選べます。Google がそのプロジェクトに審査を要求した場合は、コンソールの案内に従ってください。External の **Testing** では、このスコープのリフレッシュトークンが通常 7 日で失効します。
3. **Data Access** に `https://www.googleapis.com/auth/calendar.app.created` を登録します。個人カレンダー全体への権限は設定しません。
4. **Clients** で **Web application** を作成し、**Authorized redirect URIs** に次の URL をそのまま登録します。JavaScript origins の設定は不要です。

   `https://or-app-notifications.or-app-notifications.workers.dev/v1/google/callback`

5. 本番 **or-app-notifications** Worker を所有する Cloudflare アカウントで、以下の値を Worker Secrets に登録します。Dashboard の **Workers & Pages → or-app-notifications → Settings → Variables and Secrets** でも登録できます。CLI の場合はリポジトリの `cloudflare/notifications` から実行し、対話プロンプトに入力します。

   ```text
   node node_modules/wrangler/bin/wrangler.js secret put GOOGLE_CLIENT_ID
   node node_modules/wrangler/bin/wrangler.js secret put GOOGLE_CLIENT_SECRET
   node node_modules/wrangler/bin/wrangler.js secret put GOOGLE_CREDENTIAL_KEY
   ```

   `GOOGLE_CREDENTIAL_KEY` は暗号学的にランダムな 32 バイトを表す 64 桁の16進文字列です。安全なパスワードマネージャー等で生成・保管してください。登録済みの暗号化データがある場合、復旧手順を準備するまで鍵を変更しないでください。各値を Git、チャット、バックアップ、クライアントのビルド設定に入れないでください。

6. **DEVICE SETTINGS → NOTIFICATIONS → GOOGLE CALENDAR LINK** の初期設定待ち表示が解消することを確認します。既存の通知プロファイルが必要です。追加のサーバー契約はありません。Google の Standard Tier と既存の Workers Free の上限内で運用します。

公式資料: [OAuth Web サーバーフロー](https://developers.google.com/identity/protocols/oauth2/web-server)、[トークンの有効期限](https://developers.google.com/identity/protocols/oauth2)、[Calendar API スコープ](https://developers.google.com/workspace/calendar/api/auth)、[Calendar API クォータ](https://developers.google.com/workspace/calendar/api/guides/quotas)、[Cloudflare Durable Objects の料金](https://developers.cloudflare.com/durable-objects/platform/pricing/)。

## 利用者の設定（一度だけ）

1. iPhone の Google Calendar アプリに、OR-APP との接続に使う Google アカウントを登録します。iOS の Google Calendar 通知と HUAWEI Health の通知転送を有効にします。
2. OR-APP の **DEVICE SETTINGS → NOTIFICATIONS → GOOGLE CALENDAR LINK** で **CONNECT GOOGLE ACCOUNT** を選び、準備ができたら **OPEN GOOGLE AUTHORIZATION** をタップして、そのアカウントで許可します。完了画面を閉じるか App スイッチャーから元の OR-APP に戻り、`GOOGLE ACCOUNT CONNECTED` と `O.R.L.O. READY` を確認します。
3. **TEST NOTIFICATION** を押します。専用カレンダーに 2 分後の **OR-APP GOOGLE CALENDAR LINK TEST** が登録されます。**Google イベント確認済み** と表示された時刻を確認して iPhone をロックし、iPhone と WATCH FIT 4 の通知を別々に記録します。
4. iOS REMINDER LINK を使っている場合は、先にその設定で WEB PUSH に戻し、同期済みの iOS リマインダーの削除を完了します。その後 **GOOGLE CALENDAR LINK** をオンにします。既存の将来通知が自動登録され、以降は通常の保存・編集・削除が反映されます。

## 運用と復旧

- オフライン中の変更は OR-APP が再接続した際に送信します。Worker が受領した後の再試行と、送信済みの繰り返しルールに基づく 120 日先までの延長は OR-APP を閉じても動きます。
- 既存の通知プライバシー設定に従い、内容非表示の場合は汎用の通知文を使います。繰り返しの通知には日時・繰り返し条件・通知オフセット・内部識別子を同期します。
- `AUTH_REQUIRED` は同じ Google アカウントで再接続します。専用カレンダーの削除や作成結果が不明な場合は管理者に連絡してください。重複防止のため、作成結果が不明な状態では別のカレンダーを自動作成しません。
- **DISCONNECT GOOGLE ACCOUNT** は OR-APP 管理イベントの削除完了後に権限を取り消します。専用カレンダー自体は再接続用に保持します。Google で確認できなかった通知は WEB PUSH にフォールバックします。期限直前に既存イベントを削除できない場合は、両方から通知される可能性が表示されます。
