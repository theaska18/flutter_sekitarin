// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Japanese (`ja`).
class AppLocalizationsJa extends AppLocalizations {
  AppLocalizationsJa([String locale = 'ja']) : super(locale);

  @override
  String get appName => 'ByDerr Beta';

  @override
  String get tagline => 'チャット、地図、周辺のビジネス。';

  @override
  String get navChat => 'チャット';

  @override
  String get navMap => '地図';

  @override
  String get navPost => '投稿';

  @override
  String get navCallLog => '通話履歴';

  @override
  String get profile => 'プロフィール';

  @override
  String get settings => '設定';

  @override
  String get language => '言語';

  @override
  String get languageSystem => 'システムに従う';

  @override
  String get theme => 'テーマ';

  @override
  String get themeSystem => 'システム';

  @override
  String get themeLight => 'ライト';

  @override
  String get themeDark => 'ダーク';

  @override
  String get signIn => 'ログイン';

  @override
  String get signOut => 'ログアウト';

  @override
  String get email => 'メール';

  @override
  String get password => 'パスワード';

  @override
  String get register => '新規登録';

  @override
  String get createAccount => 'アカウント作成';

  @override
  String get savedAccounts => '保存済みアカウント';

  @override
  String get signInOther => 'または別のアカウントでログイン';

  @override
  String get delete => '削除';

  @override
  String get cancel => 'キャンセル';

  @override
  String get save => '保存';

  @override
  String get close => '閉じる';

  @override
  String get back => '戻る';

  @override
  String get retry => '再試行';

  @override
  String get search => '検索';

  @override
  String get loading => '読み込み中…';

  @override
  String get error => 'エラーが発生しました';

  @override
  String get connected => '接続済み';

  @override
  String get online => 'オンライン';

  @override
  String get offline => 'オフライン';

  @override
  String get send => '送信';

  @override
  String get chatEmpty => 'チャットはまだありません';

  @override
  String get messageHint => 'メッセージを入力…';

  @override
  String get myLocation => '現在地';

  @override
  String get directions => 'ルート';

  @override
  String get startNavigation => '開始';

  @override
  String get stopNavigation => 'ナビを停止';

  @override
  String get arrived => '到着しました';

  @override
  String get distance => '距離';

  @override
  String get eta => '予想時間';

  @override
  String get routeActive => 'ルート有効';

  @override
  String get calling => '発信中…';

  @override
  String get ringing => '呼び出し中…';

  @override
  String get incomingCall => '着信';

  @override
  String get outgoingCall => '発信';

  @override
  String get accept => '応答';

  @override
  String get decline => '拒否';

  @override
  String get endCall => '通話終了';

  @override
  String get mute => 'ミュート';

  @override
  String get unmute => 'ミュート解除';

  @override
  String get speaker => 'スピーカー';

  @override
  String get camera => 'カメラ';

  @override
  String get participants => '参加者';

  @override
  String get notifications => '通知';

  @override
  String get checkUpdate => 'アップデートを確認';

  @override
  String get installUpdate => 'アップデートをインストール';

  @override
  String get noAccountRegister => 'アカウントをお持ちでない方は新規登録';

  @override
  String get settingsTitle => '設定';

  @override
  String get profileTitle => 'プロフィール';

  @override
  String get sectionDisplay => '外観';

  @override
  String get sectionAccount => 'アカウント';

  @override
  String get sectionPrivacy => 'プライバシーと権限';

  @override
  String get sectionOther => 'その他';

  @override
  String get appVersion => 'アプリのバージョン';

  @override
  String get upToDate => 'アプリは最新です。';

  @override
  String get checkingUpdate => 'アップデートを確認中…';

  @override
  String get readyToInstall => 'インストール準備完了';

  @override
  String get updateFailed => 'アップデートの確認に失敗しました。';

  @override
  String get installHint => '最新のAPKをダウンロードしてインストール';

  @override
  String get install => 'インストール';

  @override
  String get updateBackground => 'バックグラウンドで更新をダウンロード中（Wi-Fiのみ）。';

  @override
  String get unknownApps =>
      'ByDerr Beta に不明なアプリのインストールを許可してから、もう一度インストールを押してください。';

