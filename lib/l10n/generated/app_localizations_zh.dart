// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get appName => 'ByDerr Beta';

  @override
  String get tagline => '聊天、地图和身边商家。';

  @override
  String get navChat => '聊天';

  @override
  String get navMap => '地图';

  @override
  String get navPost => '动态';

  @override
  String get navCallLog => '通话记录';

  @override
  String get profile => '个人资料';

  @override
  String get settings => '设置';

  @override
  String get language => '语言';

  @override
  String get languageSystem => '跟随系统';

  @override
  String get theme => '主题';

  @override
  String get themeSystem => '跟随系统';

  @override
  String get themeLight => '浅色';

  @override
  String get themeDark => '深色';

  @override
  String get signIn => '登录';

  @override
  String get signOut => '退出';

  @override
  String get email => '邮箱';

  @override
  String get password => '密码';

  @override
  String get register => '注册';

  @override
  String get createAccount => '创建账号';

  @override
  String get savedAccounts => '已保存账号';

  @override
  String get signInOther => '或使用其他账号登录';

  @override
  String get delete => '删除';

  @override
  String get cancel => '取消';

  @override
  String get save => '保存';

  @override
  String get close => '关闭';

  @override
  String get back => '返回';

  @override
  String get retry => '重试';

  @override
  String get search => '搜索';

  @override
  String get loading => '加载中…';

  @override
  String get error => '出错了';

  @override
  String get connected => '已连接';

  @override
  String get online => '在线';

  @override
  String get offline => '离线';

  @override
  String get send => '发送';

  @override
  String get chatEmpty => '还没有聊天';

  @override
  String get messageHint => '输入消息…';

  @override
  String get myLocation => '我的位置';

  @override
  String get directions => '路线';

  @override
  String get startNavigation => '开始';

  @override
  String get stopNavigation => '停止导航';

  @override
  String get arrived => '你已到达';

  @override
  String get distance => '距离';

  @override
  String get eta => '预计时间';

  @override
  String get routeActive => '路线已启用';

  @override
  String get calling => '正在呼叫…';

  @override
  String get ringing => '正在响铃…';

  @override
  String get incomingCall => '来电';

  @override
  String get outgoingCall => '去电';

  @override
  String get accept => '接听';

  @override
  String get decline => '拒绝';

  @override
  String get endCall => '挂断';

  @override
  String get mute => '静音';

  @override
  String get unmute => '取消静音';

  @override
  String get speaker => '扬声器';

  @override
  String get camera => '相机';

  @override
  String get participants => '参与者';

  @override
  String get notifications => '通知';

  @override
  String get checkUpdate => '检查更新';

  @override
  String get installUpdate => '安装更新';

  @override
  String get noAccountRegister => '还没有账号？注册';

  @override
  String get settingsTitle => '设置';

  @override
  String get profileTitle => '个人资料';

  @override
  String get sectionDisplay => '外观';

  @override
  String get sectionAccount => '账户';

  @override
  String get sectionPrivacy => '隐私和权限';

  @override
  String get sectionOther => '更多';

  @override
  String get appVersion => '应用版本';

  @override
  String get upToDate => '应用已是最新版本。';

  @override
  String get checkingUpdate => '正在检查更新…';

  @override
  String get readyToInstall => '准备安装';

  @override
  String get updateFailed => '检查更新失败。';

  @override
  String get installHint => '下载并安装最新 APK';

  @override
  String get install => '安装';

  @override
  String get updateBackground => '正在后台下载更新（仅 Wi-Fi）。';

  @override
  String get unknownApps => '允许 ByDerr Beta 安装未知应用，然后再次点击安装。';

  @override
  String get notificationFeed => '通知动态';

  @override
  String get notificationFeedBody => '消息、点赞、评论和订单更新。';

  @override
  String get shareLocation => '分享位置';

  @override
  String get shareLocationBody => '地图、在线状态和群组实时位置。';

  @override
  String get businessSettings => '商家设置';

  @override
  String get addBusiness => '添加商家账号';

  @override
  String get orders => '订单';

  @override
  String get logoutTitle => '退出此账号？';

  @override
  String get logoutBody => '账号会保存在此设备上，你可以在无需密码的情况下重新登录。';

  @override
  String get active => '活跃';

  @override
  String get inactive => '未启用';

  @override
  String get verifyEmailTitle => '验证邮箱';

  @override
  String verifyEmailBody(String email) {
    return '我们已向 $email 发送验证链接。打开链接以激活账户。';
  }

  @override
  String get verifyEmailSent => '验证邮件已发送。请检查收件箱和垃圾邮件文件夹。';

  @override
  String get verifyEmailCheck => '我已完成验证';

  @override
  String get verifyEmailResend => '重新发送邮件';

  @override
  String get verifyEmailLogout => '退出登录';

  @override
  String get verifyEmailHint => '链接有效期为 24 小时。验证后请返回此应用。';

  @override
  String get forgotPassword => '忘记密码？';

  @override
  String get forgotPasswordTitle => '重置密码';

  @override
  String get forgotPasswordBody => '请输入账户邮箱。我们会发送一个设置新密码的链接。';

  @override
  String get sendResetLink => '发送重置链接';

  @override
  String get resetLinkSent => '如果该邮箱已注册，重置链接正在发送。请检查收件箱和垃圾邮件文件夹。';

  @override
  String get backToSignIn => '返回登录';

  @override
  String get changePassword => '修改密码';

  @override
  String get currentPassword => '当前密码';

  @override
  String get newPassword => '新密码';

  @override
  String get confirmNewPassword => '重复新密码';

  @override
  String get passwordChanged => '密码修改成功。';

  @override
  String get passwordChangedFailed => '无法修改密码。请检查网络后重试。';

  @override
  String get passwordTooShort => '密码至少需要 8 个字符。';

  @override
  String get passwordsDoNotMatch => '两次输入的密码不一致。';

  @override
  String get notVerified => '未验证';

  @override
  String get noInternetTitle => '无法连接互联网';

  @override
  String get noInternetBody => '请检查您的 Wi-Fi 或移动数据，然后重试。';

  @override
  String get noInternetRetrying => '正在自动重新连接…';

  @override
  String get backgroundLocation => '后台共享位置';

  @override
  String get backgroundLocationBody =>
      '共享您的位置，并在后台每 5 分钟更新一次（每小时约耗电 1%）。关闭即停止共享。';

  @override
  String get backgroundLocationDenied => '后台更新需要“始终允许”定位权限。';

  @override
  String get groupLocationNeedsRealtime => '请先在设置中开启“在后台共享位置”，才能启用群组位置共享。';

  @override
  String get openSettings => '打开设置';

  @override
  String get groupMapActiveMembers => '活跃成员';

  @override
  String get groupMapNoActiveMembers => '还没有成员共享位置。';

  @override
  String get groupMapRealtimeOff => '实时 GPS 已关闭，群组位置共享已自动停止。';

  @override
  String get groupMapEnableRealtimeFirst => '请先开启实时 GPS';

  @override
  String get groupMapDirections => '前往成员的路线';

  @override
  String get location => '位置';

  @override
  String get currentLocation => '当前位置';

  @override
  String get sendCurrentLocationBody => '发送你的当前位置';

  @override
  String get liveLocation => '实时位置';

  @override
  String get shareLiveOneHour => '实时共享 · 1 小时';

  @override
  String get shareLiveEightHours => '实时共享 · 8 小时';

  @override
  String get liveNeedsRealtime => '请在设置中开启实时 GPS 以共享实时位置。';

  @override
  String liveMembersSharing(String count) {
    return '$count 位成员正在共享实时位置。';
  }

  @override
  String get liveYouSharing => '你正在共享实时位置。';

  @override
  String get liveOnlyGroups => '实时位置仅适用于群聊。';

  @override
  String get locationShared => '位置已共享。';

  @override
  String get tapToViewMap => '点击查看地图';

  @override
  String businessInactiveTitle(String name) {
    return '$name 已停用';
  }

  @override
  String get businessInactiveBody => '24 小时有效期已结束。请重新启用，让商家显示并可接收订单。';

  @override
  String get activateBusiness => '启用';

  @override
  String get businessNeedsRealtime => '此商家使用实时位置。请在设置中开启“在后台共享位置”。';

  @override
  String get businessActivated => '商家已启用。';

  @override
  String get manageCatalog => '管理商品/服务';

  @override
  String get deactivate => '关闭';

  @override
  String get businessDeactivated => '商家已关闭。';

  @override
  String get businessToggleOnTitle => '启用商家？';

  @override
  String businessToggleOnBody(String name) {
    return '$name 将出现在地图上并可接单 24 小时。';
  }

  @override
  String get businessToggleOffTitle => '关闭商家？';

  @override
  String businessToggleOffBody(String name) {
    return '$name 将从地图上隐藏并停止接单。';
  }

  @override
  String get fixedLocation => '固定位置';

  @override
  String get realtimeLocation => '实时 GPS';

  @override
  String get businessServices => '商品与服务';

  @override
  String get addService => '添加商品/服务';

  @override
  String get serviceName => '名称';

  @override
  String get servicePrice => '价格';

  @override
  String get discountPrice => '折扣价（可选）';

  @override
  String get discountTooHigh => '折扣价必须低于原价。';

  @override
  String get serviceKind => '类型';

  @override
  String get serviceDescription => '描述';

  @override
  String get serviceUnit => '单位';

  @override
  String get serviceProduct => '商品';

  @override
  String get serviceService => '服务';

  @override
  String get serviceRide => '出行';

  @override
  String get emptyServices => '还没有商品或服务。';

  @override
  String get editService => '编辑';

  @override
  String get serviceSaved => '商品/服务已保存。';

  @override
  String get serviceDeleted => '商品/服务已删除。';

  @override
  String get driverNoCatalog => '商品与服务仅适用于非司机商家。请使用设置管理资料和位置。';

  @override
  String get enableStock => '启用库存';

  @override
  String get stockQuantity => '库存数量';

  @override
  String get serviceImage => '图片（可选）';

  @override
  String get chooseImage => '选择图片';

  @override
  String get removeImage => '移除图片';

  @override
  String get itemActive => '商品启用';

  @override
  String get stockMinimum => '最低库存';

  @override
  String get stockLabel => '库存';

  @override
  String get minOrder => '最低订购量';

  @override
  String get serviceDuration => '服务时长（分钟）';

  @override
  String get stopSharing => '停止共享';

  @override
  String get locationUpdate => '位置更新';

  @override
  String get locationUpdateForeground => '仅在应用打开时';

  @override
  String get locationUpdateAlways => '始终（每 3 分钟）';

  @override
  String get pinSetupTitle => '创建安全 PIN';

  @override
  String get pinSetupBody => '创建 6 位 PIN。再次免密登录时会要求输入。';

  @override
  String get pinLabel => '6 位 PIN';

  @override
  String get pinConfirmLabel => '再次输入 PIN';

  @override
  String get pinMismatch => '两次 PIN 不一致。';

  @override
  String get pinInvalidLength => 'PIN 必须为 6 位。';

  @override
  String get pinSave => '保存 PIN';

  @override
  String get pinEnterTitle => '输入 PIN';

  @override
  String get pinEnterBody => '输入 6 位 PIN 以登录此账号。';

  @override
  String get pinWrong => 'PIN 错误。';

  @override
  String get pinContinue => '继续';

  @override
  String get pinDeviceNote => '此 PIN 属于本设备上的此账号。其他账号或设备使用不同的 PIN。';

  @override
  String get pinForgot => '忘记 PIN？使用密码登录';

  @override
  String get pinTooMany => '尝试次数过多。请使用密码登录。';

  @override
  String get changePin => '更改 PIN';

  @override
  String get pinChanged => 'PIN 已更新。';

  @override
  String get pinCurrent => '当前 PIN';

  @override
  String get apiErrorGeneric => '出现错误，请重试。';

  @override
  String get apiErrorNetwork => '无法连接服务器。请检查网络连接。';

  @override
  String get apiErrorTimeout => '服务器无响应。请重试。';

  @override
  String get apiErrorTls => '安全连接失败。请检查设备日期和时间。';

  @override
  String get apiErrorUnauthorized => '会话已结束。请重新登录。';

  @override
  String get apiErrorForbidden => '你没有执行此操作的权限。';

  @override
  String get apiErrorNotFound => '未找到数据。';

  @override
  String get apiErrorConflict => '数据已存在或冲突。';

  @override
  String get apiErrorBusy => '对方正忙（正在通话或直播中）。';

  @override
  String get apiErrorValidation => '提交的数据无效。';

  @override
  String get apiErrorRateLimited => '尝试次数过多。请稍等。';

  @override
  String get apiErrorServer => '服务器出现问题。请稍后重试。';

  @override
  String get apiErrorUpload => '上传失败。请重试。';

  @override
  String get broadcastTab => '订单邀请';

  @override
  String get noBroadcastOffers => '附近暂无订单。';

  @override
  String get holdOffer => '暂留订单';

  @override
  String get releaseOffer => '释放';

  @override
  String get acceptOffer => '接单';

  @override
  String get heldOffer => '已暂留';

  @override
  String get activeBroadcast => '进行中的订单';

  @override
  String get broadcastHistory => '历史';

  @override
  String get swipeToHold => '右滑暂留';

  @override
  String get statusAssigned => '已分配';

  @override
  String get statusToPickup => '前往取货';

  @override
  String get statusPicked => '已取货';

  @override
  String get statusDelivering => '配送中';

  @override
  String get broadcastSent => '正在寻找附近司机…';

  @override
  String get apiErrorPrepaid => '配送订单需先转账付款。';

  @override
  String get apiErrorPaymentRequired => '付款尚未确认。';

  @override
  String get cart => '购物车';

  @override
  String get searchItems => '搜索商品/服务…';

  @override
  String get catalogAll => '全部';

  @override
  String get catalogActive => '已上架';

  @override
  String get catalogOutOfStock => '缺货';

  @override
  String get catalogSort => '排序';

  @override
  String get catalogSortNewest => '最新';

  @override
  String get catalogSortCheapest => '价格最低';

  @override
  String get catalogSortName => '名称（A–Z）';

  @override
  String get catalogDuplicate => '复制';

  @override
  String get catalogExportCsv => '导出 CSV';

  @override
  String get catalogImportCsv => '导入 CSV';

  @override
  String get catalogExported => '目录 CSV 已可分享。';

  @override
  String catalogImportDone(int count) {
    return '已导入 $count 个项目。';
  }

  @override
  String get catalogImportError => '无法读取 CSV 文件。';

  @override
  String catalogItemCount(int count) {
    return '$count 个项目';
  }

  @override
  String catalogLowStock(int count) {
    return '仅剩 $count';
  }

  @override
  String get catalogEmptyHint => '添加第一个商品或服务，让顾客可以下单。';

  @override
  String get catalogNoMatch => '没有符合此筛选条件的项目。';

  @override
  String get catalogClearFilter => '清除筛选';

  @override
  String get catalogSectionInfo => '基本信息';

  @override
  String get catalogSectionPricing => '价格与库存';

  @override
  String get catalogSectionMedia => '照片';

  @override
  String get catalogPreview => '顾客预览';

  @override
  String get catalogPreviewName => '商品名称';

  @override
  String get catalogSaveAndAdd => '保存并再添加';

  @override
  String get catalogDiscardTitle => '放弃更改？';

  @override
  String get catalogDiscardBody => '此商品的更改将丢失。';

  @override
  String get catalogDiscardConfirm => '放弃';

  @override
  String get catalogNameRequired => '请输入名称。';

  @override
  String get catalogPriceRequired => '请输入有效的价格。';

  @override
  String get catalogDiscountShort => '折扣（可选）';

  @override
  String get catalogPriceInvalid => '价格无效。';

  @override
  String get catalogDiscountTooHighShort => '折扣 ≥ 价格。';

  @override
  String get catalogCategory => '分类';

  @override
  String get catalogCategoryHint => '例如：食品、饮料';

  @override
  String get catalogSku => '编码';

  @override
  String get catalogWeight => '重量（克）';

  @override
  String get catalogPreviewAction => '预览目录';

  @override
  String get availability => '可售时间';

  @override
  String get availabilityHint => '留空表示每天全天可用。';

  @override
  String get everyDay => '每天';

  @override
  String get allDay => '全天';

  @override
  String get openTime => '开始';

  @override
  String get closeTime => '结束';

  @override
  String get unavailableNow => '当前休息';

  @override
  String get openNow => '当前营业';

  @override
  String get optionsTitle => '规格选项';

  @override
  String get optionName => '选项名称';

  @override
  String get optionExtra => '加价';

  @override
  String get addOption => '添加选项';

  @override
  String get removeOption => '删除选项';

  @override
  String get optionLabel => '选项';

  @override
  String get optionExtraShort => '加价';

  @override
  String get timezone => '时区';

  @override
  String get timezoneHint => '用于商品可售时间。';

  @override
  String get optionGroup => '分组（例如尺寸）';

  @override
  String get undo => '撤销';

  @override
  String get catalogAllCategories => '全部分类';

  @override
  String catalogSummary(int items, int active, int closed) {
    return '$items 项 · $active 上架 · $closed 休息';
  }

  @override
  String soldCount(int count) {
    return '已售 $count';
  }

  @override
  String get postPreview => '预览';

  @override
  String get postAudiencePublic => '公开';

  @override
  String get postAudienceNearby => '附近（2 公里）';

  @override
  String get postAudienceContacts => '仅联系人';

  @override
  String get postAudiencePublicHint => '所有应用用户都能看到此动态。';

  @override
  String get postAudienceNearbyHint => '联系人和 2 公里内的账户。';

  @override
  String get postAudienceContactsHint => '仅限您保存的联系人。';

  @override
  String get postCover => '封面';

  @override
  String get postDiscardTitle => '放弃动态？';

  @override
  String get postDiscardBody => '草稿将丢失。';

  @override
  String get postNow => '刚刚';

  @override
  String get postAudience => '受众';
}
