// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Korean (`ko`).
class AppLocalizationsKo extends AppLocalizations {
  AppLocalizationsKo([String locale = 'ko']) : super(locale);

  @override
  String get appName => 'ByDerr Beta';

  @override
  String get tagline => '채팅, 지도, 주변 비즈니스.';

  @override
  String get navChat => '채팅';

  @override
  String get navMap => '지도';

  @override
  String get navPost => '게시물';

  @override
  String get navCallLog => '통화 기록';

  @override
  String get profile => '프로필';

  @override
  String get settings => '설정';

  @override
  String get language => '언어';

  @override
  String get languageSystem => '시스템 기본값';

  @override
  String get theme => '테마';

  @override
  String get themeSystem => '시스템';

  @override
  String get themeLight => '라이트';

  @override
  String get themeDark => '다크';

  @override
  String get signIn => '로그인';

  @override
  String get signOut => '로그아웃';

  @override
  String get email => '이메일';

  @override
  String get password => '비밀번호';

  @override
  String get register => '가입';

  @override
  String get createAccount => '계정 만들기';

  @override
  String get savedAccounts => '저장된 계정';

  @override
  String get signInOther => '또는 다른 계정으로 로그인';

  @override
  String get delete => '삭제';

  @override
  String get cancel => '취소';

  @override
  String get save => '저장';

  @override
  String get close => '닫기';

  @override
  String get back => '뒤로';

  @override
  String get retry => '다시 시도';

  @override
  String get search => '검색';

  @override
  String get loading => '불러오는 중…';

  @override
  String get error => '문제가 발생했습니다';

  @override
  String get connected => '연결됨';

  @override
  String get online => '온라인';

  @override
  String get offline => '오프라인';

  @override
  String get send => '보내기';

  @override
  String get chatEmpty => '아직 채팅이 없습니다';

  @override
  String get messageHint => '메시지 입력…';

  @override
  String get myLocation => '내 위치';

  @override
  String get directions => '길찾기';

  @override
  String get startNavigation => '시작';

  @override
  String get stopNavigation => '길안내 중지';

  @override
  String get arrived => '도착했습니다';

  @override
  String get distance => '거리';

  @override
  String get eta => '예상 시간';

  @override
  String get routeActive => '경로 활성';

  @override
  String get calling => '거는 중…';

  @override
  String get ringing => '벨 울리는 중…';

  @override
  String get incomingCall => '수신 전화';

  @override
  String get outgoingCall => '발신 전화';

  @override
  String get accept => '받기';

  @override
  String get decline => '거절';

  @override
  String get endCall => '통화 종료';

  @override
  String get mute => '음소거';

  @override
  String get unmute => '음소거 해제';

  @override
  String get speaker => '스피커';

  @override
  String get camera => '카메라';

  @override
  String get participants => '참가자';

  @override
  String get notifications => '알림';

  @override
  String get checkUpdate => '업데이트 확인';

  @override
  String get installUpdate => '업데이트 설치';

  @override
  String get noAccountRegister => '계정이 없으신가요? 가입하기';

  @override
  String get settingsTitle => '설정';

  @override
  String get profileTitle => '프로필';

  @override
  String get sectionDisplay => '화면';

  @override
  String get sectionAccount => '계정';

  @override
  String get sectionPrivacy => '개인정보 및 권한';

  @override
  String get sectionOther => '더보기';

  @override
  String get appVersion => '앱 버전';

  @override
  String get upToDate => '앱이 최신 상태입니다.';

  @override
  String get checkingUpdate => '업데이트 확인 중…';

  @override
  String get readyToInstall => '설치 준비 완료';

  @override
  String get updateFailed => '업데이트 확인 실패.';

  @override
  String get installHint => '최신 APK 다운로드 및 설치';

  @override
  String get install => '설치';

  @override
  String get updateBackground => '백그라운드에서 업데이트 다운로드 중(Wi-Fi 전용).';

  @override
  String get unknownApps => 'ByDerr Beta의 알 수 없는 앱 설치를 허용한 후 설치를 다시 누르세요.';

  @override
  String get notificationFeed => '알림 피드';

  @override
  String get notificationFeedBody => '메시지, 좋아요, 댓글 및 주문 업데이트.';

  @override
  String get shareLocation => '위치 공유';

