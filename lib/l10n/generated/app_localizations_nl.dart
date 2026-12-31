// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Dutch Flemish (`nl`).
class AppLocalizationsNl extends AppLocalizations {
  AppLocalizationsNl([String locale = 'nl']) : super(locale);

  @override
  String get appName => 'ByDerr Beta';

  @override
  String get tagline => 'Chat, kaart en bedrijven bij jou in de buurt.';

  @override
  String get navChat => 'Chat';

  @override
  String get navMap => 'Kaart';

  @override
  String get navPost => 'Berichten';

  @override
  String get navCallLog => 'Gesprekken';

  @override
  String get profile => 'Profiel';

  @override
  String get settings => 'Instellingen';

  @override
  String get language => 'Taal';

  @override
  String get languageSystem => 'Systeemtaal';

  @override
  String get theme => 'Thema';

  @override
  String get themeSystem => 'Systeem';

  @override
  String get themeLight => 'Licht';

  @override
  String get themeDark => 'Donker';

  @override
  String get signIn => 'Inloggen';

  @override
  String get signOut => 'Uitloggen';

  @override
  String get email => 'E-mail';

  @override
  String get password => 'Wachtwoord';

  @override
  String get register => 'Registreren';

  @override
  String get createAccount => 'Account aanmaken';

  @override
  String get savedAccounts => 'Opgeslagen accounts';

  @override
  String get signInOther => 'Of log in met een ander account';

  @override
  String get delete => 'Verwijderen';

  @override
  String get cancel => 'Annuleren';

  @override
  String get save => 'Opslaan';

  @override
  String get close => 'Sluiten';

  @override
  String get back => 'Terug';

  @override
  String get retry => 'Opnieuw proberen';

  @override
  String get search => 'Zoeken';

  @override
  String get loading => 'Laden…';

  @override
  String get error => 'Er ging iets mis';

  @override
  String get connected => 'Verbonden';

  @override
  String get online => 'Online';

  @override
  String get offline => 'Offline';

  @override
  String get send => 'Verzenden';

  @override
  String get chatEmpty => 'Nog geen chats';

  @override
  String get messageHint => 'Typ een bericht…';

  @override
  String get myLocation => 'Mijn locatie';

  @override
  String get directions => 'Route';

  @override
  String get startNavigation => 'Starten';

  @override
  String get stopNavigation => 'Navigatie stoppen';

  @override
  String get arrived => 'Je bent aangekomen';

  @override
  String get distance => 'Afstand';

  @override
  String get eta => 'Geschatte tijd';

  @override
  String get routeActive => 'Route actief';

  @override
  String get calling => 'Bellen…';

  @override
  String get ringing => 'Gaat over…';

  @override
  String get incomingCall => 'Inkomend gesprek';

  @override
  String get outgoingCall => 'Uitgaand gesprek';

  @override
  String get accept => 'Accepteren';

  @override
  String get decline => 'Weigeren';

  @override
  String get endCall => 'Gesprek beëindigen';

  @override
  String get mute => 'Dempen';

  @override
  String get unmute => 'Dempen op';

  @override
  String get speaker => 'Luidspreker';

  @override
  String get camera => 'Camera';

  @override
  String get participants => 'Deelnemers';

  @override
  String get notifications => 'Meldingen';

  @override
  String get checkUpdate => 'Controleren op updates';

  @override
  String get installUpdate => 'Update installeren';

  @override
  String get noAccountRegister => 'Nog geen account? Registreren';

  @override
  String get settingsTitle => 'Instellingen';

  @override
  String get profileTitle => 'Profiel';

  @override
  String get sectionDisplay => 'Weergave';

  @override
  String get sectionAccount => 'Account';

  @override
  String get sectionPrivacy => 'Privacy en rechten';

  @override
  String get sectionOther => 'Meer';

  @override
  String get appVersion => 'App-versie';

  @override
  String get upToDate => 'De app is up-to-date.';

  @override
  String get checkingUpdate => 'Controleren op updates…';

  @override
  String get readyToInstall => 'Klaar om te installeren';

  @override
  String get updateFailed => 'Kan niet controleren op updates.';

  @override
  String get installHint => 'Download en installeer de nieuwste APK';

  @override
  String get install => 'Installeren';

  @override
  String get updateBackground =>
      'Update wordt op de achtergrond gedownload (alleen wifi).';

  @override
  String get unknownApps =>
      'Sta “Onbekende apps installeren” toe voor ByDerr Beta en tik opnieuw op Installeren.';

