// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for French (`fr`).
class AppLocalizationsFr extends AppLocalizations {
  AppLocalizationsFr([String locale = 'fr']) : super(locale);

  @override
  String get appName => 'ByDerr Beta';

  @override
  String get tagline => 'Chat, carte et commerces autour de vous.';

  @override
  String get navChat => 'Chat';

  @override
  String get navMap => 'Carte';

  @override
  String get navPost => 'Publications';

  @override
  String get navCallLog => 'Journal d’appels';

  @override
  String get profile => 'Profil';

  @override
  String get settings => 'Paramètres';

  @override
  String get language => 'Langue';

  @override
  String get languageSystem => 'Langue du système';

  @override
  String get theme => 'Thème';

  @override
  String get themeSystem => 'Système';

  @override
  String get themeLight => 'Clair';

  @override
  String get themeDark => 'Sombre';

  @override
  String get signIn => 'Connexion';

  @override
  String get signOut => 'Déconnexion';

  @override
  String get email => 'E-mail';

  @override
  String get password => 'Mot de passe';

  @override
  String get register => 'S’inscrire';

  @override
  String get createAccount => 'Créer un compte';

  @override
  String get savedAccounts => 'Comptes enregistrés';

  @override
  String get signInOther => 'Ou connectez-vous avec un autre compte';

  @override
  String get delete => 'Supprimer';

  @override
  String get cancel => 'Annuler';

  @override
  String get save => 'Enregistrer';

  @override
  String get close => 'Fermer';

  @override
  String get back => 'Retour';

  @override
  String get retry => 'Réessayer';

  @override
  String get search => 'Rechercher';

  @override
  String get loading => 'Chargement…';

  @override
  String get error => 'Une erreur est survenue';

  @override
  String get connected => 'Connecté';

  @override
  String get online => 'En ligne';

  @override
  String get offline => 'Hors ligne';

  @override
  String get send => 'Envoyer';

  @override
  String get chatEmpty => 'Pas encore de discussions';

  @override
  String get messageHint => 'Écrivez un message…';

  @override
  String get myLocation => 'Ma position';

  @override
  String get directions => 'Itinéraire';

  @override
  String get startNavigation => 'Démarrer';

  @override
  String get stopNavigation => 'Arrêter la navigation';

  @override
  String get arrived => 'Vous êtes arrivé';

  @override
  String get distance => 'Distance';

  @override
  String get eta => 'Temps estimé';

  @override
  String get routeActive => 'Itinéraire actif';

  @override
  String get calling => 'Appel en cours…';

  @override
  String get ringing => 'Sonnerie…';

  @override
  String get incomingCall => 'Appel entrant';

  @override
  String get outgoingCall => 'Appel sortant';

  @override
  String get accept => 'Accepter';

  @override
  String get decline => 'Refuser';

  @override
  String get endCall => 'Terminer l’appel';

  @override
  String get mute => 'Couper le micro';

  @override
  String get unmute => 'Réactiver le micro';

  @override
  String get speaker => 'Haut-parleur';

  @override
  String get camera => 'Caméra';

  @override
  String get participants => 'Participants';

  @override
  String get notifications => 'Notifications';

  @override
  String get checkUpdate => 'Rechercher des mises à jour';

  @override
  String get installUpdate => 'Installer la mise à jour';

  @override
  String get noAccountRegister => 'Pas de compte ? S\'inscrire';

  @override
  String get settingsTitle => 'Paramètres';

  @override
  String get profileTitle => 'Profil';

  @override
  String get sectionDisplay => 'Apparence';

  @override
  String get sectionAccount => 'Compte';

  @override
  String get sectionPrivacy => 'Confidentialité et autorisations';

  @override
  String get sectionOther => 'Plus';

  @override
  String get appVersion => 'Version de l’application';

  @override
  String get upToDate => 'L’application est à jour.';

  @override
  String get checkingUpdate => 'Recherche de mises à jour…';

  @override
  String get readyToInstall => 'Prêt à installer';

  @override
  String get updateFailed => 'Échec de la recherche de mises à jour.';

  @override
  String get installHint => 'Télécharger et installer le dernier APK';

  @override
  String get install => 'Installer';

  @override
  String get updateBackground =>
      'Mise à jour en téléchargement en arrière-plan (Wi-Fi uniquement).';

  @override
  String get unknownApps =>
      'Autorisez « Installer des applis inconnues » pour ByDerr Beta, puis appuyez de nouveau sur Installer.';

