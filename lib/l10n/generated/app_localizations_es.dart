// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Spanish Castilian (`es`).
class AppLocalizationsEs extends AppLocalizations {
  AppLocalizationsEs([String locale = 'es']) : super(locale);

  @override
  String get appName => 'ByDerr Beta';

  @override
  String get tagline => 'Chat, mapa y negocios a tu alrededor.';

  @override
  String get navChat => 'Chat';

  @override
  String get navMap => 'Mapa';

  @override
  String get navPost => 'Publicaciones';

  @override
  String get navCallLog => 'Historial';

  @override
  String get profile => 'Perfil';

  @override
  String get settings => 'Ajustes';

  @override
  String get language => 'Idioma';

  @override
  String get languageSystem => 'Predeterminado del sistema';

  @override
  String get theme => 'Tema';

  @override
  String get themeSystem => 'Sistema';

  @override
  String get themeLight => 'Claro';

  @override
  String get themeDark => 'Oscuro';

  @override
  String get signIn => 'Iniciar sesión';

  @override
  String get signOut => 'Cerrar sesión';

  @override
  String get email => 'Correo electrónico';

  @override
  String get password => 'Contraseña';

  @override
  String get register => 'Registrarse';

  @override
  String get createAccount => 'Crear cuenta';

  @override
  String get savedAccounts => 'Cuentas guardadas';

  @override
  String get signInOther => 'O inicia sesión con otra cuenta';

  @override
  String get delete => 'Eliminar';

  @override
  String get cancel => 'Cancelar';

  @override
  String get save => 'Guardar';

  @override
  String get close => 'Cerrar';

  @override
  String get back => 'Atrás';

  @override
  String get retry => 'Reintentar';

  @override
  String get search => 'Buscar';

  @override
  String get loading => 'Cargando…';

  @override
  String get error => 'Algo salió mal';

  @override
  String get connected => 'Conectado';

  @override
  String get online => 'En línea';

  @override
  String get offline => 'Desconectado';

  @override
  String get send => 'Enviar';

  @override
  String get chatEmpty => 'Aún no hay chats';

  @override
  String get messageHint => 'Escribe un mensaje…';

  @override
  String get myLocation => 'Mi ubicación';

  @override
  String get directions => 'Indicaciones';

  @override
  String get startNavigation => 'Iniciar';

  @override
  String get stopNavigation => 'Detener navegación';

  @override
  String get arrived => 'Has llegado';

  @override
  String get distance => 'Distancia';

  @override
  String get eta => 'Tiempo estimado';

  @override
  String get routeActive => 'Ruta activa';

  @override
  String get calling => 'Llamando…';

  @override
  String get ringing => 'Sonando…';

  @override
  String get incomingCall => 'Llamada entrante';

  @override
  String get outgoingCall => 'Llamada saliente';

  @override
  String get accept => 'Aceptar';

  @override
  String get decline => 'Rechazar';

  @override
  String get endCall => 'Finalizar llamada';

  @override
  String get mute => 'Silenciar';

  @override
  String get unmute => 'Activar sonido';

  @override
  String get speaker => 'Altavoz';

  @override
  String get camera => 'Cámara';

  @override
  String get participants => 'Participantes';

  @override
  String get notifications => 'Notificaciones';

  @override
  String get checkUpdate => 'Buscar actualizaciones';

  @override
  String get installUpdate => 'Instalar actualización';

  @override
  String get noAccountRegister => '¿No tienes cuenta? Regístrate';

  @override
  String get settingsTitle => 'Ajustes';

  @override
  String get profileTitle => 'Perfil';

  @override
  String get sectionDisplay => 'Apariencia';

  @override
  String get sectionAccount => 'Cuenta';

  @override
  String get sectionPrivacy => 'Privacidad y permisos';

  @override
  String get sectionOther => 'Más';

  @override
  String get appVersion => 'Versión de la app';

  @override
  String get upToDate => 'La app está actualizada.';

  @override
  String get checkingUpdate => 'Buscando actualizaciones…';

  @override
  String get readyToInstall => 'Listo para instalar';

  @override
  String get updateFailed => 'No se pudieron buscar actualizaciones.';

  @override
  String get installHint => 'Descarga e instala el APK más reciente';

  @override
  String get install => 'Instalar';

  @override
  String get updateBackground =>
      'Actualización descargándose en segundo plano (solo Wi-Fi).';

