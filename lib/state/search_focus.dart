import 'package:flutter/foundation.dart';

/// True while a filter/search field has keyboard focus.
///
/// The app shell hides its header and bottom navigation in this mode so the
/// search field and results get the whole screen.
final ValueNotifier<bool> searchFocusMode = ValueNotifier<bool>(false);