  @override
  String get notificationFeed => 'Fil de notifications';

  @override
  String get notificationFeedBody =>
      'Messages, j’aime, commentaires et mises à jour de commandes.';

  @override
  String get shareLocation => 'Partager la position';

  @override
  String get shareLocationBody =>
      'Carte, présence et position en direct du groupe.';

  @override
  String get businessSettings => 'Paramètres de l’entreprise';

  @override
  String get addBusiness => 'Ajouter un compte pro';

  @override
  String get orders => 'Commandes';

  @override
  String get logoutTitle => 'Se déconnecter de ce compte ?';

  @override
  String get logoutBody =>
      'Le compte reste enregistré sur cet appareil, vous pouvez donc vous reconnecter sans mot de passe.';

  @override
  String get active => 'Actif';

  @override
  String get inactive => 'Inactif';

  @override
  String get verifyEmailTitle => 'Vérifiez votre e-mail';

  @override
  String verifyEmailBody(String email) {
    return 'Nous avons envoyé un lien de vérification à $email. Ouvrez-le pour activer votre compte.';
  }

  @override
  String get verifyEmailSent =>
      'E-mail de vérification envoyé. Vérifiez votre boîte de réception et vos spams.';

  @override
  String get verifyEmailCheck => 'J\'ai vérifié';

  @override
  String get verifyEmailResend => 'Renvoyer l\'e-mail';

  @override
  String get verifyEmailLogout => 'Se déconnecter';

  @override
  String get verifyEmailHint =>
      'Le lien est valable 24 heures. Après vérification, revenez à cette application.';

  @override
  String get forgotPassword => 'Mot de passe oublié ?';

  @override
  String get forgotPasswordTitle => 'Réinitialiser le mot de passe';

  @override
  String get forgotPasswordBody =>
      'Saisissez l\'e-mail de votre compte. Nous enverrons un lien pour définir un nouveau mot de passe.';

  @override
  String get sendResetLink => 'Envoyer le lien';

  @override
  String get resetLinkSent =>
      'Si cet e-mail est enregistré, le lien est en route. Vérifiez votre boîte de réception et vos spams.';

  @override
  String get backToSignIn => 'Retour à la connexion';

  @override
  String get changePassword => 'Changer le mot de passe';

  @override
  String get currentPassword => 'Mot de passe actuel';

  @override
  String get newPassword => 'Nouveau mot de passe';

  @override
  String get confirmNewPassword => 'Répétez le nouveau mot de passe';

  @override
  String get passwordChanged => 'Mot de passe modifié avec succès.';

  @override
  String get passwordChangedFailed =>
      'Impossible de changer le mot de passe. Vérifiez votre connexion et réessayez.';

  @override
  String get passwordTooShort =>
      'Le mot de passe doit comporter au moins 8 caractères.';

  @override
  String get passwordsDoNotMatch => 'Les mots de passe ne correspondent pas.';

  @override
  String get notVerified => 'Non vérifié';

  @override
  String get noInternetTitle => 'Pas de connexion internet';

  @override
  String get noInternetBody =>
      'Vérifiez votre Wi-Fi ou vos données mobiles, puis réessayez.';

  @override
  String get noInternetRetrying =>
      'Nouvelle tentative de connexion automatique…';

  @override
  String get backgroundLocation => 'Partager la position en arrière-plan';

  @override
  String get backgroundLocationBody =>
      'Partagez votre position et actualisez-la toutes les 5 minutes en arrière-plan (±1 % de batterie par heure). Désactivez pour arrêter le partage.';

  @override
  String get backgroundLocationDenied =>
      'L\'autorisation de localisation « Toujours » est requise pour les mises à jour en arrière-plan.';

  @override
  String get groupLocationNeedsRealtime =>
      'Activez d\'abord « Partager la position en arrière-plan » dans les Réglages pour activer le partage de position du groupe.';

  @override
  String get openSettings => 'Ouvrir les réglages';

  @override
  String get groupMapActiveMembers => 'Membres actifs';

  @override
  String get groupMapNoActiveMembers =>
      'Aucun membre ne partage sa position pour l\'instant.';

  @override
  String get groupMapRealtimeOff =>
      'Le GPS en temps réel est désactivé. Le partage de position du groupe a été arrêté.';

  @override
  String get groupMapEnableRealtimeFirst =>
      'Activez d\'abord le GPS en temps réel';

  @override
  String get groupMapDirections => 'Itinéraire vers le membre';

  @override
  String get location => 'Position';