  @override
  String get shareLocationBody => '지도, 프레즌스 및 그룹 실시간 위치.';

  @override
  String get businessSettings => '비즈니스 설정';

  @override
  String get addBusiness => '비즈니스 계정 추가';

  @override
  String get orders => '주문';

  @override
  String get logoutTitle => '이 계정에서 로그아웃할까요?';

  @override
  String get logoutBody => '계정이 이 기기에 저장되어 비밀번호 없이 다시 로그인할 수 있습니다.';

  @override
  String get active => '활성';

  @override
  String get inactive => '비활성';

  @override
  String get verifyEmailTitle => '이메일 인증';

  @override
  String verifyEmailBody(String email) {
    return '$email로 인증 링크를 보냈습니다. 링크를 열어 계정을 활성화하세요.';
  }

  @override
  String get verifyEmailSent => '인증 이메일을 보냈습니다. 받은편지함과 스팸 폴더를 확인하세요.';

  @override
  String get verifyEmailCheck => '인증했습니다';

  @override
  String get verifyEmailResend => '이메일 다시 보내기';

  @override
  String get verifyEmailLogout => '로그아웃';

  @override
  String get verifyEmailHint => '링크는 24시간 동안 유효합니다. 인증 후 이 앱으로 돌아오세요.';

  @override
  String get forgotPassword => '비밀번호를 잊으셨나요?';

  @override
  String get forgotPasswordTitle => '비밀번호 재설정';

  @override
  String get forgotPasswordBody => '계정 이메일을 입력하세요. 새 비밀번호를 설정할 링크를 보내드립니다.';

  @override
  String get sendResetLink => '재설정 링크 보내기';

  @override
  String get resetLinkSent =>
      '해당 이메일이 등록되어 있으면 재설정 링크가 전송됩니다. 받은편지함과 스팸 폴더를 확인하세요.';

  @override
  String get backToSignIn => '로그인으로 돌아가기';

  @override
  String get changePassword => '비밀번호 변경';

  @override
  String get currentPassword => '현재 비밀번호';

  @override
  String get newPassword => '새 비밀번호';

  @override
  String get confirmNewPassword => '새 비밀번호 다시 입력';

  @override
  String get passwordChanged => '비밀번호가 변경되었습니다.';

  @override
  String get passwordChangedFailed => '비밀번호를 변경할 수 없습니다. 연결을 확인하고 다시 시도하세요.';

  @override
  String get passwordTooShort => '비밀번호는 8자 이상이어야 합니다.';

  @override
  String get passwordsDoNotMatch => '비밀번호가 일치하지 않습니다.';

  @override
  String get notVerified => '미인증';

  @override
  String get noInternetTitle => '인터넷에 연결할 수 없습니다';

  @override
  String get noInternetBody => 'Wi-Fi 또는 모바일 데이터를 확인한 후 다시 시도하세요.';

  @override
  String get noInternetRetrying => '자동으로 다시 연결하는 중…';

  @override
  String get backgroundLocation => '백그라운드에서 위치 공유';

  @override
  String get backgroundLocationBody =>
      '위치를 공유하고 백그라운드에서 5분마다 업데이트합니다(시간당 약 1% 배터리). 끄면 공유가 중지됩니다.';

  @override
  String get backgroundLocationDenied => '백그라운드 업데이트에는 \'항상 허용\' 위치 권한이 필요합니다.';

  @override
  String get groupLocationNeedsRealtime =>
      '그룹 위치 공유를 사용하려면 먼저 설정에서 백그라운드 위치 공유를 켜세요.';

  @override
  String get openSettings => '설정 열기';

  @override
  String get groupMapActiveMembers => '활성 멤버';

  @override
  String get groupMapNoActiveMembers => '아직 위치를 공유하는 멤버가 없습니다.';

  @override
  String get groupMapRealtimeOff => '실시간 GPS가 꺼져 있어 그룹 위치 공유가 자동으로 중지되었습니다.';

  @override
  String get groupMapEnableRealtimeFirst => '먼저 실시간 GPS를 켜세요';

  @override
  String get groupMapDirections => '멤버까지 길찾기';

  @override
  String get location => '위치';

  @override
  String get currentLocation => '현재 위치';

  @override
  String get sendCurrentLocationBody => '현재 위치 보내기';

  @override
  String get liveLocation => '실시간 위치';