  @override
  String get unknownApps =>
      'Permite “Instalar apps desconocidas” para ByDerr Beta y pulsa Instalar de nuevo.';

  @override
  String get notificationFeed => 'Feed de notificaciones';

  @override
  String get notificationFeedBody =>
      'Mensajes, me gusta, comentarios y actualizaciones de pedidos.';

  @override
  String get shareLocation => 'Compartir ubicación';

  @override
  String get shareLocationBody =>
      'Mapa, presencia y ubicación en vivo del grupo.';

  @override
  String get businessSettings => 'Ajustes del negocio';

  @override
  String get addBusiness => 'Agregar cuenta de negocio';

  @override
  String get orders => 'Pedidos';

  @override
  String get logoutTitle => '¿Cerrar sesión de esta cuenta?';

  @override
  String get logoutBody =>
      'La cuenta se guarda en este dispositivo, así que puedes volver a entrar sin contraseña.';

  @override
  String get active => 'Activo';

  @override
  String get inactive => 'Inactivo';

  @override
  String get verifyEmailTitle => 'Verifica tu correo';

  @override
  String verifyEmailBody(String email) {
    return 'Enviamos un enlace de verificación a $email. Ábrelo para activar tu cuenta.';
  }

  @override
  String get verifyEmailSent =>
      'Correo de verificación enviado. Revisa tu bandeja de entrada y spam.';

  @override
  String get verifyEmailCheck => 'Ya verifiqué';

  @override
  String get verifyEmailResend => 'Reenviar correo';

  @override
  String get verifyEmailLogout => 'Cerrar sesión';

  @override
  String get verifyEmailHint =>
      'El enlace es válido durante 24 horas. Después de verificar, vuelve a esta app.';

  @override
  String get forgotPassword => '¿Olvidaste tu contraseña?';

  @override
  String get forgotPasswordTitle => 'Restablecer contraseña';

  @override
  String get forgotPasswordBody =>
      'Escribe el correo de tu cuenta. Te enviaremos un enlace para crear una contraseña nueva.';

  @override
  String get sendResetLink => 'Enviar enlace';

  @override
  String get resetLinkSent =>
      'Si ese correo está registrado, el enlace ya va en camino. Revisa tu bandeja de entrada y spam.';

  @override
  String get backToSignIn => 'Volver a iniciar sesión';

  @override
  String get changePassword => 'Cambiar contraseña';

  @override
  String get currentPassword => 'Contraseña actual';

  @override
  String get newPassword => 'Contraseña nueva';

  @override
  String get confirmNewPassword => 'Repite la contraseña nueva';

  @override
  String get passwordChanged => 'Contraseña cambiada correctamente.';

  @override
  String get passwordChangedFailed =>
      'No se pudo cambiar la contraseña. Revisa tu conexión e inténtalo de nuevo.';

  @override
  String get passwordTooShort =>
      'La contraseña debe tener al menos 8 caracteres.';

  @override
  String get passwordsDoNotMatch => 'Las contraseñas no coinciden.';

  @override
  String get notVerified => 'No verificado';

  @override
  String get noInternetTitle => 'Sin conexión a internet';

  @override
  String get noInternetBody =>
      'Revisa tu Wi-Fi o datos móviles e inténtalo de nuevo.';

  @override
  String get noInternetRetrying => 'Intentando reconectar automáticamente…';

  @override
  String get backgroundLocation => 'Compartir ubicación en segundo plano';

  @override
  String get backgroundLocationBody =>
      'Comparte tu ubicación y actualízala cada 5 minutos en segundo plano (±1% de batería por hora). Desactiva para dejar de compartir.';

  @override
  String get backgroundLocationDenied =>
      'Se requiere el permiso de ubicación \'Todo el tiempo\' para actualizar en segundo plano.';

  @override
  String get groupLocationNeedsRealtime =>
      'Activa primero Compartir ubicación en segundo plano en Ajustes para habilitar la ubicación del grupo.';

  @override
  String get openSettings => 'Abrir Ajustes';

  @override
  String get groupMapActiveMembers => 'Miembros activos';

  @override
  String get groupMapNoActiveMembers =>
      'Ningún miembro comparte ubicación todavía.';

  @override
  String get groupMapRealtimeOff =>
      'El GPS en tiempo real está desactivado. Se detuvo el uso compartido de ubicación del grupo.';

  @override
  String get groupMapEnableRealtimeFirst =>
      'Activa primero el GPS en tiempo real';

  @override
  String get groupMapDirections => 'Ruta al miembro';

