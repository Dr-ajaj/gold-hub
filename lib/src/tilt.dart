import 'dart:math' as math;

export 'tilt_io.dart' if (dart.library.js_interop) 'tilt_web.dart';

/// Which side of the screen is lower: -1 = straight down to the left, 0 =
/// level, 1 = down to the right. [beta] and [gamma] are the browser's
/// DeviceOrientation angles, [turned] is how far the picture is turned on the
/// device (0, 90, 180, 270 or -90), all in degrees.
double sideTilt(double beta, double gamma, double turned) {
  const rad = math.pi / 180;
  final b = beta * rad, g = gamma * rad, t = turned * rad;
  // Gravity along the device's own right (cos b · sin g) and top (-sin b),
  // turned with the picture.
  return (math.cos(b) * math.sin(g) * math.cos(t) + math.sin(b) * math.sin(t))
      .clamp(-1.0, 1.0);
}