  @override
  String get shareLiveOneHour => '실시간 공유 · 1시간';

  @override
  String get shareLiveEightHours => '실시간 공유 · 8시간';

  @override
  String get liveNeedsRealtime => '실시간 위치를 공유하려면 설정에서 실시간 GPS를 켜세요.';

  @override
  String liveMembersSharing(String count) {
    return '$count명의 멤버가 실시간 위치를 공유 중입니다.';
  }

  @override
  String get liveYouSharing => '실시간 위치를 공유 중입니다.';

  @override
  String get liveOnlyGroups => '실시간 위치는 그룹 채팅에서만 사용할 수 있습니다.';

  @override
  String get locationShared => '위치를 공유했습니다.';

  @override
  String get tapToViewMap => '탭하여 지도 보기';

  @override
  String businessInactiveTitle(String name) {
    return '$name이(가) 비활성 상태입니다';
  }

  @override
  String get businessInactiveBody =>
      '24시간 활성 기간이 끝났습니다. 다시 활성화하면 비즈니스가 표시되고 주문을 받을 수 있습니다.';

  @override
  String get activateBusiness => '활성화';

  @override
  String get businessNeedsRealtime =>
      '이 비즈니스는 실시간 위치를 사용합니다. 설정에서 백그라운드 위치 공유를 켜세요.';

  @override
  String get businessActivated => '비즈니스가 활성화되었습니다.';

  @override
  String get manageCatalog => '상품/서비스 관리';

  @override
  String get deactivate => '중지';

  @override
  String get businessDeactivated => '비즈니스가 중지되었습니다.';

  @override
  String get businessToggleOnTitle => '비즈니스를 활성화할까요?';

  @override
  String businessToggleOnBody(String name) {
    return '$name이(가) 지도에 표시되고 24시간 동안 주문을 받을 수 있습니다.';
  }

  @override
  String get businessToggleOffTitle => '비즈니스를 중지할까요?';

  @override
  String businessToggleOffBody(String name) {
    return '$name이(가) 지도에서 숨겨지고 주문을 받지 않습니다.';
  }

  @override
  String get fixedLocation => '고정 위치';

  @override
  String get realtimeLocation => '실시간 GPS';

  @override
  String get businessServices => '상품 및 서비스';

  @override
  String get addService => '상품/서비스 추가';

  @override
  String get serviceName => '이름';

  @override
  String get servicePrice => '가격';

  @override
  String get discountPrice => '할인 가격(선택)';

  @override
  String get discountTooHigh => '할인 가격은 원래 가격보다 낮아야 합니다.';

  @override
  String get serviceKind => '종류';

  @override
  String get serviceDescription => '설명';

  @override
  String get serviceUnit => '단위';

  @override
  String get serviceProduct => '상품';

  @override
  String get serviceService => '서비스';

  @override
  String get serviceRide => '이동';

  @override
  String get emptyServices => '아직 상품이나 서비스가 없습니다.';

  @override
  String get editService => '수정';

  @override
  String get serviceSaved => '상품/서비스가 저장되었습니다.';

  @override
  String get serviceDeleted => '상품/서비스가 삭제되었습니다.';

  @override
  String get driverNoCatalog =>
      '상품 및 서비스는 드라이버가 아닌 비즈니스 전용입니다. 설정에서 프로필과 위치를 관리하세요.';

  @override
  String get enableStock => '재고 사용';

  @override
  String get stockQuantity => '재고 수량';

  @override
  String get serviceImage => '이미지(선택)';

  @override
  String get chooseImage => '이미지 선택';

  @override
  String get removeImage => '이미지 제거';

  @override
  String get itemActive => '항목 활성';

  @override
  String get stockMinimum => '최소 재고';

  @override
  String get stockLabel => '재고';

  @override
  String get minOrder => '최소 주문 수량';

  @override
  String get serviceDuration => '서비스 시간(분)';

  @override
  String get stopSharing => '공유 중지';

  @override
  String get locationUpdate => '위치 업데이트';

  @override
  String get locationUpdateForeground => '앱을 열어 둔 동안만';

  @override
  String get locationUpdateAlways => '항상 (3분마다)';

  @override
  String get pinSetupTitle => '보안 PIN 만들기';

  @override
  String get pinSetupBody => '6자리 PIN을 만드세요. 비밀번호 없이 다시 로그인할 때 요구됩니다.';