  @override
  String get location => 'Ubicación';

  @override
  String get currentLocation => 'Ubicación actual';

  @override
  String get sendCurrentLocationBody => 'Envía tu ubicación actual';

  @override
  String get liveLocation => 'Ubicación en vivo';

  @override
  String get shareLiveOneHour => 'Compartir en vivo · 1 hora';

  @override
  String get shareLiveEightHours => 'Compartir en vivo · 8 horas';

  @override
  String get liveNeedsRealtime =>
      'Activa el GPS en tiempo real en Ajustes para compartir ubicación en vivo.';

  @override
  String liveMembersSharing(String count) {
    return '$count miembros comparten ubicación en vivo.';
  }

  @override
  String get liveYouSharing => 'Estás compartiendo ubicación en vivo.';

  @override
  String get liveOnlyGroups =>
      'La ubicación en vivo solo está disponible en chats de grupo.';

  @override
  String get locationShared => 'Ubicación compartida.';

  @override
  String get tapToViewMap => 'Toca para ver el mapa';

  @override
  String businessInactiveTitle(String name) {
    return '$name está inactivo';
  }

  @override
  String get businessInactiveBody =>
      'El período activo de 24 horas terminó. Actívalo de nuevo para que el negocio aparezca y reciba pedidos.';

  @override
  String get activateBusiness => 'Activar';

  @override
  String get businessNeedsRealtime =>
      'Este negocio usa ubicación en tiempo real. Activa Compartir ubicación en segundo plano en Ajustes.';

  @override
  String get businessActivated => 'Negocio activado.';

  @override
  String get manageCatalog => 'Gestionar productos/servicios';

  @override
  String get deactivate => 'Desactivar';

  @override
  String get businessDeactivated => 'Negocio desactivado.';

  @override
  String get businessToggleOnTitle => '¿Activar negocio?';

  @override
  String businessToggleOnBody(String name) {
    return '$name aparecerá en el mapa y podrá recibir pedidos durante 24 horas.';
  }

  @override
  String get businessToggleOffTitle => '¿Desactivar negocio?';

  @override
  String businessToggleOffBody(String name) {
    return '$name se ocultará del mapa y dejará de recibir pedidos.';
  }

  @override
  String get fixedLocation => 'Ubicación fija';

  @override
  String get realtimeLocation => 'GPS en tiempo real';

  @override
  String get businessServices => 'Productos y servicios';

  @override
  String get addService => 'Añadir producto/servicio';

  @override
  String get serviceName => 'Nombre';

  @override
  String get servicePrice => 'Precio';

  @override
  String get discountPrice => 'Precio con descuento (opcional)';

  @override
  String get discountTooHigh =>
      'El descuento debe ser menor que el precio original.';

  @override
  String get serviceKind => 'Tipo';

  @override
  String get serviceDescription => 'Descripción';

  @override
  String get serviceUnit => 'Unidad';

  @override
  String get serviceProduct => 'Producto';

  @override
  String get serviceService => 'Servicio';

  @override
  String get serviceRide => 'Viaje';

  @override
  String get emptyServices => 'Aún no hay productos ni servicios.';

  @override
  String get editService => 'Editar';

  @override
  String get serviceSaved => 'Producto/servicio guardado.';

  @override
  String get serviceDeleted => 'Producto/servicio eliminado.';

  @override
  String get driverNoCatalog =>
      'Los productos y servicios son solo para negocios que no son conductores. Usa el engranaje para gestionar tu perfil y ubicación.';

  @override
  String get enableStock => 'Activar stock';

  @override
  String get stockQuantity => 'Cantidad en stock';

  @override
  String get serviceImage => 'Imagen (opcional)';

  @override
  String get chooseImage => 'Elegir imagen';

  @override
  String get removeImage => 'Quitar imagen';

  @override
  String get itemActive => 'Artículo activo';

  @override
  String get stockMinimum => 'Stock mínimo';

  @override
  String get stockLabel => 'Stock';

  @override
  String get minOrder => 'Pedido mínimo';

  @override
  String get serviceDuration => 'Duración del servicio (minutos)';

  @override
  String get stopSharing => 'Dejar de compartir';

  @override
  String get locationUpdate => 'Actualización de ubicación';

  @override
  String get locationUpdateForeground => 'Solo con la aplicación abierta';

  @override
  String get locationUpdateAlways => 'Siempre (cada 3 minutos)';

  @override
  String get pinSetupTitle => 'Crear un PIN de seguridad';