  @override
  String get currentLocation => 'Position actuelle';

  @override
  String get sendCurrentLocationBody => 'Envoyer votre position actuelle';

  @override
  String get liveLocation => 'Position en direct';

  @override
  String get shareLiveOneHour => 'Partager en direct · 1 heure';

  @override
  String get shareLiveEightHours => 'Partager en direct · 8 heures';

  @override
  String get liveNeedsRealtime =>
      'Activez le GPS en temps réel dans les Réglages pour partager la position en direct.';

  @override
  String liveMembersSharing(String count) {
    return '$count membres partagent leur position en direct.';
  }

  @override
  String get liveYouSharing => 'Vous partagez votre position en direct.';

  @override
  String get liveOnlyGroups =>
      'La position en direct n\'est disponible que dans les chats de groupe.';

  @override
  String get locationShared => 'Position partagée.';

  @override
  String get tapToViewMap => 'Touchez pour voir la carte';

  @override
  String businessInactiveTitle(String name) {
    return '$name est inactif';
  }

  @override
  String get businessInactiveBody =>
      'La période active de 24 heures est terminée. Réactivez-le pour que l\'entreprise apparaisse et reçoive des commandes.';

  @override
  String get activateBusiness => 'Activer';

  @override
  String get businessNeedsRealtime =>
      'Cette entreprise utilise la position en temps réel. Activez « Partager la position en arrière-plan » dans les Réglages.';

  @override
  String get businessActivated => 'Entreprise activée.';

  @override
  String get manageCatalog => 'Gérer les articles/services';

  @override
  String get deactivate => 'Désactiver';

  @override
  String get businessDeactivated => 'Commerce désactivé.';

  @override
  String get businessToggleOnTitle => 'Activer le commerce ?';

  @override
  String businessToggleOnBody(String name) {
    return '$name apparaîtra sur la carte et pourra recevoir des commandes pendant 24 heures.';
  }

  @override
  String get businessToggleOffTitle => 'Désactiver le commerce ?';

  @override
  String businessToggleOffBody(String name) {
    return '$name sera masqué de la carte et cessera de recevoir des commandes.';
  }

  @override
  String get fixedLocation => 'Position fixe';

  @override
  String get realtimeLocation => 'GPS en temps réel';

  @override
  String get businessServices => 'Produits et services';

  @override
  String get addService => 'Ajouter un produit/service';

  @override
  String get serviceName => 'Nom';

  @override
  String get servicePrice => 'Prix';

  @override
  String get discountPrice => 'Prix remisé (facultatif)';

  @override
  String get discountTooHigh =>
      'Le prix remisé doit être inférieur au prix d\'origine.';

  @override
  String get serviceKind => 'Type';

  @override
  String get serviceDescription => 'Description';

  @override
  String get serviceUnit => 'Unité';

  @override
  String get serviceProduct => 'Produit';

  @override
  String get serviceService => 'Service';

  @override
  String get serviceRide => 'Trajet';

  @override
  String get emptyServices => 'Aucun produit ou service pour l\'instant.';

  @override
  String get editService => 'Modifier';

  @override
  String get serviceSaved => 'Produit/service enregistré.';

  @override
  String get serviceDeleted => 'Produit/service supprimé.';

  @override
  String get driverNoCatalog =>
      'Les produits et services sont réservés aux entreprises non-chauffeurs. Utilisez les réglages pour gérer votre profil et votre position.';

  @override
  String get enableStock => 'Activer le stock';

  @override
  String get stockQuantity => 'Quantité en stock';

  @override
  String get serviceImage => 'Image (facultatif)';

  @override
  String get chooseImage => 'Choisir une image';

  @override
  String get removeImage => 'Supprimer l\'image';

  @override
  String get itemActive => 'Article actif';

  @override
  String get stockMinimum => 'Stock minimum';

  @override
  String get stockLabel => 'Stock';

  @override
  String get minOrder => 'Commande minimum';

  @override
  String get serviceDuration => 'Durée du service (minutes)';

  @override
  String get stopSharing => 'Arrêter le partage';

  @override
  String get locationUpdate => 'Mises à jour de localisation';

  @override
  String get locationUpdateForeground =>
      'Uniquement lorsque l\'app est ouverte';

  @override
  String get locationUpdateAlways => 'Toujours (toutes les 3 minutes)';

  @override
  String get pinSetupTitle => 'Créer un code PIN de sécurité';

