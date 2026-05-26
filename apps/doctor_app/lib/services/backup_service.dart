import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'dart:io';
import 'package:archive/archive_io.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:path_provider/path_provider.dart';
import 'package:encrypt/encrypt.dart' as enc;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'database_helper.dart';
import 'security_service.dart';

class BackupService {
  static const _storage = FlutterSecureStorage();
  
  static Future<enc.Key> _getEncryptionKey() async {
    String? keyString = await _storage.read(key: 'backup_encryption_key');
    if (keyString == null) {
      final key = enc.Key.fromSecureRandom(32);
      await _storage.write(key: 'backup_encryption_key', value: key.base64);
      return key;
    }
    return enc.Key.fromBase64(keyString);
  }

  static const String _autoBackupKey = 'auto_backup_enabled';
  static const String _lastBackupDateKey = 'last_backup_date';

  /// Toggle auto-backup settings
  static Future<void> setAutoBackup(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoBackupKey, enabled);
  }

  /// Get auto-backup settings
  static Future<bool> isAutoBackupEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_autoBackupKey) ?? false;
  }

  /// Get last backup date
  static Future<String?> getLastBackupDate() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_lastBackupDateKey);
  }

  /// Explicitly set the last backup date
  static Future<void> _setLastBackupDate() async {
    final prefs = await SharedPreferences.getInstance();
    final todayStr = DateFormat('yyyy-MM-dd').format(DateTime.now());
    await prefs.setString(_lastBackupDateKey, todayStr);
  }

  /// Trigger auto-backup if needed
  static Future<void> triggerDailyBackupIfNeeded() async {
    final prefs = await SharedPreferences.getInstance();
    final isEnabled = prefs.getBool(_autoBackupKey) ?? false;
    
    if (!isEnabled) return;
    
    final lastBackupDateStr = prefs.getString(_lastBackupDateKey);
    final todayStr = DateFormat('yyyy-MM-dd').format(DateTime.now());

    if (lastBackupDateStr != todayStr) {
      try {
        await executeBackup();
        await prefs.setString(_lastBackupDateKey, todayStr);
      } catch (e) {
        debugPrint('Auto-backup failed: $e');
      }
    }
  }

  /// Exports DB data to a raw JSON file. 
  /// Usually called explicitly by the user from Settings.
  static Future<File> exportJson(String destinationPath) async {
    final data = await DatabaseHelper.instance.exportDatabaseJson();
    final jsonString = jsonEncode(data);
    final file = File(destinationPath);
    await file.writeAsString(jsonString);
    await _setLastBackupDate();
    return file;
  }
  
  /// Gets the default expected directory where backups should be saved.
  static Future<Directory> getBackupDirectory() async {
    final Directory appDocDir = await getApplicationDocumentsDirectory();
    final backupDir = Directory(p.join(appDocDir.path, 'clinic_backups'));
    if (!await backupDir.exists()) {
      await backupDir.create(recursive: true);
    }
    return backupDir;
  }

  /// Generates a full ZIP backup of the DB + Reports directory
  static Future<File> executeBackup({String? customDestination}) async {
    // 1. Determine destination path
    final Directory backupDir = await getBackupDirectory();
    final dateStr = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final destPath = customDestination ?? p.join(backupDir.path, 'clinic_backup_$dateStr.zip');

    // 2. Fetch the Database file path
    final dbPath = p.join(await getDatabasesPath(), 'clinic_emr.db');
    final dbFile = File(dbPath);

    // 3. Fetch the Reports directory (Where attached PDFs/Photos go)
    final appDocDir = await getApplicationDocumentsDirectory();
    final reportsDir = Directory(p.join(appDocDir.path, 'clinic_reports'));

    // 4. Create the Zip encoder
    final encoder = ZipFileEncoder();
    encoder.create(destPath);

    // 5. Add files to the archive
    if (await dbFile.exists()) {
      encoder.addFile(dbFile);
    }
    
    // Add the reports directory if it contains anything
    if (await reportsDir.exists()) {
      encoder.addDirectory(reportsDir);
    }

    // 6. Finalize ZIP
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

    return encFile;
  }

  /// Restores a ZIP backup
  static Future<void> restoreBackup(File backupZipFile) async {
    final dbPath = p.join(await getDatabasesPath(), 'clinic_emr.db');
    final appDocDir = await getApplicationDocumentsDirectory();
    final reportsDirPath = p.join(appDocDir.path, 'clinic_reports');

    // 1. Close active DB connections (Optional, but safe if restarting app)
    // Not explicitly calling close here since we are doing a hot replace.
    
    // 2. Decrypt and Unzip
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
    }

    // 3. Delete existing DB and Reports to ensure clean slate
    final existingDb = File(dbPath);
    if (await existingDb.exists()) {
      await existingDb.delete();
    }
    final existingReports = Directory(reportsDirPath);
    if (await existingReports.exists()) {
      await existingReports.delete(recursive: true);
    }

    // 4. Extract files to their proper places
    for (final file in archive) {
      final filename = file.name;
      if (file.isFile) {
        final data = file.content as List<int>;
        
        if (filename == 'clinic_emr.db') {
          // Restore DB directly
          File(dbPath)
            ..createSync(recursive: true)
            ..writeAsBytesSync(data);
        } else if (filename.startsWith('clinic_reports/')) {
          // Restore Reports
          final reportFilePath = p.join(appDocDir.path, filename);
          File(reportFilePath)
            ..createSync(recursive: true)
            ..writeAsBytesSync(data);
        }
      } else {
        // It's a directory
        if (filename == 'clinic_reports/' || filename == 'clinic_reports') {
          Directory(reportsDirPath).createSync(recursive: true);
        }
      }
    }
  }
}
