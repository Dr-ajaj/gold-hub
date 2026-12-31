/// No tilt outside the browser: the snow just falls.
class Tilt {
  static void start() {}
  static void stop() {}
  static double? get side => null;
  static bool get needsTap => false;
  static Future<bool> ask() async => false;
}