  @override
  String get pinSetupBody =>
      'Créez un code PIN à 6 chiffres. Il sera demandé lors d\'une reconnexion sans mot de passe.';

  @override
  String get pinLabel => 'Code PIN à 6 chiffres';

  @override
  String get pinConfirmLabel => 'Répétez le code PIN';

  @override
  String get pinMismatch => 'Les codes PIN ne correspondent pas.';

  @override
  String get pinInvalidLength => 'Le code PIN doit comporter 6 chiffres.';

  @override
  String get pinSave => 'Enregistrer le PIN';

  @override
  String get pinEnterTitle => 'Saisir le PIN';

  @override
  String get pinEnterBody =>
      'Saisissez votre code PIN à 6 chiffres pour accéder à ce compte.';

  @override
  String get pinWrong => 'Code PIN incorrect.';

  @override
  String get pinContinue => 'Continuer';

  @override
  String get pinDeviceNote =>
      'Ce code PIN concerne ce compte sur cet appareil. D\'autres comptes ou appareils ont un PIN différent.';

  @override
  String get pinForgot => 'PIN oublié ? Connectez-vous avec le mot de passe';

  @override
  String get pinTooMany =>
      'Trop de tentatives. Connectez-vous avec votre mot de passe.';

  @override
  String get changePin => 'Modifier le PIN';

  @override
  String get pinChanged => 'PIN mis à jour.';

  @override
  String get pinCurrent => 'PIN actuel';

  @override
  String get apiErrorGeneric => 'Une erreur est survenue. Réessayez.';

  @override
  String get apiErrorNetwork =>
      'Impossible de joindre le serveur. Vérifiez votre connexion internet.';

  @override
  String get apiErrorTimeout => 'Le serveur ne répond pas. Réessayez.';

  @override
  String get apiErrorTls =>
      'Échec de la connexion sécurisée. Vérifiez la date et l’heure.';

  @override
  String get apiErrorUnauthorized =>
      'Votre session a expiré. Veuillez vous reconnecter.';

  @override
  String get apiErrorForbidden => 'Vous n’êtes pas autorisé à faire cela.';

  @override
  String get apiErrorNotFound => 'Données introuvables.';

  @override
  String get apiErrorConflict =>
      'Les données existent déjà ou sont en conflit.';

  @override
  String get apiErrorBusy =>
      'Le destinataire est occupé (en appel ou en direct).';

  @override
  String get apiErrorValidation => 'Les données envoyées sont invalides.';

  @override
  String get apiErrorRateLimited => 'Trop de tentatives. Patientez un instant.';

  @override
  String get apiErrorServer =>
      'Le serveur rencontre des problèmes. Réessayez plus tard.';

  @override
  String get apiErrorUpload => 'Échec du téléversement. Réessayez.';

  @override
  String get broadcastTab => 'Offres';

  @override
  String get noBroadcastOffers => 'Aucune offre à proximité.';

  @override
  String get holdOffer => 'Retenir l\'offre';

  @override
  String get releaseOffer => 'Libérer';

  @override
  String get acceptOffer => 'Prendre la course';

  @override
  String get heldOffer => 'En attente';

  @override
  String get activeBroadcast => 'Courses en cours';

  @override
  String get broadcastHistory => 'Historique';

  @override
  String get swipeToHold => 'Glissez à droite pour retenir';

  @override
  String get statusAssigned => 'Attribué';

  @override
  String get statusToPickup => 'En route vers le point';

  @override
  String get statusPicked => 'Récupéré';

  @override
  String get statusDelivering => 'En livraison';

  @override
  String get broadcastSent => 'Recherche d’un chauffeur proche…';

  @override
  String get apiErrorPrepaid =>
      'Les commandes en livraison doivent être payées par virement.';

  @override
  String get apiErrorPaymentRequired => 'Le paiement n’a pas été confirmé.';

  @override
  String get cart => 'Panier';

  @override
  String get searchItems => 'Rechercher articles/services…';

  @override
  String get catalogAll => 'Tous';

  @override
  String get catalogActive => 'Actifs';

  @override
  String get catalogOutOfStock => 'En rupture';

  @override
  String get catalogSort => 'Trier';

  @override
  String get catalogSortNewest => 'Plus récents';

  @override
  String get catalogSortCheapest => 'Prix le plus bas';

  @override
  String get catalogSortName => 'Nom (A–Z)';

  @override
  String get catalogDuplicate => 'Dupliquer';

  @override
  String get catalogExportCsv => 'Exporter CSV';

