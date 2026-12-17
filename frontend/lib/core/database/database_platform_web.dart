import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

Future<String> databasePath(String name) async {
  databaseFactory = databaseFactoryFfiWeb;
  return name;
}