  @override
  String get notificationFeed => '通知フィード';

  @override
  String get notificationFeedBody => 'メッセージ、いいね、コメント、注文の更新。';

  @override
  String get shareLocation => '位置情報を共有';

  @override
  String get shareLocationBody => '地図、プレゼンス、グループのライブ位置情報。';

  @override
  String get businessSettings => 'ビジネス設定';

  @override
  String get addBusiness => 'ビジネスアカウントを追加';

  @override
  String get orders => '注文';

  @override
  String get logoutTitle => 'このアカウントからログアウトしますか？';

  @override
  String get logoutBody => 'アカウントはこの端末に保存されるため、パスワードなしで再度ログインできます。';

  @override
  String get active => '有効';

  @override
  String get inactive => '無効';

  @override
  String get verifyEmailTitle => 'メールを確認';

  @override
  String verifyEmailBody(String email) {
    return '$email に確認リンクを送信しました。リンクを開いてアカウントを有効にしてください。';
  }

  @override
  String get verifyEmailSent => '確認メールを送信しました。受信トレイと迷惑メールフォルダーを確認してください。';

  @override
  String get verifyEmailCheck => '確認しました';

  @override
  String get verifyEmailResend => 'メールを再送';

  @override
  String get verifyEmailLogout => 'ログアウト';

  @override
  String get verifyEmailHint => 'リンクの有効期限は24時間です。確認後、このアプリに戻ってください。';

  @override
  String get forgotPassword => 'パスワードをお忘れですか？';

  @override
  String get forgotPasswordTitle => 'パスワードを再設定';

  @override
  String get forgotPasswordBody =>
      'アカウントのメールアドレスを入力してください。新しいパスワードを設定するリンクをお送りします。';

  @override
  String get sendResetLink => '再設定リンクを送信';

  @override
  String get resetLinkSent =>
      'そのメールが登録されている場合、再設定リンクを送信しました。受信トレイと迷惑メールフォルダーを確認してください。';

  @override
  String get backToSignIn => 'ログインに戻る';

  @override
  String get changePassword => 'パスワードを変更';

  @override
  String get currentPassword => '現在のパスワード';

  @override
  String get newPassword => '新しいパスワード';

  @override
  String get confirmNewPassword => '新しいパスワードを再入力';

  @override
  String get passwordChanged => 'パスワードを変更しました。';

  @override
  String get passwordChangedFailed => 'パスワードを変更できませんでした。接続を確認して再試行してください。';

  @override
  String get passwordTooShort => 'パスワードは8文字以上必要です。';

  @override
  String get passwordsDoNotMatch => 'パスワードが一致しません。';

  @override
  String get notVerified => '未確認';

  @override
  String get noInternetTitle => 'インターネットに接続できません';

  @override
  String get noInternetBody => 'Wi-Fi またはモバイルデータを確認して、もう一度お試しください。';

  @override
  String get noInternetRetrying => '自動的に再接続しています…';

  @override
  String get backgroundLocation => 'バックグラウンドで位置情報を共有';

  @override
  String get backgroundLocationBody =>
      '位置情報を共有し、バックグラウンドでは5分ごとに更新します（1時間あたり約1%のバッテリー）。オフにすると共有を停止します。';

  @override
  String get backgroundLocationDenied => 'バックグラウンド更新には「常に許可」の位置情報権限が必要です。';

  @override
  String get groupLocationNeedsRealtime =>
      'グループの位置情報共有を有効にするには、先に設定で「バックグラウンドで位置情報を共有」をオンにしてください。';

  @override
  String get openSettings => '設定を開く';

  @override
  String get groupMapActiveMembers => 'アクティブなメンバー';

  @override
  String get groupMapNoActiveMembers => '位置情報を共有しているメンバーはまだいません。';

  @override
  String get groupMapRealtimeOff => 'リアルタイム GPS がオフのため、グループの位置情報共有を停止しました。';

  @override
  String get groupMapEnableRealtimeFirst => '先にリアルタイム GPS をオンにしてください';

  @override
  String get groupMapDirections => 'メンバーへのルート';

  @override
  String get location => '位置情報';

