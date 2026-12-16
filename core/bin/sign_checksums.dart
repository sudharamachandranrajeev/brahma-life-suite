// Signs and checks release checksums for the in-app updater; see
// lib/src/app/sign_tool.dart. From an app: dart run brahma_core:sign_checksums
import 'package:brahma_core/src/app/sign_tool.dart';

Future<void> main(List<String> args) => runSignTool(args);
