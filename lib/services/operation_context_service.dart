class OperationContextService {
  static int? activeRoute;
  static int? activeFrequency;

  static bool get hasContext {
    return activeRoute != null && activeFrequency != null;
  }

  static void setContext({required int route, required int frequency}) {
    activeRoute = route;
    activeFrequency = frequency;
  }

  static void clear() {
    activeRoute = null;
    activeFrequency = null;
  }
}