  @override
  String get catalogImportCsv => 'Importer CSV';

  @override
  String get catalogExported => 'Le CSV du catalogue est prêt à être partagé.';

  @override
  String catalogImportDone(int count) {
    return '$count articles importés.';
  }

  @override
  String get catalogImportError => 'Impossible de lire le fichier CSV.';

  @override
  String catalogItemCount(int count) {
    return '$count articles';
  }

  @override
  String catalogLowStock(int count) {
    return 'Restant : $count';
  }

  @override
  String get catalogEmptyHint =>
      'Ajoutez votre premier produit ou service pour que les clients puissent commander.';

  @override
  String get catalogNoMatch => 'Aucun article ne correspond à ce filtre.';

  @override
  String get catalogClearFilter => 'Effacer les filtres';

  @override
  String get catalogSectionInfo => 'Informations de base';

  @override
  String get catalogSectionPricing => 'Prix et stock';

  @override
  String get catalogSectionMedia => 'Photo';

  @override
  String get catalogPreview => 'Aperçu client';

  @override
  String get catalogPreviewName => 'Nom de l\'article';

  @override
  String get catalogSaveAndAdd => 'Enregistrer et ajouter un autre';

  @override
  String get catalogDiscardTitle => 'Abandonner les modifications ?';

  @override
  String get catalogDiscardBody =>
      'Les modifications de cet article seront perdues.';

  @override
  String get catalogDiscardConfirm => 'Abandonner';

  @override
  String get catalogNameRequired => 'Saisissez un nom.';

  @override
  String get catalogPriceRequired => 'Saisissez un prix valide.';

  @override
  String get catalogDiscountShort => 'Remise (facultatif)';

  @override
  String get catalogPriceInvalid => 'Prix invalide.';

  @override
  String get catalogDiscountTooHighShort => 'Remise ≥ prix.';

  @override
  String get catalogCategory => 'Catégorie';

  @override
  String get catalogCategoryHint => 'ex. Nourriture, Boissons';

  @override
  String get catalogSku => 'SKU / code';

  @override
  String get catalogWeight => 'Poids (g)';

  @override
  String get catalogPreviewAction => 'Aperçu du catalogue';

  @override
  String get availability => 'Disponibilité';

  @override
  String get availabilityHint =>
      'Laissez vide pour tous les jours et toute la journée.';

  @override
  String get everyDay => 'Tous les jours';

  @override
  String get allDay => 'Toute la journée';

  @override
  String get openTime => 'Ouvre';

  @override
  String get closeTime => 'Ferme';

  @override
  String get unavailableNow => 'Fermé actuellement';

  @override
  String get openNow => 'Ouvert actuellement';

  @override
  String get optionsTitle => 'Variantes / options';

  @override
  String get optionName => 'Nom de l\'option';

  @override
  String get optionExtra => 'Prix supplémentaire';

  @override
  String get addOption => 'Ajouter une option';

  @override
  String get removeOption => 'Supprimer l\'option';

  @override
  String get optionLabel => 'Option';

  @override
  String get optionExtraShort => 'Supplément';

  @override
  String get timezone => 'Fuseau horaire';

  @override
  String get timezoneHint => 'Utilisé pour les horaires de disponibilité.';

  @override
  String get optionGroup => 'Groupe (ex. Taille)';

  @override
  String get undo => 'Annuler';

  @override
  String get catalogAllCategories => 'Toutes les catégories';

  @override
  String catalogSummary(int items, int active, int closed) {
    return '$items articles · $active actifs · $closed fermés';
  }

  @override
  String soldCount(int count) {
    return 'Vendus $count';
  }

  @override
  String get postPreview => 'Aperçu';

  @override
  String get postAudiencePublic => 'Public';

  @override
  String get postAudienceNearby => 'À proximité (2 km)';

  @override
  String get postAudienceContacts => 'Contacts uniquement';

  @override
  String get postAudiencePublicHint =>
      'Tous les utilisateurs de l\'application peuvent voir cette publication.';

  @override
  String get postAudienceNearbyHint =>
      'Contacts et comptes dans un rayon de 2 km.';

  @override
  String get postAudienceContactsHint => 'Uniquement vos contacts enregistrés.';

  @override
  String get postCover => 'Couverture';

  @override
  String get postDiscardTitle => 'Abandonner la publication ?';

  @override
  String get postDiscardBody => 'Le brouillon sera perdu.';

  @override
  String get postNow => 'À l\'instant';

  @override
  String get postAudience => 'Audience';
}
