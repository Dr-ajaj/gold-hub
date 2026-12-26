import 'dart:async';

import 'package:gold_hub/src/home/widgets.dart';

Future<void> testExecutable(FutureOr<void> Function() main) async {
  homeMotion = false;
  await main();
}