  @override
  String get notificationFeed => 'Meldingenfeed';

  @override
  String get notificationFeedBody =>
      'Berichten, likes, reacties en bestelupdates.';

  @override
  String get shareLocation => 'Locatie delen';

  @override
  String get shareLocationBody =>
      'Kaart, aanwezigheid en live locatie van de groep.';

  @override
  String get businessSettings => 'Bedrijfsinstellingen';

  @override
  String get addBusiness => 'Bedrijfsaccount toevoegen';

  @override
  String get orders => 'Bestellingen';

  @override
  String get logoutTitle => 'Afmelden bij dit account?';

  @override
  String get logoutBody =>
      'Het account blijft op dit apparaat opgeslagen, dus je kunt opnieuw inloggen zonder wachtwoord.';

  @override
  String get active => 'Actief';

  @override
  String get inactive => 'Inactief';

  @override
  String get verifyEmailTitle => 'E-mail verifiëren';

  @override
  String verifyEmailBody(String email) {
    return 'We hebben een verificatielink naar $email gestuurd. Open hem om je account te activeren.';
  }

  @override
  String get verifyEmailSent =>
      'Verificatie-e-mail verzonden. Controleer je inbox en spamfolder.';

  @override
  String get verifyEmailCheck => 'Ik heb geverifieerd';

  @override
  String get verifyEmailResend => 'E-mail opnieuw sturen';

  @override
  String get verifyEmailLogout => 'Uitloggen';

  @override
  String get verifyEmailHint =>
      'De link is 24 uur geldig. Keer na verificatie terug naar deze app.';

  @override
  String get forgotPassword => 'Wachtwoord vergeten?';

  @override
  String get forgotPasswordTitle => 'Wachtwoord opnieuw instellen';

  @override
  String get forgotPasswordBody =>
      'Voer het e-mailadres van je account in. We sturen een link om een nieuw wachtwoord in te stellen.';

  @override
  String get sendResetLink => 'Link sturen';

  @override
  String get resetLinkSent =>
      'Als dat e-mailadres geregistreerd is, is de link onderweg. Controleer je inbox en spamfolder.';

  @override
  String get backToSignIn => 'Terug naar inloggen';

  @override
  String get changePassword => 'Wachtwoord wijzigen';

  @override
  String get currentPassword => 'Huidig wachtwoord';

  @override
  String get newPassword => 'Nieuw wachtwoord';

  @override
  String get confirmNewPassword => 'Herhaal nieuw wachtwoord';

  @override
  String get passwordChanged => 'Wachtwoord succesvol gewijzigd.';

  @override
  String get passwordChangedFailed =>
      'Wachtwoord kon niet worden gewijzigd. Controleer je verbinding en probeer opnieuw.';

  @override
  String get passwordTooShort =>
      'Het wachtwoord moet minstens 8 tekens bevatten.';

  @override
  String get passwordsDoNotMatch => 'De wachtwoorden komen niet overeen.';

  @override
  String get notVerified => 'Niet geverifieerd';

  @override
  String get noInternetTitle => 'Geen internetverbinding';

  @override
  String get noInternetBody =>
      'Controleer je Wi-Fi of mobiele data en probeer het opnieuw.';

  @override
  String get noInternetRetrying => 'Automatisch opnieuw verbinden…';

  @override
  String get backgroundLocation => 'Locatie delen op de achtergrond';

  @override
  String get backgroundLocationBody =>
      'Deel je locatie en werk deze elke 5 minuten bij op de achtergrond (±1% batterij per uur). Zet uit om te stoppen met delen.';

  @override
  String get backgroundLocationDenied =>
      'De locatietoestemming \'Altijd\' is nodig voor updates op de achtergrond.';

  @override
  String get groupLocationNeedsRealtime =>
      'Schakel eerst Locatie delen op de achtergrond in bij Instellingen om locatie delen in de groep in te schakelen.';

  @override
  String get openSettings => 'Instellingen openen';

  @override
  String get groupMapActiveMembers => 'Actieve leden';

  @override
  String get groupMapNoActiveMembers => 'Nog geen lid deelt een locatie.';

  @override
  String get groupMapRealtimeOff =>
      'Realtime-GPS staat uit. Locatie delen in de groep is automatisch gestopt.';

  @override
  String get groupMapEnableRealtimeFirst => 'Schakel eerst realtime-GPS in';

  @override
  String get groupMapDirections => 'Route naar lid';

  @override
  String get location => 'Locatie';

  @override
  String get currentLocation => 'Huidige locatie';