  @override
  String get currentLocation => '現在地';

  @override
  String get sendCurrentLocationBody => '現在地を送信';

  @override
  String get liveLocation => 'リアルタイム位置情報';

  @override
  String get shareLiveOneHour => 'リアルタイム共有 · 1時間';

  @override
  String get shareLiveEightHours => 'リアルタイム共有 · 8時間';

  @override
  String get liveNeedsRealtime => 'リアルタイム位置情報を共有するには設定でリアルタイム GPS をオンにしてください。';

  @override
  String liveMembersSharing(String count) {
    return '$count 人のメンバーがリアルタイム位置情報を共有しています。';
  }

  @override
  String get liveYouSharing => 'あなたはリアルタイム位置情報を共有しています。';

  @override
  String get liveOnlyGroups => 'リアルタイム位置情報はグループチャットでのみ利用できます。';

  @override
  String get locationShared => '位置情報を共有しました。';

  @override
  String get tapToViewMap => 'タップして地図を表示';

  @override
  String businessInactiveTitle(String name) {
    return '$name は停止中です';
  }

  @override
  String get businessInactiveBody =>
      '24時間の有効期間が終了しました。再び有効にすると、ビジネスが表示され注文を受けられます。';

  @override
  String get activateBusiness => '有効にする';

  @override
  String get businessNeedsRealtime =>
      'このビジネスはリアルタイム位置情報を使用します。設定でバックグラウンド位置情報共有をオンにしてください。';

  @override
  String get businessActivated => 'ビジネスを有効にしました。';

  @override
  String get manageCatalog => '商品/サービスを管理';

  @override
  String get deactivate => '停止';

  @override
  String get businessDeactivated => 'ビジネスを停止しました。';

  @override
  String get businessToggleOnTitle => 'ビジネスを有効にしますか？';

  @override
  String businessToggleOnBody(String name) {
    return '$name は地図に表示され、24 時間注文を受け付けます。';
  }

  @override
  String get businessToggleOffTitle => 'ビジネスを停止しますか？';

  @override
  String businessToggleOffBody(String name) {
    return '$name は地図から非表示になり、注文の受付を停止します。';
  }

  @override
  String get fixedLocation => '固定位置';

  @override
  String get realtimeLocation => 'リアルタイム GPS';

  @override
  String get businessServices => '商品とサービス';

  @override
  String get addService => '商品/サービスを追加';

  @override
  String get serviceName => '名前';

  @override
  String get servicePrice => '価格';

  @override
  String get discountPrice => '割引価格（任意）';

  @override
  String get discountTooHigh => '割引価格は元の価格より低くする必要があります。';

  @override
  String get serviceKind => '種類';

  @override
  String get serviceDescription => '説明';

  @override
  String get serviceUnit => '単位';

  @override
  String get serviceProduct => '商品';

  @override
  String get serviceService => 'サービス';

  @override
  String get serviceRide => '移動';

  @override
  String get emptyServices => '商品やサービスはまだありません。';

  @override
  String get editService => '編集';

  @override
  String get serviceSaved => '商品/サービスを保存しました。';

  @override
  String get serviceDeleted => '商品/サービスを削除しました。';

  @override
  String get driverNoCatalog =>
      '商品とサービスはドライバー以外のビジネス専用です。設定からプロフィールと位置情報を管理してください。';

  @override
  String get enableStock => '在庫を有効にする';

  @override
  String get stockQuantity => '在庫数';

  @override
  String get serviceImage => '画像（任意）';

  @override
  String get chooseImage => '画像を選択';

  @override
  String get removeImage => '画像を削除';

  @override
  String get itemActive => 'アイテム有効';

  @override
  String get stockMinimum => '最小在庫';

  @override
  String get stockLabel => '在庫';

  @override
  String get minOrder => '最小注文数';

  @override
  String get serviceDuration => 'サービス時間（分）';

  @override
  String get stopSharing => '共有を停止';

  @override
  String get locationUpdate => '位置情報の更新';

  @override
  String get locationUpdateForeground => 'アプリを開いている間のみ';

  @override
  String get locationUpdateAlways => '常に（3分ごと）';