  @override
  String get pinSetupBody =>
      'Crea un PIN de 6 dígitos. Se pedirá cuando vuelvas a entrar sin contraseña.';

  @override
  String get pinLabel => 'PIN de 6 dígitos';

  @override
  String get pinConfirmLabel => 'Repite el PIN';

  @override
  String get pinMismatch => 'Los PIN no coinciden.';

  @override
  String get pinInvalidLength => 'El PIN debe tener 6 dígitos.';

  @override
  String get pinSave => 'Guardar PIN';

  @override
  String get pinEnterTitle => 'Introduce el PIN';

  @override
  String get pinEnterBody =>
      'Introduce tu PIN de 6 dígitos para entrar en esta cuenta.';

  @override
  String get pinWrong => 'PIN incorrecto.';

  @override
  String get pinContinue => 'Continuar';

  @override
  String get pinDeviceNote =>
      'Este PIN es para esta cuenta en este dispositivo. Otras cuentas o dispositivos tienen PIN diferentes.';

  @override
  String get pinForgot => '¿Olvidaste el PIN? Inicia sesión con contraseña';

  @override
  String get pinTooMany =>
      'Demasiados intentos. Inicia sesión con tu contraseña.';

  @override
  String get changePin => 'Cambiar PIN';

  @override
  String get pinChanged => 'PIN actualizado.';

  @override
  String get pinCurrent => 'PIN actual';

  @override
  String get apiErrorGeneric => 'Algo salió mal. Inténtalo de nuevo.';

  @override
  String get apiErrorNetwork =>
      'No se puede conectar al servidor. Revisa tu conexión a internet.';

  @override
  String get apiErrorTimeout => 'El servidor no responde. Inténtalo de nuevo.';

  @override
  String get apiErrorTls =>
      'La conexión segura falló. Revisa la fecha y hora del dispositivo.';

  @override
  String get apiErrorUnauthorized =>
      'Tu sesión terminó. Inicia sesión de nuevo.';

  @override
  String get apiErrorForbidden => 'No tienes permiso para hacer esto.';

  @override
  String get apiErrorNotFound => 'Datos no encontrados.';

  @override
  String get apiErrorConflict => 'Los datos ya existen o entran en conflicto.';

  @override
  String get apiErrorBusy =>
      'El destinatario está ocupado (en una llamada o transmisión en vivo).';

  @override
  String get apiErrorValidation => 'Los datos enviados no son válidos.';

  @override
  String get apiErrorRateLimited => 'Demasiados intentos. Espera un momento.';

  @override
  String get apiErrorServer =>
      'El servidor tiene problemas. Inténtalo más tarde.';

  @override
  String get apiErrorUpload => 'Error al subir. Inténtalo de nuevo.';

  @override
  String get broadcastTab => 'Ofertas';

  @override
  String get noBroadcastOffers => 'No hay ofertas cerca.';

  @override
  String get holdOffer => 'Retener oferta';

  @override
  String get releaseOffer => 'Soltar';

  @override
  String get acceptOffer => 'Tomar trabajo';

  @override
  String get heldOffer => 'En espera';

  @override
  String get activeBroadcast => 'Trabajos activos';

  @override
  String get broadcastHistory => 'Historial';

  @override
  String get swipeToHold => 'Desliza a la derecha para retener';

  @override
  String get statusAssigned => 'Asignado';

  @override
  String get statusToPickup => 'Yendo al punto';

  @override
  String get statusPicked => 'Recogido';

  @override
  String get statusDelivering => 'Entregando';

  @override
  String get broadcastSent => 'Buscando un conductor cerca…';

  @override
  String get apiErrorPrepaid =>
      'Los pedidos con entrega deben pagarse por transferencia primero.';

  @override
  String get apiErrorPaymentRequired => 'El pago no ha sido confirmado.';

  @override
  String get cart => 'Carrito';

  @override
  String get searchItems => 'Buscar productos/servicios…';

  @override
  String get catalogAll => 'Todos';

  @override
  String get catalogActive => 'Activos';

  @override
  String get catalogOutOfStock => 'Agotado';

  @override
  String get catalogSort => 'Ordenar';

  @override
  String get catalogSortNewest => 'Más recientes';

  @override
  String get catalogSortCheapest => 'Precio más bajo';

  @override
  String get catalogSortName => 'Nombre (A–Z)';

  @override
  String get catalogDuplicate => 'Duplicar';