  @override
  String get sendCurrentLocationBody => 'Stuur je huidige locatie';

  @override
  String get liveLocation => 'Live locatie';

  @override
  String get shareLiveOneHour => 'Live delen · 1 uur';

  @override
  String get shareLiveEightHours => 'Live delen · 8 uur';

  @override
  String get liveNeedsRealtime =>
      'Schakel realtime-GPS in bij Instellingen om live locatie te delen.';

  @override
  String liveMembersSharing(String count) {
    return '$count leden delen hun live locatie.';
  }

  @override
  String get liveYouSharing => 'Je deelt je live locatie.';

  @override
  String get liveOnlyGroups =>
      'Live locatie is alleen beschikbaar in groepschats.';

  @override
  String get locationShared => 'Locatie gedeeld.';

  @override
  String get tapToViewMap => 'Tik om de kaart te bekijken';

  @override
  String businessInactiveTitle(String name) {
    return '$name is inactief';
  }

  @override
  String get businessInactiveBody =>
      'De actieve periode van 24 uur is voorbij. Activeer opnieuw zodat het bedrijf verschijnt en bestellingen kan ontvangen.';

  @override
  String get activateBusiness => 'Activeren';

  @override
  String get businessNeedsRealtime =>
      'Dit bedrijf gebruikt realtime locatie. Schakel Locatie delen op de achtergrond in bij Instellingen.';

  @override
  String get businessActivated => 'Bedrijf geactiveerd.';

  @override
  String get manageCatalog => 'Artikelen/diensten beheren';

  @override
  String get deactivate => 'Uitschakelen';

  @override
  String get businessDeactivated => 'Bedrijf uitgeschakeld.';

  @override
  String get businessToggleOnTitle => 'Bedrijf inschakelen?';

  @override
  String businessToggleOnBody(String name) {
    return '$name verschijnt 24 uur op de kaart en kan bestellingen ontvangen.';
  }

  @override
  String get businessToggleOffTitle => 'Bedrijf uitschakelen?';

  @override
  String businessToggleOffBody(String name) {
    return '$name wordt verborgen op de kaart en ontvangt geen bestellingen meer.';
  }

  @override
  String get fixedLocation => 'Vaste locatie';

  @override
  String get realtimeLocation => 'Realtime-GPS';

  @override
  String get businessServices => 'Producten & diensten';

  @override
  String get addService => 'Product/dienst toevoegen';

  @override
  String get serviceName => 'Naam';

  @override
  String get servicePrice => 'Prijs';

  @override
  String get discountPrice => 'Kortingsprijs (optioneel)';

  @override
  String get discountTooHigh =>
      'De kortingsprijs moet lager zijn dan de oorspronkelijke prijs.';

  @override
  String get serviceKind => 'Soort';

  @override
  String get serviceDescription => 'Beschrijving';

  @override
  String get serviceUnit => 'Eenheid';

  @override
  String get serviceProduct => 'Product';

  @override
  String get serviceService => 'Dienst';

  @override
  String get serviceRide => 'Rit';

  @override
  String get emptyServices => 'Nog geen producten of diensten.';

  @override
  String get editService => 'Bewerken';

  @override
  String get serviceSaved => 'Product/dienst opgeslagen.';

  @override
  String get serviceDeleted => 'Product/dienst verwijderd.';

  @override
  String get driverNoCatalog =>
      'Producten en diensten zijn alleen voor niet-chauffeursbedrijven. Gebruik de instellingen voor profiel en locatie.';

  @override
  String get enableStock => 'Voorraad inschakelen';

  @override
  String get stockQuantity => 'Voorraadhoeveelheid';

  @override
  String get serviceImage => 'Afbeelding (optioneel)';

  @override
  String get chooseImage => 'Afbeelding kiezen';

  @override
  String get removeImage => 'Afbeelding verwijderen';

  @override
  String get itemActive => 'Artikel actief';

  @override
  String get stockMinimum => 'Minimale voorraad';

  @override
  String get stockLabel => 'Voorraad';

  @override
  String get minOrder => 'Minimale bestelling';

  @override
  String get serviceDuration => 'Duur van de dienst (minuten)';

  @override
  String get stopSharing => 'Delen stoppen';

  @override
  String get locationUpdate => 'Locatie-updates';

  @override
  String get locationUpdateForeground => 'Alleen terwijl de app open is';

  @override
  String get locationUpdateAlways => 'Altijd (elke 3 minuten)';

  @override
  String get pinSetupTitle => 'Beveiligings-PIN maken';