  @override
  String get pinSetupTitle => 'セキュリティ PIN を作成';

  @override
  String get pinSetupBody => '6桁のPINを作成します。パスワードなしで再ログインする際に求められます。';

  @override
  String get pinLabel => '6桁のPIN';

  @override
  String get pinConfirmLabel => 'PIN を再入力';

  @override
  String get pinMismatch => 'PIN が一致しません。';

  @override
  String get pinInvalidLength => 'PIN は6桁である必要があります。';

  @override
  String get pinSave => 'PIN を保存';

  @override
  String get pinEnterTitle => 'PIN を入力';

  @override
  String get pinEnterBody => 'このアカウントにログインするには6桁のPINを入力してください。';

  @override
  String get pinWrong => 'PIN が違います。';

  @override
  String get pinContinue => '続行';

  @override
  String get pinDeviceNote => 'このPINはこの端末のこのアカウント用です。他のアカウントや端末では別のPINになります。';

  @override
  String get pinForgot => 'PINをお忘れですか？パスワードでログイン';

  @override
  String get pinTooMany => '試行回数が多すぎます。パスワードでログインしてください。';

  @override
  String get changePin => 'PINを変更';

  @override
  String get pinChanged => 'PINを更新しました。';

  @override
  String get pinCurrent => '現在のPIN';

  @override
  String get apiErrorGeneric => 'エラーが発生しました。もう一度お試しください。';

  @override
  String get apiErrorNetwork => 'サーバーに接続できません。インターネット接続を確認してください。';

  @override
  String get apiErrorTimeout => 'サーバーが応答しません。もう一度お試しください。';

  @override
  String get apiErrorTls => '安全な接続に失敗しました。端末の日付と時刻を確認してください。';

  @override
  String get apiErrorUnauthorized => 'セッションが終了しました。もう一度サインインしてください。';

  @override
  String get apiErrorForbidden => 'この操作を行う権限がありません。';

  @override
  String get apiErrorNotFound => 'データが見つかりません。';

  @override
  String get apiErrorConflict => 'データが既に存在するか競合しています。';

  @override
  String get apiErrorBusy => '相手は通話中またはライブ配信中です。';

  @override
  String get apiErrorValidation => '送信されたデータが無効です。';

  @override
  String get apiErrorRateLimited => '試行回数が多すぎます。少し待ってください。';

  @override
  String get apiErrorServer => 'サーバーに問題が発生しています。後でもう一度お試しください。';

  @override
  String get apiErrorUpload => 'アップロードに失敗しました。もう一度お試しください。';

  @override
  String get broadcastTab => 'オファー';

  @override
  String get noBroadcastOffers => '近くに案件はありません。';

  @override
  String get holdOffer => '案件を保留';

  @override
  String get releaseOffer => '解放';

  @override
  String get acceptOffer => '受ける';

  @override
  String get heldOffer => '保留中';

  @override
  String get activeBroadcast => '進行中の案件';

  @override
  String get broadcastHistory => '履歴';

  @override
  String get swipeToHold => '右にスワイプして保留';

  @override
  String get statusAssigned => '割り当て済み';

  @override
  String get statusToPickup => '受け取りへ向かう';

  @override
  String get statusPicked => '受け取り済み';

  @override
  String get statusDelivering => '配達中';

  @override
  String get broadcastSent => '近くのドライバーを探しています…';

  @override
  String get apiErrorPrepaid => '配達注文は先に振込で支払ってください。';

  @override
  String get apiErrorPaymentRequired => '支払いがまだ確認されていません。';

  @override
  String get cart => 'カート';

  @override
  String get searchItems => '商品/サービスを検索…';

  @override
  String get catalogAll => 'すべて';

  @override
  String get catalogActive => '有効';

  @override
  String get catalogOutOfStock => '在庫切れ';

  @override
  String get catalogSort => '並べ替え';

  @override
  String get catalogSortNewest => '新着順';

  @override
  String get catalogSortCheapest => '価格が安い順';

  @override
  String get catalogSortName => '名前（A–Z）';

  @override
  String get catalogDuplicate => '複製';

  @override
  String get catalogExportCsv => 'CSVをエクスポート';