  @override
  String get catalogExportCsv => 'Exportar CSV';

  @override
  String get catalogImportCsv => 'Importar CSV';

  @override
  String get catalogExported => 'CSV del catálogo listo para compartir.';

  @override
  String catalogImportDone(int count) {
    return 'Se importaron $count artículos.';
  }

  @override
  String get catalogImportError => 'No se pudo leer el archivo CSV.';

  @override
  String catalogItemCount(int count) {
    return '$count artículos';
  }

  @override
  String catalogLowStock(int count) {
    return 'Quedan $count';
  }

  @override
  String get catalogEmptyHint =>
      'Añade tu primer producto o servicio para que los clientes puedan pedir.';

  @override
  String get catalogNoMatch => 'Ningún artículo coincide con este filtro.';

  @override
  String get catalogClearFilter => 'Borrar filtros';

  @override
  String get catalogSectionInfo => 'Información básica';

  @override
  String get catalogSectionPricing => 'Precio y stock';

  @override
  String get catalogSectionMedia => 'Foto';

  @override
  String get catalogPreview => 'Vista previa del cliente';

  @override
  String get catalogPreviewName => 'Nombre del artículo';

  @override
  String get catalogSaveAndAdd => 'Guardar y añadir otro';

  @override
  String get catalogDiscardTitle => '¿Descartar cambios?';

  @override
  String get catalogDiscardBody => 'Los cambios de este artículo se perderán.';

  @override
  String get catalogDiscardConfirm => 'Descartar';

  @override
  String get catalogNameRequired => 'Introduce un nombre.';

  @override
  String get catalogPriceRequired => 'Introduce un precio válido.';

  @override
  String get catalogDiscountShort => 'Descuento (opcional)';

  @override
  String get catalogPriceInvalid => 'Precio no válido.';

  @override
  String get catalogDiscountTooHighShort => 'Descuento ≥ precio.';

  @override
  String get catalogCategory => 'Categoría';

  @override
  String get catalogCategoryHint => 'p. ej. Comida, Bebidas';

  @override
  String get catalogSku => 'SKU / código';

  @override
  String get catalogWeight => 'Peso (g)';

  @override
  String get catalogPreviewAction => 'Ver catálogo';

  @override
  String get availability => 'Disponibilidad';

  @override
  String get availabilityHint =>
      'Déjalo vacío para todos los días y todo el día.';

  @override
  String get everyDay => 'Todos los días';

  @override
  String get allDay => 'Todo el día';

  @override
  String get openTime => 'Abre';

  @override
  String get closeTime => 'Cierra';

  @override
  String get unavailableNow => 'Cerrado ahora';

  @override
  String get openNow => 'Abierto ahora';

  @override
  String get optionsTitle => 'Variantes / opciones';

  @override
  String get optionName => 'Nombre de la opción';

  @override
  String get optionExtra => 'Precio extra';

  @override
  String get addOption => 'Añadir opción';

  @override
  String get removeOption => 'Eliminar opción';

  @override
  String get optionLabel => 'Opción';

  @override
  String get optionExtraShort => 'Extra';

  @override
  String get timezone => 'Zona horaria';

  @override
  String get timezoneHint => 'Se usa para los horarios de disponibilidad.';

  @override
  String get optionGroup => 'Grupo (p. ej. Tamaño)';

  @override
  String get undo => 'Deshacer';

  @override
  String get catalogAllCategories => 'Todas las categorías';

  @override
  String catalogSummary(int items, int active, int closed) {
    return '$items artículos · $active activos · $closed cerrados';
  }

  @override
  String soldCount(int count) {
    return 'Vendidos $count';
  }

  @override
  String get postPreview => 'Vista previa';

  @override
  String get postAudiencePublic => 'Público';

  @override
  String get postAudienceNearby => 'Cerca (2 km)';

  @override
  String get postAudienceContacts => 'Solo contactos';

  @override
  String get postAudiencePublicHint =>
      'Cualquier usuario de la app puede ver esta publicación.';

  @override
  String get postAudienceNearbyHint =>
      'Contactos y cuentas en un radio de 2 km.';

  @override
  String get postAudienceContactsHint => 'Solo tus contactos guardados.';

  @override
  String get postCover => 'Portada';

  @override
  String get postDiscardTitle => '¿Descartar publicación?';

  @override
  String get postDiscardBody => 'Se perderá el borrador.';

  @override
  String get postNow => 'Ahora';

  @override
  String get postAudience => 'Audiencia';
}
