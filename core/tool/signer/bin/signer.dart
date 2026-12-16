// The release signer; see lib/signer.dart. Compiled in CI with
// `dart compile exe bin/signer.dart` before the signing secret is in scope.
import 'dart:io';

import 'package:update_signer/signer.dart';

Future<void> main(List<String> args) async {
  final code = await signer(args, Platform.environment, stdout, stderr);
  await stdout.flush();
  await stderr.flush();
  exit(code);
}
