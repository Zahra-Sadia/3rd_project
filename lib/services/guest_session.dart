class GuestSession {
  GuestSession._();

  static bool isGuest = false;

  static void start() {
    isGuest = true;
  }

  static void end() {
    isGuest = false;
  }
}