  @override
  String get pinSetupBody =>
      'Maak een 6-cijferige PIN. Deze wordt gevraagd als je opnieuw inlogt zonder wachtwoord.';

  @override
  String get pinLabel => '6-cijferige PIN';

  @override
  String get pinConfirmLabel => 'Herhaal PIN';

  @override
  String get pinMismatch => 'PIN\'s komen niet overeen.';

  @override
  String get pinInvalidLength => 'De PIN moet 6 cijfers hebben.';

  @override
  String get pinSave => 'PIN opslaan';

  @override
  String get pinEnterTitle => 'PIN invoeren';

  @override
  String get pinEnterBody =>
      'Voer je 6-cijferige PIN in om bij dit account in te loggen.';

  @override
  String get pinWrong => 'Onjuiste PIN.';

  @override
  String get pinContinue => 'Doorgaan';

  @override
  String get pinDeviceNote =>
      'Deze PIN hoort bij dit account op dit toestel. Andere accounts of toestellen hebben een andere PIN.';

  @override
  String get pinForgot => 'PIN vergeten? Log in met wachtwoord';

  @override
  String get pinTooMany => 'Te veel pogingen. Log in met je wachtwoord.';

  @override
  String get changePin => 'PIN wijzigen';

  @override
  String get pinChanged => 'PIN bijgewerkt.';

  @override
  String get pinCurrent => 'Huidige PIN';

  @override
  String get apiErrorGeneric => 'Er ging iets mis. Probeer opnieuw.';

  @override
  String get apiErrorNetwork =>
      'Kan geen verbinding maken met de server. Controleer je internetverbinding.';

  @override
  String get apiErrorTimeout => 'De server reageert niet. Probeer opnieuw.';

  @override
  String get apiErrorTls =>
      'Beveiligde verbinding mislukt. Controleer datum en tijd.';

  @override
  String get apiErrorUnauthorized => 'Je sessie is verlopen. Log opnieuw in.';

  @override
  String get apiErrorForbidden => 'Je hebt hier geen toestemming voor.';

  @override
  String get apiErrorNotFound => 'Gegevens niet gevonden.';

  @override
  String get apiErrorConflict => 'De gegevens bestaan al of conflicteren.';

  @override
  String get apiErrorBusy =>
      'De ontvanger is bezet (in een gesprek of livestream).';

  @override
  String get apiErrorValidation => 'De verzonden gegevens zijn ongeldig.';

  @override
  String get apiErrorRateLimited => 'Te veel pogingen. Wacht even.';

  @override
  String get apiErrorServer =>
      'De server heeft problemen. Probeer later opnieuw.';

  @override
  String get apiErrorUpload => 'Upload mislukt. Probeer opnieuw.';

  @override
  String get broadcastTab => 'Aanbiedingen';

  @override
  String get noBroadcastOffers => 'Geen aanbiedingen in de buurt.';

  @override
  String get holdOffer => 'Aanbieding vasthouden';

  @override
  String get releaseOffer => 'Vrijgeven';

  @override
  String get acceptOffer => 'Opdracht aannemen';

  @override
  String get heldOffer => 'In de wacht';

  @override
  String get activeBroadcast => 'Actieve opdrachten';

  @override
  String get broadcastHistory => 'Geschiedenis';

  @override
  String get swipeToHold => 'Veeg rechts om vast te houden';

  @override
  String get statusAssigned => 'Toegewezen';

  @override
  String get statusToPickup => 'Onderweg naar ophaal';

  @override
  String get statusPicked => 'Opgehaald';

  @override
  String get statusDelivering => 'Bezorgen';

  @override
  String get broadcastSent => 'Bezorger in de buurt zoeken…';

  @override
  String get apiErrorPrepaid =>
      'Bezorgbestellingen moeten eerst per overschrijving worden betaald.';

  @override
  String get apiErrorPaymentRequired => 'De betaling is nog niet bevestigd.';

  @override
  String get cart => 'Winkelwagen';

  @override
  String get searchItems => 'Zoek artikelen/diensten…';

  @override
  String get catalogAll => 'Alle';

  @override
  String get catalogActive => 'Actief';

  @override
  String get catalogOutOfStock => 'Uitverkocht';

  @override
  String get catalogSort => 'Sorteren';

  @override
  String get catalogSortNewest => 'Nieuwste';

  @override
  String get catalogSortCheapest => 'Laagste prijs';

  @override
  String get catalogSortName => 'Naam (A–Z)';

  @override
  String get catalogDuplicate => 'Dupliceren';

  @override
  String get catalogExportCsv => 'CSV exporteren';