  @override
  String get pinLabel => '6자리 PIN';

  @override
  String get pinConfirmLabel => 'PIN 다시 입력';

  @override
  String get pinMismatch => 'PIN이 일치하지 않습니다.';

  @override
  String get pinInvalidLength => 'PIN은 6자리여야 합니다.';

  @override
  String get pinSave => 'PIN 저장';

  @override
  String get pinEnterTitle => 'PIN 입력';

  @override
  String get pinEnterBody => '이 계정에 로그인하려면 6자리 PIN을 입력하세요.';

  @override
  String get pinWrong => 'PIN이 올바르지 않습니다.';

  @override
  String get pinContinue => '계속';

  @override
  String get pinDeviceNote =>
      '이 PIN은 이 기기의 이 계정용입니다. 다른 계정이나 기기는 다른 PIN을 사용합니다.';

  @override
  String get pinForgot => 'PIN을 잊으셨나요? 비밀번호로 로그인';

  @override
  String get pinTooMany => '시도 횟수가 너무 많습니다. 비밀번호로 로그인하세요.';

  @override
  String get changePin => 'PIN 변경';

  @override
  String get pinChanged => 'PIN이 업데이트되었습니다.';

  @override
  String get pinCurrent => '현재 PIN';

  @override
  String get apiErrorGeneric => '문제가 발생했습니다. 다시 시도하세요.';

  @override
  String get apiErrorNetwork => '서버에 연결할 수 없습니다. 인터넷 연결을 확인하세요.';

  @override
  String get apiErrorTimeout => '서버가 응답하지 않습니다. 다시 시도하세요.';

  @override
  String get apiErrorTls => '보안 연결에 실패했습니다. 기기 날짜와 시간을 확인하세요.';

  @override
  String get apiErrorUnauthorized => '세션이 종료되었습니다. 다시 로그인하세요.';

  @override
  String get apiErrorForbidden => '이 작업을 수행할 권한이 없습니다.';

  @override
  String get apiErrorNotFound => '데이터를 찾을 수 없습니다.';

  @override
  String get apiErrorConflict => '데이터가 이미 있거나 충돌합니다.';

  @override
  String get apiErrorBusy => '상대방이 통화 중이거나 라이브 방송 중입니다.';

  @override
  String get apiErrorValidation => '보낸 데이터가 올바르지 않습니다.';

  @override
  String get apiErrorRateLimited => '시도가 너무 많습니다. 잠시 기다리세요.';

  @override
  String get apiErrorServer => '서버에 문제가 있습니다. 나중에 다시 시도하세요.';

  @override
  String get apiErrorUpload => '업로드에 실패했습니다. 다시 시도하세요.';

  @override
  String get broadcastTab => '제안';

  @override
  String get noBroadcastOffers => '주변에 제안이 없습니다.';

  @override
  String get holdOffer => '제안 보류';

  @override
  String get releaseOffer => '놓기';

  @override
  String get acceptOffer => '수락';

  @override
  String get heldOffer => '보류 중';

  @override
  String get activeBroadcast => '진행 중인 작업';

  @override
  String get broadcastHistory => '기록';

  @override
  String get swipeToHold => '오른쪽으로 밀어 보류';

  @override
  String get statusAssigned => '배정됨';

  @override
  String get statusToPickup => '픽업지로 이동';

  @override
  String get statusPicked => '픽업 완료';

  @override
  String get statusDelivering => '배달 중';

  @override
  String get broadcastSent => '주변 기사를 찾는 중…';

  @override
  String get apiErrorPrepaid => '배달 주문은 먼저 이체로 결제해야 합니다.';

  @override
  String get apiErrorPaymentRequired => '결제가 아직 확인되지 않았습니다.';

  @override
  String get cart => '장바구니';

  @override
  String get searchItems => '상품/서비스 검색…';

  @override
  String get catalogAll => '전체';

  @override
  String get catalogActive => '판매 중';

  @override
  String get catalogOutOfStock => '품절';

  @override
  String get catalogSort => '정렬';

  @override
  String get catalogSortNewest => '최신순';

  @override
  String get catalogSortCheapest => '낮은 가격순';

  @override
  String get catalogSortName => '이름(A–Z)';

  @override
  String get catalogDuplicate => '복제';

  @override
  String get catalogExportCsv => 'CSV 내보내기';

