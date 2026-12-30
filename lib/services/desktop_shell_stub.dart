/// No-op desktop shell for web/mobile builds.
class DesktopShell {
  DesktopShell._();

  static final DesktopShell instance = DesktopShell._();

  Future<void> init() async {}

  Future<void> showWindow() async {}

  bool get windowVisible => true;
}
