import re

path = "e:/clinic_emr/apps/doctor_app/lib/services/backup_service.dart"
with open(path, "r") as f:
    content = f.read()

imports = """import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'dart:io';
import 'package:archive/archive_io.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:path_provider/path_provider.dart';
import 'package:encrypt/encrypt.dart' as enc;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';"""

content = re.sub(r"import 'dart:convert';[\s\S]*?import 'package:path_provider/path_provider.dart';", imports, content)

encryption_helpers = """  static const _storage = FlutterSecureStorage();
  
  static Future<enc.Key> _getEncryptionKey() async {
    String? keyString = await _storage.read(key: 'backup_encryption_key');
    if (keyString == null) {
      final key = enc.Key.fromSecureRandom(32);
      await _storage.write(key: 'backup_encryption_key', value: key.base64);
      return key;
    }
    return enc.Key.fromBase64(keyString);
  }
"""

content = content.replace("class BackupService {", "class BackupService {\n" + encryption_helpers)

# Patch executeBackup
old_exec_end = """    // 6. Finalize ZIP
    encoder.close();

    await _setLastBackupDate();

    return File(destPath);"""

new_exec_end = """    // 6. Finalize ZIP
    encoder.close();

    // 7. Encrypt the ZIP file
    final zipBytes = await File(destPath).readAsBytes();
    final key = await _getEncryptionKey();
    final iv = enc.IV.fromSecureRandom(16);
    final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.gcm));
    final encrypted = encrypter.encryptBytes(zipBytes, iv: iv);
    
    // Format: IV (16 bytes) + Encrypted Data
    final finalBytes = <int>[...iv.bytes, ...encrypted.bytes];
    final encFile = File('$destPath.enc');
    await encFile.writeAsBytes(finalBytes);
    
    // Remove unencrypted zip
    await File(destPath).delete();

    await _setLastBackupDate();

    return encFile;"""

content = content.replace(old_exec_end, new_exec_end)

# Patch restoreBackup
old_restore_start = """    // 2. Unzip into a temporary folder
    final bytes = await backupZipFile.readAsBytes();
    final archive = ZipDecoder().decodeBytes(bytes);"""

new_restore_start = """    // 2. Decrypt and Unzip
    final bytes = await backupZipFile.readAsBytes();
    if (bytes.length < 16) throw Exception('Invalid backup file');
    
    final ivBytes = bytes.sublist(0, 16);
    final encryptedBytes = bytes.sublist(16);
    
    final key = await _getEncryptionKey();
    final iv = enc.IV(Uint8List.fromList(ivBytes));
    final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.gcm));
    
    List<int> decryptedBytes;
    try {
      decryptedBytes = encrypter.decryptBytes(enc.Encrypted(Uint8List.fromList(encryptedBytes)), iv: iv);
    } catch (e) {
      throw Exception('Failed to decrypt backup. Key mismatch or corrupted file.');
    }
    
    final archive = ZipDecoder().decodeBytes(decryptedBytes);
    
    // Validate contents before applying
    bool hasDb = archive.any((f) => f.name == 'clinic_emr.db');
    if (!hasDb) {
      throw Exception('Backup validation failed: clinic_emr.db missing');
    }"""

content = content.replace(old_restore_start, new_restore_start)

with open(path, "w") as f:
    f.write(content)
print("backup_service patched")
