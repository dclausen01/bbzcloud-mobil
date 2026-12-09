/// BBZ Cloud Mobile - Bildschirmklassen
library;

import 'package:flutter/widgets.dart';

class PlatformUtils {
  PlatformUtils._();

  /// Breites Layout (Tablet): die kürzere Bildschirmseite misst mindestens
  /// 600 dp. Hängt am Gerät, nicht an der Drehung, damit sich das Layout
  /// beim Drehen nicht ändert.
  static bool isWide(BuildContext context) =>
      MediaQuery.sizeOf(context).shortestSide >= 600;
}