  @override
  String get catalogImportCsv => 'CSVをインポート';

  @override
  String get catalogExported => 'カタログCSVを共有できます。';

  @override
  String catalogImportDone(int count) {
    return '$count件をインポートしました。';
  }

  @override
  String get catalogImportError => 'CSVファイルを読み込めませんでした。';

  @override
  String catalogItemCount(int count) {
    return '$count件';
  }

  @override
  String catalogLowStock(int count) {
    return '残り$count';
  }

  @override
  String get catalogEmptyHint => '最初の商品やサービスを追加すると、お客様が注文できます。';

  @override
  String get catalogNoMatch => 'このフィルターに一致する項目はありません。';

  @override
  String get catalogClearFilter => 'フィルターをクリア';

  @override
  String get catalogSectionInfo => '基本情報';

  @override
  String get catalogSectionPricing => '価格と在庫';

  @override
  String get catalogSectionMedia => '写真';

  @override
  String get catalogPreview => 'お客様のプレビュー';

  @override
  String get catalogPreviewName => '商品名';

  @override
  String get catalogSaveAndAdd => '保存して続けて追加';

  @override
  String get catalogDiscardTitle => '変更を破棄しますか？';

  @override
  String get catalogDiscardBody => 'この商品への変更は失われます。';

  @override
  String get catalogDiscardConfirm => '破棄';

  @override
  String get catalogNameRequired => '名前を入力してください。';

  @override
  String get catalogPriceRequired => '有効な価格を入力してください。';

  @override
  String get catalogDiscountShort => '割引（任意）';

  @override
  String get catalogPriceInvalid => '価格が無効です';

  @override
  String get catalogDiscountTooHighShort => '割引 ≥ 価格';

  @override
  String get catalogCategory => 'カテゴリ';

  @override
  String get catalogCategoryHint => '例：食品、飲み物';

  @override
  String get catalogSku => 'SKU / コード';

  @override
  String get catalogWeight => '重さ（g）';

  @override
  String get catalogPreviewAction => 'カタログをプレビュー';

  @override
  String get availability => '販売時間';

  @override
  String get availabilityHint => '空欄なら毎日終日販売します。';

  @override
  String get everyDay => '毎日';

  @override
  String get allDay => '終日';

  @override
  String get openTime => '開店';

  @override
  String get closeTime => '閉店';

  @override
  String get unavailableNow => '営業時間外';

  @override
  String get openNow => '営業中';

  @override
  String get optionsTitle => 'バリエーション';

  @override
  String get optionName => 'オプション名';

  @override
  String get optionExtra => '追加料金';

  @override
  String get addOption => 'オプションを追加';

  @override
  String get removeOption => 'オプションを削除';

  @override
  String get optionLabel => 'オプション';

  @override
  String get optionExtraShort => '追加';

  @override
  String get timezone => 'タイムゾーン';

  @override
  String get timezoneHint => '商品の販売時間に使用します。';

  @override
  String get optionGroup => 'グループ（例：サイズ）';

  @override
  String get undo => '元に戻す';

  @override
  String get catalogAllCategories => 'すべてのカテゴリ';

  @override
  String catalogSummary(int items, int active, int closed) {
    return '$items点 · 販売中$active · 休業$closed';
  }

  @override
  String soldCount(int count) {
    return '販売数 $count';
  }

  @override
  String get postPreview => 'プレビュー';

  @override
  String get postAudiencePublic => '公開';

  @override
  String get postAudienceNearby => '近く（2 km）';

  @override
  String get postAudienceContacts => '連絡先のみ';

  @override
  String get postAudiencePublicHint => 'アプリのすべてのユーザーがこの投稿を見られます。';

  @override
  String get postAudienceNearbyHint => '連絡先と2km以内のアカウント。';

  @override
  String get postAudienceContactsHint => '保存した連絡先のみ。';

  @override
  String get postCover => 'カバー';

  @override
  String get postDiscardTitle => '投稿を破棄しますか？';

  @override
  String get postDiscardBody => '下書きは失われます。';

  @override
  String get postNow => 'たった今';

  @override
  String get postAudience => '公開範囲';
}