  @override
  String get catalogImportCsv => 'CSV 가져오기';

  @override
  String get catalogExported => '카탈로그 CSV를 공유할 수 있습니다.';

  @override
  String catalogImportDone(int count) {
    return '$count개 항목을 가져왔습니다.';
  }

  @override
  String get catalogImportError => 'CSV 파일을 읽을 수 없습니다.';

  @override
  String catalogItemCount(int count) {
    return '$count개 항목';
  }

  @override
  String catalogLowStock(int count) {
    return '$count개 남음';
  }

  @override
  String get catalogEmptyHint => '첫 상품이나 서비스를 추가하면 고객이 주문할 수 있습니다.';

  @override
  String get catalogNoMatch => '이 필터에 맞는 항목이 없습니다.';

  @override
  String get catalogClearFilter => '필터 지우기';

  @override
  String get catalogSectionInfo => '기본 정보';

  @override
  String get catalogSectionPricing => '가격 및 재고';

  @override
  String get catalogSectionMedia => '사진';

  @override
  String get catalogPreview => '고객 미리보기';

  @override
  String get catalogPreviewName => '상품명';

  @override
  String get catalogSaveAndAdd => '저장 후 계속 추가';

  @override
  String get catalogDiscardTitle => '변경 사항을 버릴까요?';

  @override
  String get catalogDiscardBody => '이 항목의 변경 사항이 사라집니다.';

  @override
  String get catalogDiscardConfirm => '버리기';

  @override
  String get catalogNameRequired => '이름을 입력하세요.';

  @override
  String get catalogPriceRequired => '올바른 가격을 입력하세요.';

  @override
  String get catalogDiscountShort => '할인 (선택)';

  @override
  String get catalogPriceInvalid => '가격이 올바르지 않습니다';

  @override
  String get catalogDiscountTooHighShort => '할인 ≥ 가격';

  @override
  String get catalogCategory => '카테고리';

  @override
  String get catalogCategoryHint => '예: 음식, 음료';

  @override
  String get catalogSku => 'SKU / 코드';

  @override
  String get catalogWeight => '무게 (g)';

  @override
  String get catalogPreviewAction => '카탈로그 미리보기';

  @override
  String get availability => '판매 시간';

  @override
  String get availabilityHint => '비워 두면 매일 종일 판매합니다.';

  @override
  String get everyDay => '매일';

  @override
  String get allDay => '종일';

  @override
  String get openTime => '영업 시작';

  @override
  String get closeTime => '영업 종료';

  @override
  String get unavailableNow => '지금 영업 종료';

  @override
  String get openNow => '지금 영업 중';

  @override
  String get optionsTitle => '옵션';

  @override
  String get optionName => '옵션 이름';

  @override
  String get optionExtra => '추가 금액';

  @override
  String get addOption => '옵션 추가';

  @override
  String get removeOption => '옵션 삭제';

  @override
  String get optionLabel => '옵션';

  @override
  String get optionExtraShort => '추가';

  @override
  String get timezone => '시간대';

  @override
  String get timezoneHint => '상품 판매 시간에 사용됩니다.';

  @override
  String get optionGroup => '그룹 (예: 크기)';

  @override
  String get undo => '실행 취소';

  @override
  String get catalogAllCategories => '모든 카테고리';

  @override
  String catalogSummary(int items, int active, int closed) {
    return '$items개 · 판매 중 $active · 휴무 $closed';
  }

  @override
  String soldCount(int count) {
    return '판매 $count';
  }

  @override
  String get postPreview => '미리보기';

  @override
  String get postAudiencePublic => '전체 공개';

  @override
  String get postAudienceNearby => '주변 (2km)';

  @override
  String get postAudienceContacts => '연락처만';

  @override
  String get postAudiencePublicHint => '앱을 사용하는 모든 사람이 이 게시물을 볼 수 있습니다.';

  @override
  String get postAudienceNearbyHint => '연락처와 2km 내 계정.';

  @override
  String get postAudienceContactsHint => '저장한 연락처만.';

  @override
  String get postCover => '커버';

  @override
  String get postDiscardTitle => '게시물을 버릴까요?';

  @override
  String get postDiscardBody => '초안이 사라집니다.';

  @override
  String get postNow => '방금';

  @override
  String get postAudience => '공개 범위';
}