  @override
  String get catalogImportCsv => 'CSV importeren';

  @override
  String get catalogExported => 'Catalogus-CSV is klaar om te delen.';

  @override
  String catalogImportDone(int count) {
    return '$count items geïmporteerd.';
  }

  @override
  String get catalogImportError => 'CSV-bestand kon niet worden gelezen.';

  @override
  String catalogItemCount(int count) {
    return '$count items';
  }

  @override
  String catalogLowStock(int count) {
    return 'Nog $count';
  }

  @override
  String get catalogEmptyHint =>
      'Voeg je eerste product of dienst toe zodat klanten kunnen bestellen.';

  @override
  String get catalogNoMatch => 'Geen items voldoen aan dit filter.';

  @override
  String get catalogClearFilter => 'Filters wissen';

  @override
  String get catalogSectionInfo => 'Basisinformatie';

  @override
  String get catalogSectionPricing => 'Prijs & voorraad';

  @override
  String get catalogSectionMedia => 'Foto';

  @override
  String get catalogPreview => 'Klantvoorbeeld';

  @override
  String get catalogPreviewName => 'Artikelnaam';

  @override
  String get catalogSaveAndAdd => 'Opslaan en nog een toevoegen';

  @override
  String get catalogDiscardTitle => 'Wijzigingen negeren?';

  @override
  String get catalogDiscardBody => 'Wijzigingen aan dit artikel gaan verloren.';

  @override
  String get catalogDiscardConfirm => 'Negeren';

  @override
  String get catalogNameRequired => 'Voer een naam in.';

  @override
  String get catalogPriceRequired => 'Voer een geldige prijs in.';

  @override
  String get catalogDiscountShort => 'Korting (optioneel)';

  @override
  String get catalogPriceInvalid => 'Ongeldige prijs.';

  @override
  String get catalogDiscountTooHighShort => 'Korting ≥ prijs.';

  @override
  String get catalogCategory => 'Categorie';

  @override
  String get catalogCategoryHint => 'bijv. Eten, Drinken';

  @override
  String get catalogSku => 'SKU / code';

  @override
  String get catalogWeight => 'Gewicht (g)';

  @override
  String get catalogPreviewAction => 'Catalogus bekijken';

  @override
  String get availability => 'Beschikbaarheid';

  @override
  String get availabilityHint => 'Laat leeg voor elke dag en de hele dag.';

  @override
  String get everyDay => 'Elke dag';

  @override
  String get allDay => 'Hele dag';

  @override
  String get openTime => 'Opent';

  @override
  String get closeTime => 'Sluit';

  @override
  String get unavailableNow => 'Nu gesloten';

  @override
  String get openNow => 'Nu open';

  @override
  String get optionsTitle => 'Varianten / opties';

  @override
  String get optionName => 'Naam optie';

  @override
  String get optionExtra => 'Extra prijs';

  @override
  String get addOption => 'Optie toevoegen';

  @override
  String get removeOption => 'Optie verwijderen';

  @override
  String get optionLabel => 'Optie';

  @override
  String get optionExtraShort => 'Extra';

  @override
  String get timezone => 'Tijdzone';

  @override
  String get timezoneHint => 'Gebruikt voor beschikbaarheidstijden.';

  @override
  String get optionGroup => 'Groep (bijv. Maat)';

  @override
  String get undo => 'Ongedaan maken';

  @override
  String get catalogAllCategories => 'Alle categorieën';

  @override
  String catalogSummary(int items, int active, int closed) {
    return '$items items · $active actief · $closed gesloten';
  }

  @override
  String soldCount(int count) {
    return 'Verkocht $count';
  }

  @override
  String get postPreview => 'Voorbeeld';

  @override
  String get postAudiencePublic => 'Openbaar';

  @override
  String get postAudienceNearby => 'In de buurt (2 km)';

  @override
  String get postAudienceContacts => 'Alleen contacten';

  @override
  String get postAudiencePublicHint =>
      'Iedereen die de app gebruikt kan dit bericht zien.';

  @override
  String get postAudienceNearbyHint => 'Contacten en accounts binnen 2 km.';

  @override
  String get postAudienceContactsHint => 'Alleen je opgeslagen contacten.';

  @override
  String get postCover => 'Omslag';

  @override
  String get postDiscardTitle => 'Bericht negeren?';

  @override
  String get postDiscardBody => 'De concepttekst gaat verloren.';

  @override
  String get postNow => 'Nu';

  @override
  String get postAudience => 'Doelgroep';
}
